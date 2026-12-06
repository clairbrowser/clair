# Brief: the page toolbar in AppKit

> Research for `migrate-window-to-appkit`, written before the work started, from `main` at `aa6330b6`. Where this brief and `../design.md` differ, `design.md` wins: it holds the decisions made since, and D18 answers this brief's open questions. Other briefs it names are in this folder.

Scope: `PageToolbar` (the tab's toolbar, a split's pane headers, the Peek's toolbar) and its SwiftUI bridges. Paths are relative to `native/ClairUI/` unless they start with another folder. Anything marked **unverified** was read from code but not checked on a running app (this research was read-only).

Nothing here touches an engine input: `native/ClairHost.h`, `engine/overlay/` and `engine/patches/clair/` stay as they are, so the engine key doesn't change.

Two sources worth reading beside the code:

- `openspec/changes/archive/2026-11-22-add-page-toolbar/design.md` (D1 to D9) and `openspec/changes/archive/2026-11-26-add-split-view/design.md` D9.
- The sidebar migration's design, deleted from the tree: `git show 43e7a705:openspec/changes/migrate-sidebar-to-appkit/design.md`, D16, D20 and D22. Its "what it found" lists are the best record of where AppKit and SwiftUI differ.

---

## 1. What the toolbar is today

### 1.1 Hosting and slots

`BrowserWindowController` owns three `NSHostingView<PageToolbar>` (`BrowserWindowController.swift:51-53`, built at 130-132, given `actions: self` and `sizingOptions = []` at 146-150), one per `PageHeaderSlot` (`PageToolbar.swift:69-74`):

| Host | Slot | Placed by | Shows |
|---|---|---|---|
| `toolbarHost` | `.pane(0)` | `rootView.card.toolbar` | the tab's toolbar, or the leading pane's header while split |
| `secondToolbarHost` | `.pane(1)` | `rootView.secondCard.toolbar` | the trailing pane's header. `secondCard` is hidden outside a split |
| `peekToolbarHost` | `.peek` | `card.peekToolbar` of whichever card holds the Peek (`BrowserWindowController.swift:779, 786`) | the Peek's toolbar |

`PageCardView` only places them (`PageCardView.swift:55-78`, `layoutToolbar` 518-530). Its `toolbar` and `peekToolbar` properties are typed `NSView?`, so **`PageCardView` needs no change** to take AppKit views.

- Frame: `(0, 0, container width, 32)` in `container` (the tab's and panes') or `peekContainer` (the Peek's). `ToolbarArrangement.height = 32`.
- A 1 pt `DynamicFillView` line (`ToolbarFill.line`: black 5% light, white 8% dark) sits at y = 32, **over the page's top row**, not inside the toolbar. It ignores clicks. It stays in `PageCardView`.
- Hidden with `isHidden` when `contentTop == 0` (`showsToolbar` false or `isBare`, i.e. page full screen). `BrowserRootView.layout` sets `pane.showsToolbar = model.showsPageHeader` (`BrowserRootView.swift:425-428`). Hidden views leave the accessibility tree, which the runtime tests rely on.
- z-order in `container`: `pageHolder`, `dragStrip`, **toolbar**, `toolbarLine`, then the Peek's `wash` and `peekClickCatcher`. So behind a Peek the toolbar is washed, shrunk by `cardScaler`'s `sublayerTransform`, and covered by the click catcher: a click on it closes the Peek.
- The Peek's toolbar shows only when `showsPageHeader` and a Peek is open (`PageCardView.swift:497-499`). It is inside `peekContainer`, so it rides the Peek's grow animation with no code of its own.

### 1.2 What each slot shows: `PageHeaderContent`

`PageToolbar.content` (`PageToolbar.swift:143-152`) maps slot and model to `PageHeaderContent` (11-65):

- `.peek` slot: always `.peek`.
- `.pane(i)` slot with no split: `.tab` (also for `i == 1`, whose card is hidden).
- `.pane(i)` slot with a split: `.pane(leading: i == 0, toggle: model.headerPolicy.togglePane == i, expanded: split.focusedIndex == i || model.hoveredPane == i)`.

| | `.tab` | `.peek` | `.pane` collapsed | `.pane` expanded |
|---|---|---|---|---|
| Sidebar toggle | yes | no | only with `toggle` (leading pane, toolbar preference on) | same |
| Back, forward | yes | yes | yes | yes |
| Reload | yes | yes | **no** | yes |
| Not-secure, link, host | yes | yes | yes | yes |
| Indicators, pinned extensions | yes | no | no | yes |
| Site controls | yes | no | no | yes |
| Split button | yes | no | no | yes |
| Close (×) | no | no | yes | yes |
| Identifier | `clair.toolbar` | `clair.peekToolbar` | `clair.paneToolbar.0` / `.1` | same |
| Label | "Toolbar" | "Peek toolbar" | "Pane toolbar" | same |

"Expanded" is the focused pane, or the pane under the pointer. The hover comes from `PageCardView`'s own tracking area (`.activeInKeyWindow`, whole card; `PageCardView.swift:253-268`) through `card.onHover` to `model.hoveredPane` (`BrowserWindowController+Split.swift:19-28`). It is not the toolbar's hover.

The tab each slot reads (`PageToolbar.swift:190-195`): `.peek` → `model.peekTab`; `.pane(i)` → `model.toolbarTab` with no split (the Peek's **parent** while a Peek shows, nil while a still shows), else `model.paneTab(i)`.

`isOtherPane` (161-164) = the slot is a pane of a split and not the focused one. `paneTabID` (155-158) = that pane's tab while split, else nil.

### 1.3 Where controls go: `ToolbarArrangement`

`ToolbarLayout.swift:16-141`. A pure function of the toolbar's width and a `Content`. All x values are centres from the toolbar's leading edge; everything is centred vertically on y = 16.

- **Leading slots**: centres 21, 57.75, 94.75, 132, then +37 each. The always-shown leading controls take the first `leadingCount` slots; reload takes the next. So reload is at **132** in the tab's toolbar and a pane with the toggle, and at **94.75** in the Peek's toolbar and a pane without the toggle.
- **Trailing slots**: slot k is centred at `width − 21 − 36k`. Fixed controls first, from the edge: × (panes), split button, site controls. Then the pinned extensions, **last pinned nearest the site controls**, first pinned farthest. Then the indicators, the first one nearest the extensions.
  - Tab: split 21, site controls 57, extensions 93, 129…
  - Pane, expanded: × 21, split 57, site controls 93, extensions 129…
  - Pane, collapsed: × 21 only. Peek: none.
- **Host**: centred on `width / 2`, 24 pt tall. Ideal width = `ceil(text width in 13 pt medium) + 2 × 6.5`. Its `Content.hostWidth` comes from `ToolbarArrangement.hostWidth(for:)`.
- **Link**: centred `hostMinX − 9.5` (`linkWidth` 19). The button itself is **22 × 24** (`PageToolbar.swift:243`, a literal), so it overlaps the host's frame by 1.5 pt and is declared after the host, so it is on top there.
- **Not-secure**: a 16 × 24 box centred `(hostMinX − 19 if the link shows, else hostMinX) − 2 − 8`.
- **Leaving controls out** (clearance 8 pt):
  1. Leading: if reload's slot end + 8 would pass the host's ideal left edge (less the link's 19 and the not-secure's 18), **reload and the link go together**. With `hasReload` false (a collapsed pane) the link stays whatever the room.
  2. Trailing: extensions go one at a time, **first pinned first**, while the trailing group's start − 8 is inside the host's ideal right edge. Indicators and fixed controls are never left out.
  3. Then the host narrows, keeping its centre: `max(0, min(ideal, 2 × min(trailingRoom, leadingRoom)))`. In a 210 pt pane it can reach 0.

Today SwiftUI decides *which controls to build* from `@State width` (set by `onGeometryChange`) and *where they go* from `ToolbarLayout.placeSubviews`, which recomputes the arrangement with the real bounds. Both use the same function.

### 1.4 Every control

All buttons are `IconButtonView` or a subclass, shown through SwiftUI wrappers. Common behavior comes from `IconButtonView.swift`:

- Glyph `secondaryLabelColor`; `tertiaryLabelColor` while disabled **or** while the window isn't key (`dimsWhenInactive`, default true).
- Disabled: whole content at 0.5 opacity, no hover fill, `hitTest` returns nil, so the press goes to the toolbar's background (and moves the window).
- Pressed: content at 0.75 opacity, instantly. Dragging out un-presses, dragging back re-presses, release inside clicks.
- Hover fill: `labelColor` at 0.08 opacity, corner radius 6, continuous corners, fades 0.15 s ease-out. Hover works in a window that isn't key (`HoverTracker(staysWithoutKey: true)`).
- First click in a window that isn't key acts (`acceptsFirstMouse`).
- Tooltip through `TooltipCenter` (470 ms rest), with key caps for `shortcut`.
- Accessibility: role button, label = `help`, enabled = `isEnabled`, press = `onClick`, no children.

| Control | Class today | Size | Glyph (pt, weight) | Tooltip, shortcut | Identifier | Enabled when | Click | Menu |
|---|---|---|---|---|---|---|---|---|
| Sidebar toggle | `IconButtonView` | 32 × 24 | `sidebar.left` 14 medium | "Hide sidebar", or "Show sidebar" while `model.sidebar.isHidden`; ⌘ S | `clair.hideSidebar` | always | `toggleSidebar()` | none |
| Back | `HistoryButtonView` | 32 × 24 | `arrow.left` 14 medium | "Go back"; ⌘ [ | `clair.back` | `tab.canGoBack` | `onPane { goBack() }` | history menu |
| Forward | `HistoryButtonView` | 32 × 24 | `arrow.right` 14 medium | "Go forward"; ⌘ ] | `clair.forward` | `tab.canGoForward` | `onPane { goForward() }` | history menu |
| Reload / Stop | `ReloadButtonView` | 32 × 24 | `arrow.clockwise` / `xmark` 14 medium | "Reload this page", ⌘ R / "Stop loading this page", esc | `clair.reload` | see below | see below | none |
| Not-secure | SwiftUI `Image` | 16 × 24 box | `lock.slash.fill` 11 regular, red | "Site is not secure" | `clair.notSecure` | n/a | none | toolbar's menu |
| Host | SwiftUI `Text` | host width × 24 | 13 pt medium | none | `clair.urlField` | always | `onPane { editURL() }` | toolbar's menu |
| Link | `IconButtonView` | **22** × 24 | `link` 12 medium | "Copy URL"; ⇧ ⌘ C | `clair.copyURL` | always | `copyURL(of: paneTabID)` in a split, else `copyURL()` | none |
| Indicator | `IconButtonView` | 32 × 24 | from `URLFieldView.indicatorSymbols`, 12 regular, fixed red | "Camera", "Microphone", "Location", "Screen sharing" | none | always | `onPane { showSiteControls(indicator:) }` | none |
| Pinned extension | `ExtensionButtonView(style: .toolbar)` | 32 × 24 | 16 pt icon in a 24 pt box; `puzzlepiece` 13 without an icon; badge bottom-trailing | `action.title` | `clair.extensionAction` | always (a click does nothing while the action is off; glyph at 0.4) | `onPane { runExtension(id, pinned: true) }` | `contextMenu(forExtension:)` |
| Site controls | `IconButtonView` | 32 × 24 | `slider.horizontal.2.square` 18 regular | "Site Control Center" | `clair.siteControls` | `tab != nil` | `onPane { model.isSiteControlCenterOpen = true }` | none |
| Split | `SplitButtonView` | 32 × 24 | `square.split.2x1` 18 regular | "Split view" | `clair.splitButton` | always | opens its menu | (its click is the menu) |
| Close | `IconButtonView` | 32 × 24 | `xmark` 14 medium | "Close tab"; ⌘ W | `clair.closePane` | always | `close(tab: paneTabID)` | none |

Details that are easy to miss:

- **`onPane`** (`PageToolbar.swift:168-174`): if this is the other pane, `focusPane(paneTabID)` first; then `model.usedSidebarControls = false`; then the action. Every slot runs the middle line, the tab's toolbar and the Peek's included. The engine acts on its active tab, which the pane becomes at once, and the window hears of the new active tab **in the same call**: `TabStripModel::ActivateTab` tells its observers before it returns, and the bridge's `activeTabChanged` calls `flush` directly (`clair_browser_bridge.mm:475-479`; only `postFlush` waits a turn), so `activeTabDidChange` has set `model.activeTabID` when `focusPane` returns. The views that observe the model update a turn later. (An earlier form of this said the window heard a turn later; checked on 2026-12-06 against the runner's tree.)
- **Not everything uses `onPane`**: the toggle, the link and × don't focus the pane. The split button focuses it itself (342) but doesn't touch `usedSidebarControls`.
- **History menu** (183-186): runs `onPane {}` first, then `actions.historyMenu(direction)`. `HistoryButtonView` opens it on a right click or Control-click at `(0, bounds.maxY + 4)`, only while enabled (`NavigationButtons.swift:18-41`).
- **Reload** (360-362, 410-431):
  - Focused pane, tab or Peek: `isLoading = model.reloadStop.mode.visible == .stop`; enabled = `tab != nil && reloadStop.isEnabled`; click = `reloadOrStop()`.
  - Other pane: `isLoading = tab.isLoading`; enabled = `tab != nil`; click = `reloadOrStop(pane: paneTabID)`.
  - Hover: `reloadButtonHovered(true)` only when not the other pane; `reloadButtonHovered(false)` always.
  - There is one `ReloadStopState` per window. The tab's toolbar behind a Peek and the Peek's toolbar both read it.
- **Host** (436-454): text is `URLDisplay.text(for: tab)`, or `URLDisplay.placeholder` ("Search or Enter URL…"). Color `Color.primary.opacity(0.75)`, placeholder `Color.secondary`. One line, tail truncation, 6.5 pt padding each side. Hover fill: black 7% light, white 10% dark (`ToolbarFill.hostHover`), radius 6. `.rect(cornerRadius:)` defaults to **continuous** corners. Accessibility: one element, label = the text, button trait.
- **Site controls**: `.allowsHitTesting(!model.isSiteControlCenterOpen)` (475). The popover is presented by this button only when `!isOtherPane && !model.bubblesInSidebar` (478-483), arrow edge bottom, content `SiteControlCenter`.
- **Split menu** (334-352): in a split, `SplitLogic.paneMenu(isLeading:)`; else `SplitLogic.singlePageMenu(shown:today:)` with favicons. Entries map to `split(tab:with:side: .trailing)`, `splitWithNewTab`, `swapSplit(of:)`, `separateSplit(of:)`, `close(tab:)`. Today the entries and a favicon dictionary are rebuilt on every body evaluation; build them when the menu opens instead.
- **Toolbar's menu** (498-529): "Copy URL" when the tab has a URL to show, then a separator and "Hide Toolbar" (`ToolbarPreference.menuTitle(isOn: true)`) only while `model.showsToolbar`. So a pane header with the toolbar off offers Copy URL alone, and nothing on a new tab page. `PageToolbar.menuItems(canCopy:showsToolbar:copy:hide:)` is static and unit-tested.
- **Background**: `ToolbarFill.background` (white 238/255 light, white 0.17 dark), a fixed grey.
- **Window not key**: glyphs go tertiary. The host's text, the not-secure lock, the indicators' red and extension icons don't change. `isWindowKey` reaches the buttons through a SwiftUI environment value set from `model.isWindowKey` (304).

---

## 2. Animations

| What | Curve, duration | Trigger | Where |
|---|---|---|---|
| A pane header's controls coming and going | ease-in-out, 0.15 s; **none with Reduce Motion** | `PageHeaderContent` changes while the same split stays shown | `PageToolbar.swift:296-299` |
| Icon button hover fill | ease-out, 0.15 s (opacity 0 ↔ 0.08) | pointer enters or leaves | `IconButtonView.updateChrome` |
| Host hover fill | ease-out, 0.15 s (`sidebarHoverFade`) | pointer enters or leaves the host | `PageToolbar.swift:447` |
| Reload ↔ stop glyph crossfade | ease-in-ease-out, 0.1 s; none with Reduce Motion or before the view is in a window | `isLoading` changes | `NavigationButtons.swift:100-108` |
| Tooltip | shows after 470 ms; its window fades in over 0.1 s | pointer rests | `Tooltip.swift` |

The first row needs care. `.animation(.easeInOut(0.15), value: content)` animates **everything that changes in the update where `content` changed**:

- controls inserted or removed fade (`.transition(.opacity)`, which is also SwiftUI's default);
- controls that stay but move or resize **slide**: the host narrowing or widening, the link and not-secure following it. Split view's design D9 states this on purpose: "the host sliding to make room". In a pane of ordinary width nothing moves and only fades show.

`.transaction(value: model.shownSplit?.paneIDs) { $0.animation = nil }` sits inside it and wins: when the split's pane IDs change (a split appears, ends, or its panes swap), the header swaps at once.

So the cases that animate are: the pane's focus changing, the pointer entering or leaving the other pane, and (incidentally) the toolbar preference flipping while a split shows, which adds or removes the leading pane's toggle and slides back and forward 37 pt.

**Deliberately not animated**:

- showing or hiding the toolbar (the preference; add-page-toolbar's non-goals);
- switching tabs, and a split appearing or ending;
- controls left out or brought back as the window resizes;
- an indicator or a pinned extension appearing or going on its own;
- the link and not-secure icons on navigation; the host's text changing;
- pressed, disabled and window-not-key looks.

---

## 3. Window dragging, double-click, and hit testing

The toolbar's SwiftUI background is a `ZStack` (`PageToolbar.swift:490-496`):

1. the grey;
2. `TitleBarAreaView` (`TitleBarArea.swift:58-76`): `mouseDownCanMoveWindow` false, `acceptsFirstMouse` true; `mouseDown` calls `onDoubleClick` when `clickCount == 2`, else `window.performDrag(with:)` unless the window is full screen. `onDoubleClick` is `actions.titleBarDoubleClicked()` (`BrowserWindowController.swift:890-893`: nothing in window or page full screen, else the System Settings double-click action);
3. `RowClickCatcher.CatcherView` over the whole toolbar: its `hitTest` returns itself **only** while `NSApp.currentEvent` is a right or other mouse down/up, or a Control + left mouse down. It opens the toolbar's menu; a middle click is swallowed.

Above the background are the controls. What a press does:

| Press on | Left | Right or Control-click |
|---|---|---|
| Blank area | drags the window; a double-click acts as the title bar's; works on the first click of a window that isn't key; independent of the page-top drag preference | toolbar's menu |
| Disabled button | as blank area (`hitTest` nil) | toolbar's menu |
| Enabled plain button | click on release | nothing (**unverified**) |
| Back, forward | click on release | history menu below the button |
| Pinned extension | click on release | the extension's menu |
| Host | opens the command bar. A drag from it doesn't move the window (**unverified**) | toolbar's menu (a second catcher overlaid on the host) |
| Not-secure lock | as blank area: it is a SwiftUI image with no gesture, so the background view gets the press (**unverified**) | toolbar's menu |
| Site controls while the Site Control Center is open | passes through to the blank area; the transient popover closes on that press | toolbar's menu |

Other points:

- The Site Control Center's flag is one per window, so **every** site-controls button, the sidebar's included, ignores clicks while it is open (arc-site-control-center D2: the press that closes the popover mustn't reopen it).
- Each wrapped button carries `.gesture(TapGesture())` so a SwiftUI tap around it doesn't also fire. That is a SwiftUI workaround and has no AppKit equivalent.
- **The toolbar overlaps the title bar's drag region.** The card is 10 pt below the window's top and the window has a transparent title bar with no `NSToolbar` (`WindowStyle.apply`, `BrowserWindowController.swift:1504-1516`), about 28 pt tall (its height on macOS 27 is **unverified**), so roughly the toolbar's top 18 pt is where the window server drags the window itself. Migration design D22 found that an enabled cell-less control blocks that drag, a disabled one doesn't, and AppKit recomputes the region only when a view in the window is hidden or shown. `IconButtonView.refreshWindowDragArea` (132-136) exists for this. `NSHostingView` used to keep the region current for the toolbar; the AppKit toolbar must not regress this (see traps).

---

## 4. Control frames for Chromium's bubbles

### 4.1 The toolbar's path today

1. `.anchorFrame(_:)` (`PageToolbar.swift:89-105`) puts a `GeometryReader` behind a control and writes its frame, in the coordinate space named `clair.toolbar` (top-left origin), into `AnchorFramesKey`. Tagged: each indicator (`.indicator(rawValue)`), each kept pinned extension (`.extensionAction(id)`), and the site controls (`.siteControls`).
2. `.onPreferenceChange` (306-312) calls `actions.toolbarControlFramesChanged(frames, pane: index)` for pane slots. The Peek's toolbar reports nothing.
3. `BrowserWindowController.toolbarControlFramesChanged` (1281-1287) **keeps the frames only if `pane` is the focused pane**, and remembers which pane (`toolbarFramesPane`).
4. `anchorResolver` (988-1003) converts them with `reportingHost.convert(frame, to: nil)` at the time it's asked and builds an `AnchorResolver` with `toolbarShown = showsPageHeader && !isPageFullscreen`, `prefersSidebar = model.bubblesInSidebar`, and the focused card's frame.
5. Callers:
   - The engine: `ClairWindow.anchor(for:indicator:extensionID:)` (981-984), which first runs `rootView.layoutSubtreeIfNeeded()`. In the overlay the only caller is `ClairBrowserWindow::SiteControlsAnchorInScreen` (`clair_browser_window.mm:2978-2988`), which asks for **site controls only** and uses only the rect. Indicator and extension kinds are never asked for by the engine.
   - `showExtensionPopup` (1019-1040): the extension's rect is the popup's anchor (a click on it closes the popup); while the toolbar shows and bubbles aren't in the sidebar, the popup opens at the focused card's top-trailing corner, 40 pt in.

`AnchorResolver` (`AnchorResolver.swift`) order: the sidebar's control if `prefersSidebar && sidebarInPlace`; else the toolbar's (edge bottom) if `toolbarShown`; else the sidebar's if in place; else the card's top-leading corner + 40 pt.

**A latent bug in step 3** (**unverified** on a running app, but the logic is plain): with pane 0 focused, move the pointer over pane 1 (its header expands and reports frames, which are dropped because pane 1 isn't focused), then click in pane 1 to focus it. Pane 1's header doesn't change, so SwiftUI reports nothing; pane 0's header collapses and reports an empty set, which is dropped. `toolbarFrames` still holds pane 0's old frames, so a permission prompt anchors to the wrong pane.

### 4.2 What the sidebar does

Push, in three relays:

- `URLFieldView.layout()` (251-301) computes the site-controls anchor (where the button shows on hover, reported even while the button is hidden) and each indicator's frame, and calls `onControlFrames`.
- `SidebarTopView.reportFrames()` (145-154) adds each extension tile and converts to its own coordinates. It runs from `layout()`, from the field's callback and from `PinnedExtensionsView.onLayout`.
- `SidebarRootView.reportFrames()` (262-270) merges the top's and the footer's frames (the downloads button), drops repeats, and calls `actions.controlFramesChanged`.
- `BrowserWindowController.controlFrames` keeps them in the sidebar's coordinates and converts when asked.

This copies SwiftUI's preference key. It works and `SidebarRootTests` pins it, but it is three layers of callbacks fired from layout to keep a cache that is only read on demand.

---

## 5. Overlap with the sidebar

The **button classes are already shared**: `IconButtonView`, `HistoryButtonView`, `ReloadButtonView`, `SplitButtonView`, `ExtensionButtonView` (two styles). What differs is configuration and the containers.

| Toolbar control | Sidebar counterpart | Differences |
|---|---|---|
| Sidebar toggle | `TopRowView.hideSidebar` (`TopRowView.swift:67-69, 94-96, 141-148`) | Sidebar: 32 × 32, glyph 16; tooltip "Lock sidebar" while hidden and revealed, else "Hide sidebar", never "Show sidebar"; shown only in the full row. Toolbar: 32 × 24, glyph 14; "Show sidebar" / "Hide sidebar". Same identifier, shortcut and action. |
| Back, forward | `TopRowView.back`, `.forward` (70-75, 97-107) | Sidebar: 32 × 32 (28 in the compact row), glyph 16; enabled from `model.canGoBack` / `canGoForward` (the active tab). Toolbar: 32 × 24, glyph 14; enabled from the slot's tab; focuses the pane first. Same identifiers, tooltips, shortcuts. |
| Reload | `TopRowView.reload` (76-78, 108-110, 151-159) | Sidebar: 32 × 32, glyph 16; always the window's `reloadStop`. Toolbar: 32 × 24, glyph 14; the other pane follows its own tab. |
| Host | `URLFieldView` (`text`, `label`, `fill`) | Sidebar: a 36 pt field, radius 10, always filled (4.5% → 9% black; 15% → 20% white), text 13 regular at `primary` 0.85, leading-aligned, a magnifier on the new tab page, buttons on hover, menu "Copy URL" + "Show as Toolbar". Toolbar: 24 pt, radius 6, filled only under the pointer (7% black, 10% white), 13 **medium** at `primary` 0.75, centred, no magnifier, menu "Copy URL" + "Hide Toolbar". Same identifier `clair.urlField`, role and label. |
| Not-secure | `URLFieldView.NotSecureMark` (482-556, private) | Same symbol, size, red, tooltip, identifier, label. Sidebar: at the text's leading edge, its box the symbol's alignment rect. Toolbar: centred in 16 × 24. |
| Link | `URLFieldView.copy` (93-95, 128-132) | Sidebar: 28 × 28, radius 7, glyph 14, shown on sidebar hover. Toolbar: 22 × 24, radius 6, glyph 12, shown whenever kept. Same identifier, tooltip, shortcut. |
| Indicators | `URLFieldView.showIndicators` (203-221) | Sidebar: 22 × 28, glyph 11, **no hover fill**, `systemRed`, first indicator leftmost; sets `usedSidebarControls = true`. Toolbar: 32 × 24, glyph 12, hover fill, first indicator rightmost; `onPane`. Same symbols and labels (one shared list). |
| Site controls | `URLFieldView.siteControls` + `PopoverAnchor` + `NSPopover` (96-101, 133-142, 383-459) | Sidebar: 28 × 28, radius 7, on hover, hidden without a tab; sets `usedSidebarControls = true`. Toolbar: 32 × 24, radius 6, always, disabled without a tab. Same glyph, identifier, tooltip. |
| Pinned extensions | `PinnedExtensionsView` of `ExtensionButtonView(style: .tile)` | One class already. Tile: 28 pt tall grid, 18 pt icon, field fill. Toolbar: 32 × 24, 16 pt icon, icon-button hover. |
| Split, close | none | Toolbar only. |
| Blank area | `TopRowView` is a `TitleBarAreaView`; `SidebarRootView.mouseDown` drags | Same behavior. |

The English tooltips are the same keys in both places but with **different translator comments**, so each is one catalog entry holding two comment lines.

### Is one shared implementation realistic?

**Not at the container level.** The sidebar splits these controls across two views with full, compact and stripped rows, buttons that appear on hover, a magnifier, a wrapping grid of tiles and its own metrics. The toolbar is one row placed by `ToolbarArrangement` with a fade between pane states. A single view covering both would be mostly mode switches.

**Recommendation: share below the container.** Keep `TopRowView` and `URLFieldView`, write one new container for the toolbar, and share these pieces:

1. **The Site Control Center's popover presenter**, extracted from `URLFieldView` (`showPopover`, `closePopover(handingOver:)`, `popoverDidClose`, `acknowledgeClosed`, `PopoverAnchor`). This is about 70 lines of lifecycle rules that the toolbar needs word for word, with "does this presenter own it now" as the only variable. Highest value.
2. **`NotSecureMark`**, moved out of `URLFieldView` to file scope. It already handles the symbol's half-point alignment inset and its tooltip's tracking after being hidden.
3. **A fade helper** for "show or hide a control with a fade, hidden once it's out", which `URLFieldView.fade` (226-243) already is, parameterized by timing function.
4. **Optionally, factories for the configured controls** (one function per control returning the button with its glyph, identifier, tooltip and shortcut for a sidebar or toolbar metric set), used by `TopRowView`, `URLFieldView` and the toolbar. It guarantees the spec's "same controls in the toolbar or the sidebar" and removes about ten duplicated lookups. Cost: it touches views that `compare.sh` has already verified, and merging the lookups changes the catalog's comments. Do it as a separate commit after the toolbar matches, or leave it out.

**Main alternative:** leave the sidebar untouched and let the toolbar duplicate the popover and not-secure logic. Lowest risk to the sidebar, but it creates a second copy of the popover's hand-over rules, which is the part most likely to drift.

---

## 6. Proposed AppKit structure

### 6.1 Judgement on the sidebar's patterns

| Pattern | Use it for the toolbar? | Why |
|---|---|---|
| Hand-set frames in `layout()` | **Yes** | The arrangement is already a pure function from width to centres, and "leave this out when it comes within 8 pt" isn't expressible as constraints. Pixel snapping needs explicit control. The design uses **no Auto Layout constraints**. |
| `ViewObservation` | **Yes**, one per toolbar view, feeding a diffed value | It is the right tool for an `@Observable` model. The toolbar reads `allTabs`, so it is invalidated by every tab's every change; without a diff it would restyle on every title change. |
| `SpringProgress` / `EasedProgress` (a display link driving layout each frame) | **No** | Nothing in the toolbar needs layout per frame. Every animation is an opacity fade or a short frame slide, which Core Animation does off the main thread. The sidebar itself fades this way (`URLFieldView.fade`, `FadingFillView`, `IconButtonView.updateChrome`). |
| `mouseDown` overrides | **Yes** for the blank area and the host | `window.performDrag(with:)` needs the mouse-down event itself, and a click recognizer would delay or swallow it. For the host, press-then-release tracking is a few lines, matches `IconButtonView`, and avoids a recognizer competing with the title bar region. Gesture recognizers buy nothing here. |
| Pushing control frames through callbacks | **No**, pull them | See 6.5. |

### 6.2 Classes

Plain views, no view controller: the three instances are placed by `PageCardView` with frames and have no lifecycle a controller would help with.

```
PageHeaderView : TitleBarAreaView            (new; one class, three instances)
 ├─ sidebarToggle   IconButtonView
 ├─ back, forward   HistoryButtonView
 ├─ reload          ReloadButtonView
 ├─ notSecure       NotSecureMark             (shared, from URLFieldView)
 ├─ host            PageHeaderHostView        (new; an ElementView(.button))
 │    ├─ fill       FadingFillView(cornerRadius: 6)
 │    └─ label      TextLabel(13 pt medium)
 ├─ link            IconButtonView
 ├─ indicators      [IconButtonView]          (kept per indicator)
 ├─ extensions      [ExtensionButtonView(.toolbar)]  (kept per extension ID)
 ├─ siteControls    IconButtonView
 ├─ popoverAnchor   PopoverAnchor             (shared; laid over siteControls)
 ├─ split           SplitButtonView
 └─ close           IconButtonView
```

- **Ownership**: `BrowserWindowController` keeps three `PageHeaderView`s where it keeps the three hosting views, and assigns them to `card.toolbar`, `secondCard.toolbar` and `peekToolbar` exactly as now. Build them with `model` and `slot`; give them `actions` afterwards through a weak property (the controller can't be `actions` before `super.init()`, the same reason `SidebarViewController.start(actions:)` exists). Button closures read `self.actions` when they fire, so nothing needs rebuilding.
- **Being a `TitleBarAreaView`** gives the drag, the double-click and first-mouse for free, as `TopRowView` does. Set `onDoubleClick` to `actions.titleBarDoubleClicked()`.
- **Background**: the view's own layer color, `ToolbarFill.background`, re-resolved in `viewDidChangeEffectiveAppearance` (or a `DynamicFillView` underneath).
- **Subview order** is both z-order and VoiceOver's order. Match what `main` reports (see traps); my reading of the SwiftUI declaration order is the order drawn above. The link must stay above the host.
- Create every fixed control once and show or hide it; only indicators and extensions come and go with the model.

### 6.3 State: one diffed value

Add a pure, `Equatable` `PageHeaderState` built from `(model, slot)`, holding what `PageToolbar.body` computes now: `content`, the split's pane IDs, `paneTabID`, `isOtherPane`, host text and whether it's the placeholder, the host's ideal width (measure once per text, not per layout), not-secure, the drawn indicators, back/forward/reload enabled, `isLoading`, whether there's a tab, `sidebar.isHidden`, `isWindowKey`, `showsToolbar`, and whether this header presents the Site Control Center. Extension actions aren't `Equatable`; compare them by identity or keep them beside the struct.

`update()` (run by `ViewObservation`):

1. Build the new state. If it and the extensions equal the last, return.
2. Decide `animates` = already shown once, window visible, Reduce Motion off, `content` changed, **and the split's pane IDs didn't**.
3. Write the controls: enabled, tooltip, shortcut, `isLoading`, `isWindowKey`, the host's text and color, accessibility identifier and label of the header, `siteControls.ignoresClicks = model.isSiteControlCenterOpen`.
4. Sync the popover presenter.
5. `needsLayout = true`; if `animates`, lay out inside the animation (6.4).

This also replaces the body's logic with something unit tests can read without a view.

### 6.4 Layout and fades

- `layout()` builds `ToolbarArrangement(width: bounds.width, content:)` and sets frames. **Keep `ToolbarArrangement` exactly as it is**: it is pure, has 12 unit tests, and `LocationBarPicker` (Settings, staying SwiftUI) reads its constants. Keep `ToolbarRole` and move `ToolbarLayout.placeSubviews`' switch into a method such as `ToolbarArrangement.centre(of: ToolbarRole) -> CGFloat?`, so it stays tested. Delete the SwiftUI `Layout`.
- Give the link's 22 pt a named constant next to `linkWidth`.
- **Which controls show depends on the width as well as the state** (reload, link, each extension), so decide visibility in `layout()`, not only in `update()`. A resize changes visibility with no animation.
- Snap every control's frame with `onPixels(_:)` (`TabListCell.swift:374`), which rounds to the window's pixels as SwiftUI does. The 57.75 and 94.75 slots put a 32 pt button's edge on x.75, which is half a pixel at 2×.
- Re-run layout from `setFrameSize`, `viewDidMoveToWindow` and `viewDidChangeBackingProperties`, as the sidebar's views do.
- **Shown versus hidden**: a control that isn't shown must end up `isHidden = true`, never alpha 0 and never parked off-screen. The runtime suite and VoiceOver see alpha-0 views.
- **The animated pass** (ease-in-ease-out, 0.15 s), one `NSAnimationContext.runAnimationGroup`:
  - controls that stay: `animator().frame = target`;
  - controls coming in: set their frame directly first, un-hide at alpha 0, then `animator().alphaValue = 1`;
  - controls going out: `animator().alphaValue = 0`, keep their frame, and in the completion handler hide them **only if they are still meant to be hidden** (the pointer can come back within 150 ms; `URLFieldView.fade` shows the check).
  - Use explicit `animator()` calls rather than `allowsImplicitAnimation`, so the buttons' own inner layout isn't animated by accident. `BrowserRootView.swift:521-526` already animates a frame this way in this window.
- To avoid removing a view mid-fade, keep an extension's or indicator's button for as long as the model lists it, and let `content.showsExtensions` / `showsIndicators` and the arrangement decide only its visibility. Buttons are created or removed only when the model's list changes, which is instant today too.
- **Option considered: fade only, snap the frames.** Simpler, and identical in panes of ordinary width. Rejected as the default because split view's D9 names the host's slide as intended; fall back to it only if the frame animation misbehaves, and tell the owner.

### 6.5 Control frames: pull

Give `PageHeaderView` a method that returns `[AnchorControl: CGRect]` in window coordinates for the controls it shows now: site controls, indicators, kept extensions. Have it bring itself up to date first (run `update()` and `layoutSubtreeIfNeeded()`), because `ViewObservation` applies model changes a run-loop turn late. `BrowserWindowController.anchorResolver` asks the focused pane's header (`model.shownSplit?.focusedIndex == 1` → the second) at the moment it is asked.

This deletes `toolbarControlFramesChanged` from `SidebarActions`, and `toolbarFrames` and `toolbarFramesPane` from the controller, and fixes the stale-pane bug in 4.1.

The sidebar could move to the same pull later. It isn't needed for this work and `SidebarRootTests` pins the push, so leave it.

### 6.6 What replaces each bridge and workaround

| Today | AppKit |
|---|---|
| `NSHostingView<PageToolbar>`, `.edgeToEdge`, `sizingOptions = []` | `PageHeaderView`, framed by `PageCardView` |
| `IconButton` + `IconButtonWrapper` | `IconButtonView` / `HistoryButtonView` directly |
| `ReloadButton`, `SplitButton`, `ToolbarExtensionButton` | `ReloadButtonView`, `SplitButtonView`, `ExtensionButtonView(style: .toolbar)` directly |
| `.disabled(...)` and reading `context.environment.isEnabled` | set `isEnabled` |
| `\.isWindowKey` environment | set `isWindowKey` from the state |
| `.gesture(TapGesture())` on each button | nothing |
| `TitleBarArea` in the background | the header is a `TitleBarAreaView` |
| `RowClickCatcher` on the background and on the host | `menu(for:)` on the header and the host for right clicks; a Control-click check at the top of their `mouseDown` (`URLFieldView.swift:351-355` is the pattern); no-op `otherMouseDown` / `otherMouseUp` so a middle click still does nothing |
| SwiftUI `Text` + `onTapGesture` + `onHover` + `withAnimation` | `PageHeaderHostView`: `HoverTracker(staysWithoutKey: true)` (D22 found SwiftUI's hover lasts in a window that isn't key; for the host itself that is **unverified**) driving `FadingFillView.show(_:animated:)` between clear and the hover color; press inside then release inside calls `editURL`; `mouseDownCanMoveWindow` false; `onAccessibilityPress` |
| `ToolbarFill.hostHover(ColorScheme) -> Color` | a dynamic `NSColor` with the same two values. `FadingFillView` fades between colors, not opacity, so make the "off" color the same white or black at alpha 0, not `.clear`, or Dark Mode's fade passes through grey |
| `foreground: .red` (`Color.red` turned into an `NSColor`) on indicators | `.systemRed`, as the sidebar's indicators use; `compare.sh` will confirm they match |
| SwiftUI `Image` + `.tooltip` for not-secure | `NotSecureMark` |
| `.allowsHitTesting(!isOpen)` | `ignoresClicks` |
| `.popover(isPresented:)` with its binding trick | the shared popover presenter, owned by the header when it is the focused pane's (or the tab's), isn't hidden, and `!model.bubblesInSidebar` |
| `AnchorFramesKey`, `anchorFrame`, `GeometryReader`, the named coordinate space, `onPreferenceChange` | the pull in 6.5 |
| `@State width` + `onGeometryChange` | `bounds.width` in `layout()` |
| `.transaction(value:)` + `.animation(value:)` | the `animates` decision in `update()` |
| `ToolbarLayout` placing unbuilt roles at x = −10 000 | `isHidden` |

### 6.7 What gets deleted

- `PageToolbar.swift`: `PageToolbar`, `AnchorFramesKey`, `AnchorFrameReporter`, `View.anchorFrame`, `toolbarCoordinateSpace`, `ToolbarFill.hostHover`. **Keep and move** `PageHeaderContent`, `PageHeaderSlot`, `ToolbarFill.background` and `.line` (used by `PageCardView` and `LocationBarPicker`), and the static `menuItems`. `sidebarHoverFade` is still used three times by `SiteControlCenter.swift`; move it there.
- `ToolbarLayout.swift`: `ToolbarLayout`, `ToolbarRoleKey`, `View.toolbarRole`, `import SwiftUI`.
- `IconButton.swift`: `IconButton`, `IconButtonWrapper`, and the `IconButton where Label == SymbolGlyph` initializer. **Keep** `IconMenu`, `IconMenuWrapper`, `IconButtonLabel`, `IconButtonStyle`, `SymbolGlyph` and the `isWindowKey` environment entry: `SiteControlCenter.swift:129, 154` still uses them.
- `NavigationButtons.swift`: `ReloadButton`, `SplitButton`, `import SwiftUI`.
- `PinnedExtensions.swift`: `ToolbarExtensionButton`, `import SwiftUI`.
- `TitleBarArea.swift`: `TitleBarArea`, `import SwiftUI`.
- `RowClickCatcher.swift` **stays**: `SiteControlCenter.swift:199` uses it.
- `SidebarActions.toolbarControlFramesChanged`; `BrowserWindowController.toolbarFrames`, `toolbarFramesPane`, the three hosting-view properties.
- Docs to update in the same change: `CLAUDE.md`'s opening paragraph and "AppKit and SwiftUI" in `docs/native-window.md` both list the toolbar and its wrappers as SwiftUI.

The Xcode project lists no source file by name, so new files need no project edit.

---

## 7. Tests

### 7.1 Unit tests that break

| Test | Why | What to do |
|---|---|---|
| `ToolbarButtonSizeTests` (`native/ClairUITests/ToolbarTests.swift:614-633`): `toolbarButtonsAreArcsSize`, `theLinkIsAsTallAsTheOthers`, `sidebarButtonsStaySquare` | They measure the SwiftUI `IconButton` through `NSHostingView.fittingSize` | Rewrite against the header's real buttons in a window (32 × 24; link 22 × 24) and the sidebar's (32 × 32; 28 × 28) |
| `SplitTests.theHeadersMenuOffersHideToolbarOnlyWhileItsOn` (`SplitTests.swift:122-128`) | Calls `PageToolbar.menuItems` | Point it at wherever the static function moves |

These keep compiling and should keep passing if the named types stay: `ToolbarArrangementTests` (all 12), `PageHeaderContentTests`, `SplitTests.paneHeadersExpandWhileFocusedOrHovered`, `ToolbarPreferenceTests`, `ToolbarAnchorTests` (including `theWindowResolvesWithItsToolbar`, which reads `controller.anchorResolver.toolbarShown`), `ToolbarPopupPlacementTests`, `ToolbarMenuTests`, `LocationBarPickerTests`, `SplitTests`' `SplitButtonView.menu` tests (505, 516), `IconButtonViewTests`, `TitleBarAreaTests`. `ToolbarTests.swift` still needs `import SwiftUI` for the picker's `Binding`. `SidebarRootTests.swift:65` mentions `AnchorFramesKey` in a comment only.

### 7.2 Runtime assertions that pin geometry, labels or tree shape

The suite finds elements with `(root ?? nativeWindow).descendants(matching: .any).matching(identifier:).firstMatch` (`NativeWindowTests.swift:71-73`).

`checkToolbar` (`NativeWindowTests.swift:363-405`), all relative to `clair.card`'s frame:

- `clair.toolbar`: `minX`, `minY`, `width` equal the card's, each ± 1; `height` 32 ± 1.
- `midX − card.minX`: `clair.hideSidebar` 21, `clair.back` 57.75, `clair.forward` 94.75, `clair.reload` 132, each ± 1; `midY − card.minY` = 16 ± 1 for each.
- `card.maxX − midX`: `clair.splitButton` 21 ± 1, `clair.siteControls` 57 ± 1.
- `clair.urlField` in the toolbar: `midX` = `card.midX` ± 1.
- **All of these are looked up inside `clair.toolbar`**, so the header must be an accessibility element whose descendants they are.
- The sidebar must have **no** `clair.urlField` and no `clair.hideSidebar`.
- `testBrowserWindowLayout` (304-305): the page's `innerHeight` = card height − 32, ± 2.

Others:

- `PeekTests.swift:129-130`: `clair.urlField` inside `clair.peekToolbar` has `label == "127.0.0.1"`.
- `SharedTabsTests.swift:165-170`: `clair.urlField`'s `label == "Search or Enter URL…"`; `clair.back` and `clair.forward` not enabled; `clair.reload` not (`exists && isEnabled`).
- `SplitViewTests.swift:144-150`: `clair.splitButton` exists inside `clair.paneToolbar.1` (focused) and **doesn't exist** inside `clair.paneToolbar.0`. Lines 186-197: it is clicked, and "Move Left" (disabled) and "Move Right" are found as visible menu items. Line 458: both `clair.paneToolbar.N` exist.
- `NavigationTests` (`NativeWindowTests.swift:615-640`): `clair.back.isEnabled`, click, `rightClick()`, then the menu is found as `nativeWindow.descendants(matching: .menu).firstMatch`, so the open history menu must be inside the window's tree.
- `pinExtensionFromSiteControls` (79-105): with the toolbar on by default, this hovers the **toolbar's** `clair.urlField`, clicks the toolbar's `clair.siteControls`, and needs `clair.siteControlsExtension` to be findable from the app. Then `clair.extensionAction` must exist.
- `ProfilesTests.swift:515-516`: `clair.extensionAction`'s `value == "7"` (the badge text).
- Runtime `ToolbarTests` (`NativeWindowTests.swift:1060-1150`): `clair.toolbar` exists in every window, or in none with `clair.urlField` back in each sidebar.
- `LinkRulesTests`, `ProfilesTests`, `PeekTests`, `PinsTests` use `ui.toolbars.buttons[…]` for the **Settings** window. Keep the header's role a group, not a toolbar.

### 7.3 New unit tests

Model them on `SidebarRootTests` (a `BrowserWindowController` on a `FakeBrowser`, find views by identifier, `settle()`), and `IconButtonViewTests` for synthetic events. `FakeBrowser` records `"back"`, `"reload"`, `"stop"`.

- **`PageHeaderState`**, with no view: each slot's tab; the placeholder on a new tab page; nothing enabled while a still shows; the other pane's `isLoading` and enabled rules; the header's identifier and label per content.
- **Frames**: at 962 pt, centres at 21, 57.75, 94.75, 132 and `width − 21`, `− 57`, each within half a pixel; every button 24 tall and centred on y = 16; the host centred; the link 22 wide ending 1.5 pt inside the host.
- **Narrow widths**: at 382 pt with two extensions, reload and the link are `isHidden`; at 322 pt the first extension is hidden.
- **Pane states**: a collapsed pane's reload, split, site controls, extensions and indicators are `isHidden` once settled; × and the link are not; focus or hover shows them.
- **Accessibility**: the header is a group with the right identifier and label; its children in the expected order; the host's role, label and press; the extension's value.
- **Clicks**: back on the other pane focuses it first; reload on the other pane calls `reloadOrStop(pane:)`; `reloadButtonHovered(true)` is not sent from the other pane; a disabled back button's point hit-tests to the header; a double-click on the blank area calls the handler.
- **Menus**: the header's `menu(for:)` gives Copy URL and Hide Toolbar on the blank area and the host, and nil over an enabled button.
- **Site Control Center**: only the focused pane's header presents; `ignoresClicks` follows the flag; hiding the header closes the popover and clears the flag, unless the sidebar takes it over.
- **Control frames**: pulled frames equal the views' frames; after hovering pane 1 and then focusing it, the anchor is pane 1's (the regression for 4.1).
- **`NotSecureMark`** in both placements.

### 7.4 Proving nothing moved

`tests/probe/compare.sh` already compares `main` with the checkout for the toolbar, pixels and accessibility tree (identifiers, labels, frames, types, values, **in tree order**): states `toolbar`, `toolbar-sidebar`, `toolbar-hide`, `toolbar-back`, `toolbar-reload`, `toolbar-copyURL`, `toolbar-controls`, `toolbar-split`, `toolbar-press`, `toolbar-inactive`, `toolbar-history`, `toolbar-loading`, `toolbar-insecure`, `toolbar-split-shown`, `toolbar-split-reload`, `toolbar-split-menu`, `toolbar-extensions`, `toolbar-extensions-hover`, `top-split-pane` (`compare.sh:158, 205-222`).

Missing, and worth adding there: the host under the pointer; the toolbar's context menu; the Peek's toolbar; an indicator; the Site Control Center open from the toolbar; a window narrow enough to leave controls out; a narrow split pane. Record the pane fade with `record.sh`.

---

## 8. Traps and open questions

### Traps

1. **The reload glyph half a point off in pane headers: cause found.** Migration design D16 records it: while wrapped buttons hosted a SwiftUI label, that label "rounds to whole pixels for itself, so it can sit half a point off where its button starts on a half point". Reload sits on a half point only in the 94.75 slot (edge 78.75), which it takes in a pane without the toggle and in the Peek's toolbar; in the tab's toolbar it is at 132. D20 says it was fixed when `ReloadGlyphs` became `SymbolView`s inside the button. The lesson for AppKit: **snap at one level**. `SymbolView.place` rounds in the button's own coordinates, so if the button's frame is left at 78.75 the glyph lands off the pixel grid. Snap each button's frame with `onPixels`, then the glyph's own rounding agrees with it. Whether `main` puts these buttons at 78.5 or 79 I couldn't check; `compare.sh`'s `toolbar-back` and `toolbar-split-reload` states will show it, since the hover fill reveals the frame.
2. **Hidden means `isHidden`.** `SplitViewTests.swift:148` asserts a control doesn't exist; identifiers are shared with the sidebar and `firstMatch` picks whichever comes first. The card's views precede the sidebar's in the tree, so the toolbar's win when both exist (a split with the toolbar off). Behind a Peek, the washed toolbar's controls precede the Peek toolbar's.
3. **Accessibility order is compared.** `compare.sh` diffs the tree in order. Dump `main`'s tree first (`tests/probe/probe.sh send tree`) for a tab, a split and a Peek, and add subviews in that order. The order I give in 6.2 is the SwiftUI declaration order (host before link), which I believe is what SwiftUI reports but did not confirm.
4. **Where the popover appears in the tree.** AppKit lists a popover under the view it hangs from if that view is an element (D20). `IconButtonView.accessibilityChildren()` returns `[]`, so hanging the popover from the site-controls button may hide the Site Control Center from XCUITest (**unverified**), and `pinExtensionFromSiteControls` would then fail. Hang it from a `PopoverAnchor` laid over the button, as `URLFieldView` does.
5. **The popover's hand-over rules.** SwiftUI closed its popover and cleared the flag when its view went away. In AppKit nothing does. A flag left true makes every site-controls button ignore clicks and keeps a revealed sidebar from hiding. Copy `URLFieldView`'s rules exactly: close on `viewDidHide` and on leaving the window; clear the flag on the next run-loop turn unless another presenter owns it by then; `popoverDidClose` clears it at once. Cases to walk through: page full screen with it open; the toolbar preference turned off with it open (the sidebar should take it over); the pane's focus changing with it open.
6. **A one-turn race when the other pane's site controls are clicked.** The click focuses the pane and sets the flag in the same turn, but the window learns of the new focus a turn later. For that turn the *old* focused header is the owner. SwiftUI today probably flashes the popover on the wrong pane or relies on timing (**unverified**). Don't let the old header present: for example, have the clicked header present at once and count as owner until the focus lands.
7. **The second header thinks it is a tab toolbar outside a split.** Slot `.pane(1)` with no split yields `.tab` content while its card is hidden. Ownership checks (popover, control frames) must use "is the focused pane's header and not hidden", never content alone.
8. **The title bar's drag region.** Anything over the toolbar's top 18 pt that should take a press must return `mouseDownCanMoveWindow = false` (the host especially). AppKit recomputes the region only when a view is hidden or shown, so a button enabled later relies on `IconButtonView.refreshWindowDragArea`; that already exists. Check by hand that pressing back right after a page loads, and pressing the host, never moves the window.
9. **A view taken out of its window loses the press it tracks** and its hover (D20). `PageCardView.peekToolbar`'s `didSet` removes and re-adds even the same view. Re-order or re-add subviews only when the set changes, as `PinnedExtensionsView.show` does (`PinnedExtensions.swift:433-439`).
10. **The stale `peekToolbar` reference.** When the Peek's toolbar moves to the other card, the old card's `peekToolbar` still points at it (`BrowserWindowController.swift:776-780` clears `peekControls` only). It works today because assigning re-adds the view. Either clear it when moving, or give each card its own Peek header.
11. **Right clicks bubble in AppKit.** `NSView.rightMouseDown` passes to the next responder when `menu(for:)` is nil, so a right click on reload would reach the header and open the toolbar's menu. To keep today's behavior, have the header's `menu(for:)` return nil when the press is on an `NSControl`. It should still return the menu over the not-secure lock and over disabled buttons.
12. **The not-secure lock's alignment rect starts half a point in** (D20). `SymbolView.place` would draw it half a point off from SwiftUI. `NotSecureMark.drawnFrame` already corrects it. Its reported accessibility frame in the toolbar (the 16 × 24 box or the image) is **unverified**; read it from `main`'s `toolbar-insecure` capture.
13. **Strings.** Every lookup needs `bundle: #bundle` and a comment, and the catalog must list exactly what the build extracts. Moving a lookup with its comment unchanged is free; changing or merging comments means syncing the catalog (`scripts/check-localization.sh --derived-data <dir> --write`). AppKit `toolTip`, `title` and `stringValue` assignments with a literal fail the merge gate.
14. **`ViewObservation` updates a turn late and only in a window.** Call `observation.viewDidMoveToWindow()` from the header's own. Anything asked synchronously (control frames) must refresh first.
15. **Don't keep a weak reference to the window** in a helper, and add no constraints (both from `docs/native-window.md`).
16. **Tracking areas ignore views above them.** The washed toolbar behind a Peek still shows hover and tooltips, and its reload's hover reaches `reloadButtonHovered`. That is today's behavior too (the buttons are already AppKit); don't "fix" it by accident.
17. **`ImportTests.swift:454` looks for `clair.extensionAction.<extension id>`**, which nothing sets (the identifier is `clair.extensionAction`). The test passes through its fallback to the profile's preferences. Not caused by this work, but don't be misled by it.

### Open questions for the owner

1. **A click on an unfocused pane header's blank area.** The split-view spec says clicking anywhere in the other pane, "its header included", focuses it. In the code only the header's controls and host do; the blank area just drags the window. Should the AppKit header focus the pane on that press? (A fix of specified behavior, but a behavior change from today.)
2. **Right click on plain buttons** (reload, toggle, link, site controls, split, ×, indicators): keep nothing, or let it open the toolbar's menu? I assumed nothing.
3. **The host in a window that isn't key**: should the first click open the command bar, or only bring the window forward? SwiftUI's behavior today is unverified; the sidebar's `URLFieldView` only brings the window forward.
4. **Sliding versus fading only** when a pane header expands: I recommend keeping the slide (D9 names it). Is fade-only acceptable if the slide proves troublesome?
5. **Shared control factories** (5, item 4) merge the toolbar's and sidebar's tooltip lookups, which changes translator comments in Crowdin. Wanted, or keep the lookups separate?
6. **Fixing the stale-pane anchor** (4.1) changes where a permission prompt appears after hovering then focusing the other pane. I assume that's wanted.
7. **One Peek header moved between cards, or one per card?** I'd keep one and clear the stale reference, unless the Peek's controls are being restructured in the same change.
