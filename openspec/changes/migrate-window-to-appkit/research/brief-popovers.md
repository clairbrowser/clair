# Brief: the Site Control Center and the downloads list in AppKit

> Research for `migrate-window-to-appkit`, written before the work started, from `main` at `aa6330b6`. Where this brief and `../design.md` differ, `design.md` wins: it holds the decisions made since, and D18 answers this brief's open questions. Other briefs it names are in this folder.

Scope: `native/ClairUI/SiteControlCenter.swift`, `DownloadsList.swift`, the SwiftUI halves of `IconButton.swift` they use, and how both popovers are presented from `URLFieldView.swift`, `SidebarFooterView.swift` and `PageToolbar.swift`.

How to read the status marks:

- **Code**: read in the source at `main` (aa6330b6).
- **Measured**: from a standalone SwiftUI/AppKit snippet run on this Mac (macOS 27.2), which copies the view code. It was not measured in Clair, and system controls have other sizes on macOS 15.
- **Unverified**: inferred, and nobody ran it. Check it with `tests/probe/` before relying on it.

Nothing was built or launched for this brief.

Design references: "D16" to "D23" are migrate-sidebar-to-appkit's, which is only in git history (`git show 43e7a705:openspec/changes/migrate-sidebar-to-appkit/design.md`). "arc-site-control-center D…" is in `openspec/changes/archive/2026-11-09-arc-site-control-center/design.md`.

## 0. What both popovers share

### 0.1 Presentation today (Code)

| | Site Control Center, sidebar | Site Control Center, toolbar | Downloads list |
|---|---|---|---|
| Owner | `URLFieldView.showPopover` | SwiftUI `.popover(isPresented:arrowEdge: .bottom)` in `PageToolbar.siteControls` | `SidebarFooterView.showPopover` |
| Popover | a new `NSPopover` per open, `.transient`, delegate is the view | SwiftUI's own | a new `NSPopover` per open, `.transient`, delegate is the view |
| Content | `SiteControlCenter.controller(model:actions:onClose:)`, an `NSHostingController` | `SiteControlCenter(model:actions:dismiss:)` | `DownloadsList.controller(model:actions:)`, an `NSHostingController` |
| Anchor | a private `PopoverAnchor` view, 28 × 28, at `x = width − 5 − 28`, `y = 4` of the 36 pt field: where the button shows on hover, whether or not it shows | the button itself, 32 × 24 | a private `PopoverAnchor` view with the downloads button's frame, (8, 9, 32, 32) in the 50 pt footer |
| Edge | `.maxY` of a flipped view: below, arrow up | below | `.maxX`: to the trailing side |
| Shows while | `isSiteControlCenterOpen && bubblesInSidebar`, and the field is in a window and not hidden | `isSiteControlCenterOpen && !bubblesInSidebar`, on the focused pane's header only (`isOtherPane` gets `.constant(false)`) | `isDownloadsListOpen`, and the footer is in a window and not hidden |
| Size | `sizingOptions = .preferredContentSize`; `NSPopover` follows it live | SwiftUI | same as the first column |

The two Site Control Center paths differ in who owns the popover (an AppKit view and its delegate, or a SwiftUI binding), in the anchor (an invisible view, or the always-visible button), and in where the popover lands in the accessibility tree. Their content and model flag are the same.

**What sets the flags.** `isSiteControlCenterOpen = true` only from the two site-controls buttons (`URLFieldView.swift:140`, `PageToolbar.swift:471`). The sidebar's also sets `usedSidebarControls = true`; the toolbar's runs through `onPane`, which focuses the pane and sets `usedSidebarControls = false`. `isDownloadsListOpen` is toggled by the downloads button, which calls `actions.downloadsListOpened()` (marks downloads seen) as it opens.

**What clears them.**

- The content's `dismiss` closure (Site Control Center only): a tile that ran, the + tile, Site Info and each "…" menu item. The downloads list has no dismiss: nothing in it closes it.
- `popoverDidClose`, when the person closed it (Esc or a click outside; another app coming forward too, though that one is Unverified). It clears at once, "so that no refresh of the field shows it again from the same request".
- The anchor going away (next paragraph).
- Nothing else. No tab switch, window close or Chromium bubble clears them.

**When the anchor goes away while open.** `viewDidHide` (the field hides for the New Space form and while the toolbar holds the controls; an ancestor hiding counts) and `viewDidMoveToWindow` with no window both call `closePopover(handingOver: false)`: close now, and on the next run-loop turn (`RunLoop.main.perform(inModes: [.common])`, outside the layout or teardown under way) clear the flag, but only if the popover is still nil and the flag is still this presenter's to show. When the model itself says "not here" (`showPopover(false)`), the view closes with `handingOver: true` and leaves the flag: either the model already cleared it, or the toolbar's button takes the popover over. That handover is reachable: View › Hide/Show Toolbar is ⇧⌘D (`MainMenuTitles.swift:97`), a menu key equivalent, which should still work while a popover is key (Unverified).

**Why the buttons ignore clicks while open.** A transient popover closes on the outside press and the press still reaches the button, which would open it again (arc-site-control-center D2). So `siteControls.ignoresClicks = isSiteControlCenterOpen`, the toolbar's has `.allowsHitTesting(!isSiteControlCenterOpen)`, and `downloads.ignoresClicks = isDownloadsListOpen`.

**A stuck flag is the worst failure here.** Left true with no popover, it keeps both site-controls buttons (or the downloads button) from taking clicks, keeps the URL field's buttons shown, and keeps a revealed sidebar from concealing (`isSidebarPopoverOpen`, `BrowserRootView.startConceal`).

**The browser window isn't key while a popover is open** (arc-site-control-center D7 says so; not run). `model.isWindowKey` goes false, so the sidebar's and toolbar's glyphs dim, and the URL field keeps its buttons only because of `siteControlCenterShown`. That is today's look; keep it.

### 0.2 Proposed: one presenter, `PopoverAnchorView`

`URLFieldView` and `SidebarFooterView` each hold the same 70 lines (a private `PopoverAnchor`, `showPopover`, `closePopover`, `popoverDidClose`, the deferred acknowledge). Move them, as they are, into one shared class in its own file, and use it in all three places:

```swift
/// Where a popover hangs. It shows `content` while `wants()` holds and it's in a window and not hidden.
final class PopoverAnchorView: NSView, NSPopoverDelegate {
  init(edge: NSRectEdge, wants: @escaping () -> Bool, content: @escaping () -> NSViewController,
       closed: @escaping () -> Void)
  private(set) var popover: NSPopover?
}
```

- It has its own `ViewObservation` whose update is `show(wants())`, so `wants` may read the model. Before showing it calls `superview?.layoutSubtreeIfNeeded()` (today's "once the field is laid out where it shows").
- `viewDidHide` and a nil window close and acknowledge a turn later: `if popover == nil && wants() { closed() }`. `popoverDidClose` for its own popover: `if wants() { closed() }`. A false `wants()` closes without calling `closed`. These three are today's rules, generalized; `wants()` stands for "the flag is set and it's mine".
- It keeps the accessibility trick: an element (group, empty role description) only while its popover shows, so AppKit lists the popover under it (D20).
- `hitTest` returns nil. The owner only sets its frame.

Uses:

| Where | `wants` | `closed` |
|---|---|---|
| `URLFieldView` | `model.siteControlCenterPlace == .sidebar` | clear `isSiteControlCenterOpen` |
| the toolbar's site-controls button, per pane | `model.siteControlCenterPlace == .pane(index)` | the same |
| `SidebarFooterView` | `model.isDownloadsListOpen` | clear `isDownloadsListOpen` |

Add the place to the model, beside `bubblesInSidebar`, so the rule is in one tested place and the two anchors can't both claim it:

```swift
enum SiteControlCenterPlace: Equatable { case sidebar, pane(Int) }
var siteControlCenterPlace: SiteControlCenterPlace? {
  guard isSiteControlCenterOpen else { return nil }
  return bubblesInSidebar ? .sidebar : .pane(shownSplit?.focusedIndex ?? 0)
}
```

The toolbar, in either state of its own rewrite:

- **Still SwiftUI:** replace the `.popover` modifier with `.background(SiteControlCenterAnchor(model:actions:pane:))`, a thin `NSViewRepresentable` that makes a `PopoverAnchorView`. It goes when the toolbar is rewritten, like the other wrappers. Keep `.anchorFrame(.siteControls)` and `.allowsHitTesting`.
- **Already AppKit:** the button's owner adds a `PopoverAnchorView` at the button's frame, as `URLFieldView` does.

`URLFieldView` keeps reporting `[.siteControls: anchor.frame]` from `layout()`: Chromium's bubbles use it (section d).

**A possible one-turn race (Unverified).** Clicking the unfocused pane's site-controls button focuses that pane (`focusPane` → `browser.activate(tab:)`) and sets the flag in the same turn. If the engine reports the new active tab a turn later, the place is the old pane's for that turn, and its anchor would show the popover first. The anchors update a run-loop turn after the change, which may hide this; I couldn't tell from the code whether the report is synchronous. Test it with a split and the pointer over the other pane. If it shows, the fix is the stored place below. **Checked on 2026-12-06 against the runner's tree: the report is synchronous.** `TabStripModel::ActivateTab` tells its observers before it returns and the bridge's `activeTabChanged` flushes at once (`clair_browser_bridge.mm:475-479`), so the model has the new active tab when `focusPane` returns and the engine causes no such turn. `design.md` D12 stores the place anyway.

**A simpler rule, if the owner accepts a small change.** Store the place when a button opens the popover (`model.siteControlCenterPlace = .sidebar` or `.pane(index)`, with `isSiteControlCenterOpen` computed from it), and let the popover close when that button goes away. That removes the handover, the "is it still mine" checks and the race. What changes: with the popover open, ⇧⌘D or a change of pane focus closes it, where today it moves to the other button.

**Why not one presenter in `BrowserWindowController`, anchored by the frames it already gets for Chromium's bubbles?** I considered it and rejected it. It needs no toolbar code, but: the controller keeps only the focused pane's frames (`toolbarControlFramesChanged` drops the other pane's reports, and a pane that expanded under the pointer before it was focused doesn't report again, so the frames can be stale: Unverified, from reading); it would need a "waiting for the toolbar's frame" state for the ⇧⌘D handover; the popover would move to the end of the sidebar in the accessibility tree; and `SidebarFooterTests` would need rewriting. Extracting the existing, tested logic has none of those costs.

### 0.3 Layout inside a popover

**The "no constraints" rule doesn't apply inside.** A popover's content is in the popover's own window, and Auto Layout is turned on per window, which is also how `docs/native-window.md` words the trap. I didn't run it, but the evidence is in the tree today: both popovers hold an `NSHostingController`'s view, and `IconMenuButtonView` already lives in one without trouble. Two cautions remain: never constrain the anchor view or anything else in the browser window, and inside the popover don't pin content to the root's bottom with a required constraint (0.4).

My picks, and they differ on purpose:

- **Site Control Center: hand-set frames from a pure layout struct.** Every size is a constant measured from Arc, nothing is sized by a system control, and the only text-sized piece is the pill. A pure `SiteControlCenterLayout` gives every frame and the content size, is unit-testable, and gives `preferredContentSize` before the view loads. Constraints would restate the same constants with more code.
- **Downloads list: `NSStackView` with Auto Layout.** It is made of system controls (push buttons, a progress bar, wrapping text) whose sizes differ between macOS 15 and 27, and SwiftUI adapts to them today. Measured, `NSButton`, `NSProgressIndicator` and `NSTextField` have the same intrinsic sizes as their SwiftUI forms (section b), so stack views reproduce the layout on each macOS without hard-coded numbers.
- **Not `NSGridView`:** it's for forms with rows and columns of unlike controls, and adding and removing cells as extensions come and go is clumsy. **Not `NSCollectionView`:** at most a few dozen tiles, no reuse needed, items would be view controllers, it must sit in a scroll view, and the badges overhang their tiles. A plain view that places tiles on a 56 × 40 pitch is 15 lines, as `PinnedExtensionsView.layout` is.

On the sidebar's other patterns:

- **`ViewObservation`: use it.** It is the right tool for a content view too. One caution: it first updates in `viewDidMoveToWindow`, which is after `NSPopover` has read the size (0.4).
- **Frame-by-frame helpers (`SpringProgress`, `EasedProgress`): not needed.** Nothing in either popover animates layout. Colour and opacity fades are Core Animation transactions (`FadingFillView`, `NSAnimationContext`).
- **`mouseDown` overrides: keep them where they already are.** `IconButtonView` and `PlainButtonView` are the tested ports of SwiftUI's plain button (press look, click on release inside, Space, Full Keyboard Access, accessibility). Use them rather than `NSButton` cells. Real `NSButton`s only for Keep and Delete, which are system buttons today.

### 0.4 Keeping `preferredContentSize` right

- Set it, and the root view's frame, in `loadView` from the model, before the popover shows. `NSPopover` reads it at `show`; the first `ViewObservation` update comes after, and a late size shows as a jump or an animation on open.
- After every update, set it only when it changed. Downloads report progress often, and each set can start the popover's resize animation.
- Site Control Center: `NSSize(width: 236, height: 100 + gridHeight)` from the layout struct.
- Downloads: `layoutSubtreeIfNeeded()`, then `NSSize(width: 300, height: stack.fittingSize.height + 24)`. Pin the stack to the root's top, leading and trailing only. The popover resizes the root over several frames, and a required bottom pin logs unsatisfiable constraints while it shrinks.
- Lay content out from the top of a flipped root, by the model, never from `bounds.height`: the popover animates the root's height.
- How the content looks during the popover's resize animation, old against new, is Unverified. Record both (`tests/probe/record.sh`).

### 0.5 Shared pieces to add or free

- `PopoverAnchorView.swift` (new).
- `PlainButtonView`: today `private` in `UpdateBannerView.swift`. Move it to its own file, internal. It is the plain button whose fill and label dim separately at `IconButtonView.pressedOpacity` (0.75).
- Add both to the "Shared pieces" list in `docs/native-window.md`, and take the Site Control Center and the downloads list out of "Still SwiftUI".

### 0.6 Traps for anything in a popover

- **Hover:** make every `HoverTracker` here `staysWithoutKey: true`. The popover's window is normally key, but not reliably in its first moments; the runtime test already sweeps the pointer across a tile for that reason.
- **Vibrancy (Unverified):** popover content sits in a visual effect view, which the sidebar's doesn't. `NSTextField` with a label colour allows vibrancy, so `TextLabel`'s greys may come out lighter or darker than SwiftUI's. Compare captures in Light and Dark Mode before tuning anything.
- **Appearance (Unverified):** an incognito window is dark whatever the system (`window.appearance = .darkAqua`). No code sets the popover's appearance today; check that the new content follows the window in an incognito window on a light system. Layer colours need `viewDidChangeEffectiveAppearance`, as `FadingFillView` does.
- **Esc (Unverified):** with no SwiftUI inside, Esc must still reach the popover. `compare.sh`'s `click_open` closes with Esc, so a failure shows there.
- **Symbols in flipped views** draw upside down unless flipped back (`DownloadsGlyph` shows how). A view's layer has its anchor point at a corner, so a rotation needs a translate around it.
- **Never rebuild views on a model update.** Keep each tile and row by its ID, as `PinnedExtensionsView.show` does: a view taken out of its window loses the press it tracks, its hover and its tooltip.
- **`popover.show` needs the anchor in a window:** keep the `window != nil && !isHiddenOrHasHiddenAncestor` guard.
- **Text:** every lookup keeps its exact key and comment, so the catalog doesn't change. `Text("…", bundle:comment:)` becomes `String(localized:bundle:comment:)`. Run `scripts/check-localization.sh` (its AppKit patterns catch a literal assigned to `stringValue`, `title` or `toolTip`).
- **macOS 15.6:** nothing proposed here needs a newer macOS. `NSHostingMenu` (14.4) goes away.

## a. The Site Control Center

### a.1 Behavior and visuals today (Code, unless marked)

Content is 236 pt wide with 10 pt padding all round, so 216 pt inside. From the top, in a flipped view:

| Piece | Frame | Look |
|---|---|---|
| Heading "Extensions" | x 10, y 10, 17 pt high | 13.5 pt bold, label colour. The text is 74 × 16 (Measured), centred in the 17 pt |
| Grid | x 10, y 37 | 4 columns of 48 × 32 tiles, 8 pt gaps: pitch 56 × 40 |
| Divider | y 37 + G + 10, 216 × 1 | SwiftUI `Divider` |
| Footer | y 37 + G + 21, 32 pt high | pill leading, "…" trailing at x 194 |

G is the grid's height, `rows × 32 + (rows − 1) × 8`, with `rows = ceil((extensions + 1) / 4)` and at most 8 rows (312 pt) showing. Content height is `100 + G`: 132 with up to 3 extensions, 172 with 4 to 7, 412 at 8 rows and beyond.

**Order.** `SiteControlCenterLogic.ordered`: pinned first in Chromium's pinned order, then the rest by `name` with `localizedStandardCompare`. The + tile is always last. Pinning reorders the grid at once, with no animation.

**Scrolling.** With 33 tiles or more (32 extensions), the grid is in a vertical scroll view 312 pt high. The scroll view reaches 3 pt beyond the grid on every side and its content is padded by 3 pt, so that badges aren't clipped. Below that there's no scroll view.

**Extension tile.**

- Fill: `SidebarFill.field`: black 4.5% (9% hovered) in Light Mode, white 15% (20% hovered) in Dark Mode. Corner radius 8, continuous.
- Icon: 18 × 18 (`PinnedExtensionsGrid.iconSize`), scaled with high interpolation, centred. Without an icon, `puzzlepiece` at the body size (13 pt) in the label colour, which isn't the sidebar tile's grey. At 40% opacity while `isEnabled` is false. **No badge text**, unlike the sidebar's pinned tile.
- Hover: over the tile plus 3 pt to its trailing side and below (51 × 35), so that it reaches the badge. The fill fades with `sidebarHoverFade`, ease-out over 0.15 s.
- Pressed: a plain SwiftUI button, so the fill and the icon each dim to 0.75 (D16's finding).
- Click: nothing while `isEnabled` is false, and the popover stays. Otherwise `dismiss()`, then `actions.runExtension(id, pinned: false)`, whether or not it's pinned: the popup opens from the site-controls anchor.
- Right click or Control-click: `actions.contextMenu(forExtension:)`, Chromium's own `NSMenu` (titles in Chromium's language; nil when the extension is gone). Works on a dimmed tile. The popover stays open (Unverified what each item then does to it).
- Middle click: swallowed.
- Tooltip (Clair's, after 470 ms): `action.title`.

**Pin badge.** A 14 pt circle at (37, 21) from the tile's corner, so it overhangs 3 pt to the trailing side and below.

- Pinned: always shown; accent-colour circle, white glyph. Unpinned: only under the pointer; circle of label colour at 12%, secondary glyph. It fades in and out with the hover (0.15 s, ease-out); a change of pinned state swaps the colours at once.
- Glyph: `pin.fill`, 8 pt semibold, turned 45° clockwise (head up and to the right).
- Click: `actions.setExtension(id, pinned: !isPinned)`. The popover stays open. Pressed: dims to 0.75.
- Tooltip and label: "Unpin" or "Pin".

**+ tile.** Same fill, hover and press. `plus` at 14 pt medium, secondary. Tooltip and label "Add Extension". Click: `dismiss()`, then `openInNewTab(SiteControlCenterLink.webStore)`.

**Site Info pill.** Shown when `SiteControlCenterLogic.showsSiteInfo(url: model.activeTab?.url)`: hidden for `chrome`, `devtools`, `view-source` and `file`, shown for a nil URL. Text "Site Info", 13 pt medium, label colour at 85%, 12 pt each side, 32 pt high: 76 pt wide in English (text 52 pt, Measured). Same fill, radius, hover fade and press as a tile. No tooltip. Click: `dismiss()`, then `actions.showSiteControls(indicator: [])`, which is `showPageInfo(at: .siteControls)`.

**"…" button.** An `IconMenuButtonView` already, 32 × 32 with a corner radius of 16.

- Label: `ellipsis` at 16 pt medium in the secondary grey, on a circle of the tile's fill at rest. It never dims for an inactive window: nothing sets `isWindowKey` in the popover.
- Hover: `IconButtonView`'s chrome on top, label colour at 8%, 0.15 s ease-out. While its menu is open: the whole button at 0.75.
- Tooltip "More options".
- Menu, opened on the press, 3 pt below the button and 5 pt to its leading side, or above when the screen has no room: "Manage Extensions…" (`chrome://extensions`), "Add Extension…" (the store), a separator, "All Site Settings…" (`chrome://settings/content`). Each calls `dismiss()` and then `openInNewTab`.

**While open.** `model.extensionActions` changes with installs, removals, pins, and each tab's icon, title and enabled state; `model.activeTab` with tab switches and navigations. Tiles update in place, a new row grows the popover by 40 pt, and the pill comes and goes.

### a.2 Accessibility today

In order: the heading (static text "Extensions"); each tile (button, label `action.title`, identifier `clair.siteControlsExtension`, the same on every tile), followed by its pin badge when shown (button, label "Pin" or "Unpin", no identifier); the + tile (button, "Add Extension", `clair.addExtension`); the pill (button, "Site Info", `clair.siteInfo`); the "…" (menu button, title "More options" and no label, `clair.siteControlsMore`).

- An unpinned badge isn't in the tree until its tile is hovered. The runtime suite depends on that order of events, and finds the badge as `ui.buttons["Pin"]`: it must stay a button with that label.
- The "…" menu is its button's child. A tile's context menu is today the click catcher's child; from the button itself it becomes the tile's, as D20 found for the sidebar.
- Whether SwiftUI puts `clair.siteControlsMore` on the AppKit button's own element or on a wrapper is Unverified. Set it on the view.
- Focus ring (Full Keyboard Access): SwiftUI gives tiles and the pill a rounded ring, radius 8.

### a.3 Presentation

See 0.1 and 0.2. One more difference to keep: `runExtension` and Site Info rely on `usedSidebarControls` as the opening click left it. The content must not touch it.

`dismiss` only clears the flag; the anchor closes the popover a run-loop turn later. So Chromium's popup or page info can open while the popover is still up. That is today's order; keep `dismiss()` before the action.

### a.4 Proposed AppKit design

Keep the file and `SiteControlCenterLogic` and `SiteControlCenterLink`.

- **`SiteControlCenterLayout`** (pure, `nonisolated`): from the tile count, whether the pill shows and its width, gives the content size, each tile's frame, the scroll view's frame and document size, and the divider's, pill's and "…" button's frames.
- **`SiteControlCenterViewController`**: `init(model:actions:dismiss:)`. `loadView` makes the view, runs its first update and sets `preferredContentSize`. A new one per open, as today, which also resets the scroll position.
- **`SiteControlCenterView`** (flipped, frames in `layout()`, a `ViewObservation`): a `TextLabel` heading, the grid, a 1 pt divider (`NSBox` separator, or a layer in `separatorColor`), the pill and the "…" button. Its update reads `model.extensionActions` and `model.activeTab?.url`, updates the tiles by `extensionID`, then sets `needsLayout` and the preferred size.
- **Grid:** one flipped document view holding the tiles, always inside an `NSScrollView` (no background, vertical scroller only when it scrolls) whose frame is the grid's, 3 pt larger on each side and at most 318 pt high. With automatic elasticity it doesn't move while everything fits. This is one code path where SwiftUI has two; the alternative is to add the scroll view only past 8 rows.
- **`SiteControlCenterTileView`** (flipped, 51 × 35, doesn't clip): the tile button at (0, 0, 48, 32) and the badge at (37, 21, 14, 14). It owns the one `HoverTracker`, over its whole bounds, which fades the fill and shows the badge. The badge is hidden when it doesn't show (unhide, then fade its alpha over 0.15 s; hide when the fade out ends, as `URLFieldView.fade` does), which keeps it out of the accessibility tree.
- **The tile button: `ExtensionButtonView` with a third style, `.grid`.** It already has the icon drawn as SwiftUI drew it (`ExtensionGlyphView`'s layer-scaled image), the 40% dimming, the separate press dimming, the click that an off action ignores, the context menu on right and Control-click, the swallowed middle click, the tooltip and the label. `.grid` differs in: 48 × 32; no badge text (give `ExtensionGlyphView` a switch); identifier `clair.siteControlsExtension`; no accessibility value; `foreground = .labelColor` for the puzzle piece; and its fill follows the container's hover, not its own. This is less code than a second button class; the cost is one more style in a shared class.
- **`PinBadgeButton: IconButtonView`**, 14 × 14, `hasHoverBackground = false`, `help` "Pin" or "Unpin", glyph `.view` of a small view that draws the circle and the turned pin (`SymbolView.draw` inside a rotated context).
- **+ tile:** an `IconButtonView` subclass with a `FadingFillView` behind a `plus` symbol, built as `ExtensionButtonView`'s tile is.
- **Pill:** a `PlainButtonView` subclass with a `FadingFillView(cornerRadius: 8)`, a `TextLabel` and its own `HoverTracker`. Not an `IconButtonView`: that would register an empty tooltip.
- **"…":** `IconMenuButtonView(glyph: .view(...))` where the glyph view (a `TintedGlyph`) holds a `FadingFillView(cornerRadius: 16)` at the rest colour and a `SymbolView`; inside the button, so it dims with it while the menu is open. `cornerRadius = 16`. `makeMenu = { MenuBuilder.menu([.action(…), .action(…), .separator, .action(…)]) }`, each action `dismiss()` then `openInNewTab`, as `SidebarFooterView.plusMenu` builds its menu.
- **Rounded focus rings** on tiles and the pill: override `drawFocusRingMask`, as `PlainButtonView.focusCornerRadius` does.

Replaced: `IconMenu` by `IconMenuButtonView` and `MenuBuilder`; `IconButtonLabel.Host` by a glyph view; `RowClickCatcher` by the button's own `menu(for:)`; `.tooltip` by `IconButtonView.help`; `ExtensionIcon` by `ExtensionGlyphView`; `SidebarFill.field` and `sidebarHoverFade` by `SidebarFill.fieldColor` and `FadingFillView`.

Deleted: the SwiftUI `SiteControlCenter`, `SiteControlCenterTile`, `AddExtensionTile`, `SiteInfoPill`, `tileFill`, `ExtensionIcon` and `SiteControlCenter.controller`; `SidebarFill.field(_:hovered:)`; the popover code and `PopoverAnchor` in `URLFieldView`; the `.popover` in `PageToolbar`.

`RowClickCatcher`, `sidebarHoverFade`, `SymbolGlyph` and the `isWindowKey` environment entry have two users, this popover and the SwiftUI toolbar. Whichever of the two is rewritten second deletes them; grep before deleting.

### a.5 Tests

Break or change:

- `FillsTests.sidebarFills` compares `SidebarFill.fieldColor` with the SwiftUI `SidebarFill.field`. Once that form is deleted, compare with the literal colours.
- `SiteControlCenterLogicTests`, `PinnedExtensionsGridTests` and `SidebarRootTests.theWindowGetsTheControlsFrames` keep passing if the logic stays and the field still reports the `.siteControls` frame.
- Runtime: `Browser.pinExtensionFromSiteControls` (used by `ExtensionActionTests.testOpeningAPopup` and a `ProfilesTests` test). **The suite runs with the toolbar on, so this drives the toolbar's presentation, not the sidebar's.** It needs `clair.siteControls`, a `clair.siteControlsExtension` element, a `buttons["Pin"]` that appears on hover, a click on it that pins and keeps the popover open, and Esc.
- `tests/probe/compare.sh`'s `controls` state opens it from the sidebar and compares the tree, but captures only the sidebar's strip, which cuts the popover off. Add a state that captures the popover's own rectangle, with one for a hovered tile and one in Dark Mode.

Worth adding:

- `SiteControlCenterLayout`: heights for 0, 3, 4, 31 and 32 extensions (132, 132, 172, 412, 412 and scrolling), tile frames, the pill's absence.
- The view on `FakeBrowser`: order and identifiers; a tile click records `runExtension <id> 0` and dismisses; an off tile does neither; the badge is hidden unless pinned or hovered, and its click records `pin <id>` without dismissing; the + tile and each menu item record `open <url> …` and dismiss; the pill is hidden on `chrome://`; `preferredContentSize` follows the count; a tile keeps its view when the actions change.
- `PopoverAnchorView`: shows when wanted; closing clears; hiding or removing it closes and clears a turn later; a false `wants` closes without clearing. `SidebarFooterTests.theDownloadsButtonOpensTheList` is the pattern, and there is no such test for the URL field today.
- `siteControlCenterPlace`: sidebar, toolbar, a split with the toolbar off after each kind of click, the trailing pane focused.

### a.6 Traps and open questions

- The tile's and the badge's tooltips aren't nested views, so `TooltipCenter` goes by which the pointer entered last; coming in from the overhang, the tile's title can show over the badge. SwiftUI's two `.tooltip`s have the same rule today (Unverified which shows).
- **Owner:** should tiles in the popover show badge text, as pinned tiles do? Today they don't.
- **Owner:** an unpinned badge can't be reached by VoiceOver or the keyboard, since it exists only under the pointer. Keep that, or add a Pin action to the tile?
- **Owner:** hover and badge fades run under Reduce Motion today; the sidebar's AppKit fades (`URLFieldView.fade`) don't. Which here?

## b. The downloads list

### b.1 Behavior and visuals today (Code; sizes Measured on macOS 27.2)

Content is 300 pt wide with 12 pt padding, 276 pt inside: a leading-aligned stack with 8 pt gaps.

- **Rows:** `model.downloads.prefix(8)`, newest first (Chromium sorts by start time, `clair_downloads.mm:261`), only this session's and this window's profile. With none: "No recent downloads", 13 pt, secondary.
- **Divider**, 1 pt.
- **"Show All Downloads":** a plain button, accent colour, 13 pt, 123 × 16 at the leading edge. Opens `chrome://downloads/` in a new tab. It doesn't close the list.

Heights: 73 empty; 88 with one finished download; +39 for each further plain row; 361 with eight.

**A row** is a centre-aligned horizontal stack with 8 pt gaps, the full 276 pt wide:

- Icon, at the body size: `doc` in secondary (15 × 16), or `exclamationmark.triangle.fill` in orange while `needsDecision` (16 × 15).
- A column with 2 pt gaps: the file name (13 pt, label colour, one line, truncated in the middle); then `warningText`, or else the status (10 pt, secondary, **which wraps**: there is no line limit, and next to Keep and Delete it has about 109 pt, so even "This file may be dangerous" takes two lines); then, while in progress with a known size, a linear progress bar 20 pt high as wide as the column.
- Trailing, by state:

| State | Control | Action |
|---|---|---|
| `needsDecision` | system buttons "Keep" (55 × 24) and "Delete" (64 × 24), 8 pt apart | `keepDownload`, `discardDownload` |
| in progress, paused | `xmark.circle`, tooltip "Cancel" | `cancelDownload` |
| interrupted and `canResume` | `arrow.clockwise`, tooltip "Retry" | `resumeDownload` |
| complete | `magnifyingglass`, tooltip "Show in Finder" | `showDownloadInFinder` |
| cancelled, interrupted otherwise | nothing | |

  The symbol buttons are plain: the symbol alone at the body size in the label colour, about 15 × 15, no hover background, dimmed while pressed.

- Row heights: 31 plain; 53 with the bar; with Keep and Delete, the taller of 24 and the text (44 with a two-line warning).
- Status text: "\(received) of \(total)" with `ByteCountFormatter()`, or "Downloading…" when the size is unknown; "Paused"; the size alone with `countStyle: .file` when complete; "Cancelled"; "Failed".
- **Click anywhere on a row but its buttons:** `openDownload` when the state is complete, nothing otherwise. No hover or pressed look.

**While open:** `downloadsDidChange` brings new snapshot objects on every progress step. Rows update in place by `downloadID`, and the popover's height follows: a new row, a bar coming or going, a warning's lines.

### b.2 Accessibility today

- Each row is one element: `.accessibilityElement(children: .combine)` with identifier `clair.downloadRow`. Its buttons aren't elements of their own. Its exact type, label and actions are Unverified; the runtime suite only finds it by identifier and clicks its middle.
- "No recent downloads" is static text. "Show All Downloads" is a button with that label.
- The downloads button (`clair.downloads`) and its value ("50%", "New") are the footer's and don't change.

### b.3 Presentation

See 0.1 and 0.2. Notes that are this popover's:

- Opening marks downloads seen, from the button's click, not from the list.
- `SidebarFooterView.popover` is `private(set)` and a unit test reads it. Keep it as a pass-through to the anchor's.
- While the New Space form shows, the footer hides the downloads button but not the anchor, so an open list would stay (Code; whether it can happen in practice is Unverified).

### b.4 Proposed AppKit design

- **`DownloadsLogic.status(for:)`**: the status wording as a pure function, moved as it is, with its lookups.
- **`DownloadsListViewController`**: `init(model:actions:)`; sizes as in 0.4.
- **`DownloadsListView`**: a plain root with a vertical `NSStackView` (spacing 8, leading alignment) pinned 12 pt from its top, leading and trailing, and a 300 pt width. Arranged: the rows or the empty label, an `NSBox` separator, the link. Give each row and the separator the stack's width; the label and the link keep their own. A `ViewObservation` updates rows by `downloadID`, keeping each view.
- **`DownloadRowView`**: an `ElementView(.group, identifier: "clair.downloadRow")` holding a horizontal `NSStackView` (spacing 8, centred):
  - an `NSImageView` with the 13 pt symbol and its tint;
  - a vertical stack (spacing 2, leading) with the name (`NSTextField` label, `.byTruncatingMiddle`, low horizontal compression resistance), the status (a wrapping label, 10 pt, secondary) and an `NSProgressIndicator` (bar, determinate), hidden when it doesn't apply (a stack view drops hidden views);
  - a flexible gap;
  - `NSButton(title:target:action:)` for Keep and Delete, or one `IconButtonView` (13 pt regular symbol, `foreground = .labelColor`, `hasHoverBackground = false`, `help` as the tooltip, sized as the symbol).
- **The row's click:** `hitTest` returns the row for everything but its controls; `mouseDown` and `mouseUp` inside open a complete download. Not a gesture recognizer, which would also fire for clicks on the buttons inside.
- **"Show All Downloads":** a `PlainButtonView` subclass with a `TextLabel` in `controlAccentColor` that dims to 0.75 while pressed, and an intrinsic size of its text.

Deleted: the SwiftUI `DownloadsList` and `DownloadRow`, `DownloadsList.controller`, and the popover code and `PopoverAnchor` in `SidebarFooterView`.

### b.5 Tests

Break or change:

- `SidebarFooterTests.theDownloadsButtonOpensTheList` reads `footer.popover` and waits 0.8 s for the close animation. It passes unchanged if the property stays.
- Runtime `DownloadsTests.testDownloadsButtonShowsProgressAndUnseenDownloads`: needs a `clair.downloadRow` element in the app's tree whose middle, when clicked, opens a finished download. The middle must not land on a button.
- `compare.sh`'s `downloads-list` and `downloaded-list` states capture the sidebar's strip only; the list hangs over the page. Add a capture of the popover's rectangle, and states for a running download and one that needs a decision.

Worth adding:

- `DownloadsLogic.status` for every state.
- The view on `FakeBrowser.setDownloads`: at most 8 rows; the empty text; each state's control and what it records (`cancelDownload a`, `resumeDownload a`, `showDownload a`, `keepDownload a`, `discardDownload a`); a click on a complete row records `openDownload a`, and on any other nothing; the link records `open chrome://downloads/ …`; a row keeps its view across a progress update; `preferredContentSize` grows with a row and with the bar, and isn't set again when nothing changed.

### b.6 Traps and open questions

- `NSTextField(wrappingLabelWithString:)` makes a **selectable** label, which takes clicks and starts a selection. Turn that off.
- A wrapping label reports its height only once it knows its width: lay out before reading `fittingSize`.
- The sizes above are macOS 27.2's. Don't hard-code them; on macOS 15 the buttons and the bar are other sizes, in SwiftUI too.
- **Owner:** the row becomes a group with its buttons inside as their own elements, labelled by their tooltips. Today they're folded into the row, and their names are whatever SwiftUI derives from the symbols. I think the group is better for VoiceOver, but it changes the tree.
- **Owner:** should "Show All Downloads", or opening a file, close the list? Neither does in code. Whether the popover survives the new tab or the other app coming forward is Unverified.

## c. `IconMenu`, `IconButtonLabel.Host`, `IconMenuButtonView`, `MenuBuilder`, and the extension views

**`IconMenu`** (`IconButton.swift`) wraps `IconMenuButtonView` for SwiftUI and builds its menu as `NSHostingMenu(rootView: content())`. The Site Control Center is its only user (Code: no other `IconMenu(` in `native/`). Delete it and `IconMenuWrapper`.

**`IconButtonLabel.Host`** is an `NSHostingView<AnyView>` used as the button's glyph when a wrapped button's label isn't a bare `SymbolGlyph`. Every remaining `IconButton` call, all in `PageToolbar`, uses `IconButton(systemImage:)`, so after the Site Control Center goes nothing reaches it. Delete `Host`, the non-symbol branches of `IconButtonLabel`, and `IconButtonStyle` (it only styles the hosted label). If the toolbar is still SwiftUI then, `IconButton` can lose its `Label` type parameter; keep `IconButton(systemImage:…)` exactly, since `PageToolbar` and `ToolbarButtonSizeTests` call it, and keep `EnvironmentValues.isWindowKey`. If the toolbar was rewritten first, the whole of `IconButton.swift` goes with this work.

**`IconMenuButtonView`** (`IconButtonView.swift:333`) is the AppKit menu button: `makeMenu` is called as it opens; the press opens the menu (no click on release); it is drawn pressed while the menu is open; the menu goes 3 pt below and 5 pt to the leading side, or above when the screen has no room below; role menu button with `help` as its title and no label; Space and VoiceOver's press open it, the latter a turn later because the menu runs its own loop. Other users: the footer's +, the Space header's More and the compact top row's menu. No change needed.

**`MenuBuilder`** is how every AppKit view here builds a menu: `MenuBuilder.menu([Entry])` with `.action`, `.checked`, `.disabled`, `.submenu`, `.icon`, `.disabledSubmenu` and `.separator`. `autoenablesItems` is false. Each item holds its closure in `representedObject` and targets a shared object, so capture `actions` and the controller weakly. Open a context menu from `menu(for:)`, and for a Control-click from `mouseDown` with `NSMenu.popUpContextMenu`, as `ExtensionButtonView` and `URLFieldView` do.

**`ExtensionsMenu`** (menu bar): rebuilt in `menuNeedsUpdate` from the main window's `extensionActions`, all A to Z by name (not pinned first), a disabled item for an action that's off, then "Add Extension…" and "Manage Extensions…" from `SiteControlCenterLink`. Choosing one is `runExtension(id, pinned: false)`. Its fallback icon is `puzzlepiece.extension`, not the tiles' `puzzlepiece`. It shares the two "…" strings' keys with the Site Control Center under other comments; the catalog joins them, so keep both comments as they are.

**`PinnedExtensions.swift`**: `ExtensionGlyphView` (icon, puzzle fallback, badge, 40% when off, per-piece press dimming) and `ExtensionButtonView` (styles `.tile` and `.toolbar`; identifier `clair.extensionAction`; value is the badge text) are what a.4 builds on. `PinnedExtensionsView.show` is the pattern for keeping views by ID and re-adding only when the order changes. `ToolbarExtensionButton` is the toolbar's wrapper and not part of this work.

Tests: `IconButtonViewTests.accessibility` uses `IconMenuButtonView` directly and is unaffected. Nothing tests `IconMenu` or `Host`.

## d. Chromium's bubbles and these controls

How it works (Code):

- Controls report frames. The sidebar's go `URLFieldView.onControlFrames` → `SidebarTopView` → `SidebarRootView.reportFrames` → `controlFramesChanged`, in the sidebar's coordinates; `SidebarTopView` leaves the field's out while it's hidden. The toolbar's go through `AnchorFramesKey` to `toolbarControlFramesChanged(_:pane:)`, in the hosting view's coordinates, the focused pane's only.
- `BrowserWindowController.anchor(for:indicator:extensionID:)` lays the window out and asks `AnchorResolver`: the sidebar's control (trailing edge) when `bubblesInSidebar` and the sidebar is in place; else the toolbar's (bottom edge) while it shows; else the sidebar's when in place; else the card's top-leading corner, 40 pt in.

Where it touches the popovers:

- **The sidebar's `.siteControls` frame is the popover anchor's frame**, the place where the button shows on hover. Page info ("Site Info"), permission prompts and unpinned extensions' popups hang from it, so it must be reported whether or not the button or the popover shows. `SidebarRootTests.theWindowGetsTheControlsFrames` pins it down.
- A tile in the Site Control Center runs with `pinned: false`, so Chromium answers with `showExtensionPopup(… anchor: .siteControls)`. The popup opens beside that rectangle, or at the card's top-trailing corner while the toolbar shows and the bubbles aren't in the sidebar. `ExtensionPopupWindow` treats a click in the anchor rectangle as "close only".
- Both are asked for just after `dismiss()`, while the popover is still closing.
- **The Site Control Center's own place is not the resolver's.** From a revealed sidebar it hangs from the sidebar's button, where the resolver would fall back to the card's corner, and it always hangs below, where sidebar bubbles hang to the trailing side. Don't route it through `AnchorResolver`.
- `.downloads` is reported and resolved, but nothing in `engine/` asks for `ClairAnchorKindDownloads` (Code: it appears only in `ClairHost.h`). Leave it.
- Possible existing bug, found while reading and Unverified: when a pane that expanded under the pointer becomes the focused one, its frames were dropped as "not focused" and may not be reported again, so `toolbarFrames` can still be the other pane's. It doesn't affect the design in 0.2, which doesn't use those frames. Worth a look by whoever rewrites the toolbar.

## Order of work, and what only the owner can say

Suggested order, each step shippable: (1) `PopoverAnchorView` and `siteControlCenterPlace`, used by the sidebar's two views and the toolbar, with the SwiftUI content unchanged; (2) the downloads list; (3) the Site Control Center, then the deletions in `IconButton.swift` and `Fills.swift`. Step 1 changes no pixels and can be compared with `compare.sh` as it stands.

Owner's calls, gathered: whether an open Site Control Center may close, not move, when its button goes away (0.2); badge text on the popover's tiles (a.6); Pin for VoiceOver and the keyboard (a.6); Reduce Motion (a.6); the download row as a group (b.6); whether the list closes on "Show All Downloads" (b.6); and whether this work is ordered before or after the toolbar's rewrite, which decides if the `SiteControlCenterAnchor` wrapper is ever written.

The toolbar's brief in the same folder (`brief-toolbar.md`) also proposes extracting the popover presenter from `URLFieldView` and hanging the popover from an anchor view laid over the button, and it reports the same stale-frames bug and the same race. The two briefs agree; whichever lands first should write `PopoverAnchorView`.
