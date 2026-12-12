# Design

## Context

See `proposal.md` for why. The state at the start, from `main` at `aa6330b6`:

- **`BrowserRootView` is an `NSView`** that sets its subviews' frames in `layout()`. `SidebarViewController`'s view is AppKit throughout. The page is in `PageCardView`, also AppKit.
- **Nine SwiftUI views sit in the window through twelve hosting views:** `PageToolbar` (three), `CommandBarView`, `FindFieldView`, `CapsuleText` (the toast and the link status), `NoticePopupView`, `PeekControlsView`, `InfobarsView` and `CrashedPageView`.
- **Four more sit in child panels and popovers:** the tab switcher's cards, the tooltip, the Site Control Center and the downloads list. `DraggedPageCard` is rendered to an image.
- **`ClairUI` has no SwiftUI lifecycle.** Chromium owns `NSApplication` and builds the menu bar. There is no `App`, scene or `.commands`, so nothing changes in the Xcode project or the menu bar.
- **Shared AppKit pieces exist** from the sidebar's migration: `ViewObservation`, `HoverTracker`, `TextLabel`, `SymbolView`, `ElementView`, `MenuBuilder`, `IconButtonView` and its subclasses, `TooltipCenter`, `FadingFillView`, `DynamicFillView`, `SpringProgress` and `EasedProgress`.

`research/` holds four briefs, about 1,900 lines, with each surface's exact metrics, colors, animations, accessibility, the tests that pin it, a proposed structure and its traps. This design holds the decisions. Where a brief and this file differ, this file wins.

The sidebar's own design is in git history: `git show 43e7a705:openspec/changes/migrate-sidebar-to-appkit/design.md`. Its D16 to D23 list what AppKit and SwiftUI were found to do differently, and are worth reading before any phase.

## Goals / Non-Goals

**Goals:**

- No SwiftUI in the browser window, its child panels or its popovers.
- The same look, behavior and accessibility tree as `main`, shown by machine for each phase, but for D3's list.
- Each phase is one pull request that one sub-agent can do alone, and that leaves `main` shippable.
- Less code between the model and the screen: no wrappers, no workarounds for SwiftUI inside AppKit.

**Non-Goals:**

- Dialogs, the import flow, Settings and About. They stay SwiftUI.
- A redesign of the sidebar's AppKit code. It changes only where D11 and D12 share a piece with it, and for D19's fix.
- New features, or matching Arc more closely than `main` does.
- macOS 27-only APIs in the migrated code (D7).

## Decisions

### D1. What moves, and what stays

| Moves to AppKit | Phase |
|---|---|
| SwiftUI's `Spring` arithmetic in `SpringValue` and `SplitRatioAnimator` | 1 |
| The popover's lifecycle code, shared by the sidebar's two popovers | 1 |
| The toast, the link status, the dragged page card, the crashed page, infobars, the tooltip's content, the notice popup | 2 |
| The tab switcher's cards and Peek's round buttons | 3 |
| The page toolbar, a split's pane headers and Peek's toolbar | 4 |
| The downloads list and the Site Control Center | 5 |
| The command bar and find | 6 |
| Find's text and keyboard as the engine gives them (engine), and the keyboard after a rename in the sidebar | 7 |
| What's left: stale comments and names, the docs | 8 |

Stays SwiftUI: `ClairDialog` and every dialog built on it, the import flow, Settings and its pages, About, and the two wrappers Manage Spaces needs (`SpaceIconField`, `ProfilePopup`).

- **Alternative: also move dialogs and Settings.** The owner chose to leave them. Settings' grouped form would have to be drawn by hand and would drift from the system's look.

### D2. One phase, one sub-agent, one pull request

One lead agent runs the change. It does none of the implementation. For each phase, in order, it starts one sub-agent, hands it that phase only, waits for its pull request to merge, and only then starts the next.

What the lead gives a sub-agent:

- the phase's number and its task group in `tasks.md`;
- this file, with the decisions the group names;
- the brief or briefs the group names, in `research/`;
- the rule below.

**The rule for a sub-agent:** do the tasks of your own group and nothing else. Don't start another group's task, even a small one that's in the way. Don't rewrite or delete a source file your group doesn't name. Tests are the exception: add and update the unit and runtime tests for the views you rewrite, and repair a test your change breaks, in whichever test file it is. When something belongs to another phase or to no phase, write it in your pull request's description under "For later" and tell the lead. When what you find contradicts this design or a brief, correct this file in your own pull request with an "As built" note under the decision, and carry on.

Each phase:

- starts from `main` after the phase before it has merged, on a branch `refactor/window-appkit-<n>-<name>`;
- deletes the SwiftUI it replaces in the same pull request, so nothing is kept twice;
- lands its own unit tests and its own part of `docs/native-window.md`;
- ticks its tasks in `tasks.md` but its closing one, which the next phase's pull request ticks once the checks have passed;
- follows `CLAUDE.md`, "Git and PRs", for its checks, CodeRabbit and the merge queue.

| Phase | Needs | Brief |
|---|---|---|
| 1 Foundations | nothing | `brief-overlays-animation.md` (h), `brief-popovers.md` (0) |
| 2 Small overlays | 1 | `brief-overlays-animation.md` (a, b, d, f, g, i) |
| 3 Tab switcher and Peek controls | 2 | `brief-overlays-animation.md` (c, e) |
| 4 Page toolbar | 1 | `brief-toolbar.md` |
| 5 Popovers | 4 | `brief-popovers.md` |
| 6 Command bar and find | 2 | `brief-command-bar-find.md` |
| 7 Find and the engine, and the keyboard after a rename | 6 | `brief-command-bar-find.md` (1.8, 7.2) |
| 8 Cleanup | all | all |

The phases run one at a time although some don't need each other: nearly all of them edit `BrowserWindowController.swift` and `BrowserRootView.swift`, and two at once would conflict there.

- **Alternative: one pull request.** About 2,250 lines of tuned views with no point at which it could be compared or reverted in part.
- **Alternative: phases in parallel, each in a worktree.** Faster, but the shared files conflict, and a comparison against `main` means less while `main` moves under it.

### D3. The same as `main`, with a short list of exceptions

A phase changes nothing a person can see or a test can read, except:

1. **The Site Control Center closes when its button goes away** (phase 4; `site-control-center`). Owner's decision. It removes the hand-over between presenters and the race the briefs found.
2. **A press on a blank part of the other pane's header focuses that pane,** then drags the window as now (phase 4; `split-view`). The spec already said so.
3. **Cmd+F puts the page's selection in the find field, and a switch to a tab whose find is open leaves the keyboard where that tab had it** (phase 7; `browser-window`). Both are defects of `main` found while checking this design against Chromium's source (D14).
4. **Defects that the rewrite removes by its construction** stay removed, and the pull request lists each: a bubble anchored to the pane focused before (toolbar brief 4.1), Return or Esc acting while an input method is composing, Shift+Tab leaving the command bar without the keyboard, a toast or infobar rebuilt on every update losing a press, a click on a Peek's page beside its buttons lost where Confirm grows over it, and the tooltip of a pane header's button showing over Peek's Close in a split (phase 3, D15).
5. **The 30 ms before the notice springs in** goes with the SwiftUI workaround it served.
6. **Hover fades in the popovers stop under Reduce Motion,** as the sidebar's AppKit fades do, since they use the same view.
7. **The keyboard returns to the page when a rename in the sidebar ends** (phase 7; `sidebar`). A defect of `main`, older than the sidebar's migration, found while checking that migration against Chromium's source (D19).

  **As built (phase 5): which fades stop.** The sidebar's AppKit fades that stop under Reduce Motion are the URL field's buttons' (`URLFieldView.fade`); its hover fills (`FadingFillView`) and the icon buttons' hover background still fade, so "the same view" doesn't carry it. The popovers' fades that were SwiftUI's stop: a tile's fill and its badge, the + tile's and the Site Info pill's fills, each passing `animated: false` under Reduce Motion. The "…" button's hover background was `IconButtonView`'s on `main` already, and keeps fading as the sidebar's buttons do.

Where a brief marks today's behavior **unverified**, the sub-agent measures it on `main` with the probe before rewriting it, and matches what it finds. It doesn't guess and doesn't pick the behavior it prefers.

A phase adds a Changie fragment for each change in this list that it ships, a removed defect included: phase 4 and phase 7 always, and phases 2, 5 and 6 when what they measured on `main` shows that a person could meet the defect or the difference. A phase whose measurements show no such change adds none and says so in its pull request.

### D4. Observation: keep `ViewObservation`, and set the plist key

A view that shows an observable object keeps using `ViewObservation`: it reads the model in one `update()`, which runs again once per run loop turn after anything it read changes. A view the controller already feeds (the toast, the link status, infobars, the crashed page) takes plain values and observes nothing.

AppKit has its own tracking: it follows the `@Observable` properties a view reads in `layout()`, `updateConstraints()`, `updateLayer()` and `draw(_:)`. Measured for this design with a throwaway program on macOS 27.2:

- it is on by default, with no `Info.plist` key;
- a view's `layout()` and `updateLayer()` ran again after a property they read changed, and didn't after one they hadn't read;
- `NSObservationTrackingEnabled` set to false in the bundle's `Info.plist` did not turn it off.

So on macOS 27, where Clair is developed and tested, a view that reads the model in `layout()` updates whether or not it observes. On macOS 15 it doesn't unless the key is set, and nothing tests macOS 15. Two consequences:

- **`package.sh` sets `NSObservationTrackingEnabled`** to true and `verify-app.sh` checks it, so macOS 15 behaves as the tested system does (phase 1). The symbol is in macOS 27's AppKit; its effect on macOS 15 comes from Apple's WWDC26 session 272 and is untested here.
- **A view never relies on that tracking.** It reads the model in its `ViewObservation` update and keeps what `layout()` needs in its own properties. A unit test that passes only because `layout()` read the model proves nothing about macOS 15.

- **Alternative: AppKit's tracking in place of `ViewObservation`.** Less code, but its correctness on macOS 15 would rest on an opt-in nobody can test, and it can't be switched off on macOS 27 to prove a view doesn't lean on it.

### D5. Layout: frames in the window, constraints only in popovers

- **In the browser window and the child panels,** a view sets its subviews' frames in `layout()`. One Auto Layout constraint anywhere in a window turns Auto Layout on for all of it, and a view whose frame is then set twice in a pass loops until AppKit throws. So no constraints, `NSStackView`, `NSGridView` or anchors there.
- **A view states its own size** with a pure function of its content, such as `size(maxWidth:)` or `preferredHeight`, kept in an `enum` of metrics so a unit test can call it without a window. Its content's setter marks the superview for layout. That replaces `SelfSizingHostingView` and every `fittingSize` read: `fittingSize` on a view without constraints answers nonsense.
- **A view never marks its superview for layout from `layout()` or `setFrameSize`,** only from a content setter.
- **A frame is snapped to the window's pixels** with `onPixels(_:)` at one level, the control's. A half-point slot (57.75, 94.75) otherwise puts a glyph off the pixel grid, which is what the reload icon's half point in pane headers was.
- **Inside a popover,** constraints are safe: its content is in its own window. The downloads list uses an `NSStackView` of real controls, because their sizes differ between macOS 15 and 27 and hard-coded frames would be wrong on one. The Site Control Center's sizes are all constants, so it sets frames. Never constrain the anchor view, which is in the browser window.
- **`preferredContentSize` is set in `loadView`,** before the first observation update, and afterwards only when it changes.

  **As built (phase 5): what `main`'s popovers did that the brief didn't say.** Measured on `main` at `69f6e011` on 2026-12-07 in the test copy, with `compare.sh`'s `popovers` states and the probe's tree, on a Mac with keyboard navigation on (`AppleKeyboardUIMode` 2) and scroll bars that always show:

  | What | On `main` | In AppKit |
  |---|---|---|
  | A download's row for VoiceOver | One element: a progress indicator whose value is the fraction while it shows a bar, a button while it has a control, else a static text whose value is the name and the status. The label joins the name, the status and the controls' names: Keep and Delete, or the symbol's own name with its first letter capitalized ("Close", "Refresh", "Search"). | `DownloadRowView` answers the same role, label and value. VoiceOver's press opens a download that's done, as the row's click does; what SwiftUI's combined element did on a press wasn't measured. |
  | The keyboard as a popover opens | With keyboard navigation on, the first control has it and shows its focus ring: a row's button, else "Show All Downloads"; the first tile in the Site Control Center. The tree reads that element as focused. | Each content view makes that control first responder as it appears, while Full Keyboard Access is on, and the row or tile says it's focused. A ring asked for before the popover's window is key may not show, so it's drawn again once the window is. A row's button's ring goes round the symbol's ink, as SwiftUI's did, not round the image's box: a magnifying glass's is 2 pt narrower. |
  | The Site Control Center past eight rows, with scroll bars that always show | The 17 pt scroller widened the column inside the padding, which SwiftUI centred in the 236 pt: everything starts 1.5 pt from the edge, and the line and the footer keep the grid's 216 pt, so "…" sits 8.5 pt left of where it does without. | `SiteControlCenterLayout` takes the scroller's width and does the same. |
  | Greys in the popovers | `.secondary` symbols (the + tile, "…", a download's icon, an unpinned badge) are drawn with the popover's vibrancy; the label colour isn't (a row's button). | `VibrantSymbolView` for the first, the plain symbol for the second. |
  | The "…" menu's items | XCUITest names them by their action, `menuAction:` for `NSHostingMenu`'s. | `MenuBuilder`'s are `run:`, as every other AppKit menu's. Kept: an identifier no test reads. |
  | The SwiftUI hosting view | A `Group` element around the content, with no label. | None: `compare.sh` doesn't list unlabelled groups, and nothing reads it. |

  So `compare.sh` finds the same tree in every state but the "…" menu's item identifiers. The pixels left are text's antialiased edges, up to 31 of 255, which AppKit's text draws a level or two darker than SwiftUI's in a popover at the same places, and the pin badge's turned pin, which no placement of the AppKit symbol draws as SwiftUI did to within less than 82 of 255 on its edges (the nearest, a quarter point right of and below centre, is what the badge draws).

### D6. Animation: Core Animation, but for what resizes the page

| The animated value | Use |
|---|---|
| a transform, opacity, color or bounds of one layer, with nothing laid out from it | `CABasicAnimation` or `CASpringAnimation`; `NSAnimationContext` with explicit `animator()` calls for a view's frame or alpha |
| a window's alpha | `NSAnimationContext` and `animator()` |
| something that moves or resizes other views every frame (the page with the sidebar, the split's ratio) | a display link stepping a value, then `layout()`, as `SpringValue` does |

Everything this change rewrites is of the first two kinds. None of it uses `SpringProgress`, `EasedProgress` or a display link.

SwiftUI's curves in Core Animation, measured:

| SwiftUI | Core Animation |
|---|---|
| `.easeIn`, `.easeOut`, `.easeInOut` | `CAMediaTimingFunction` `.easeIn` (0.42, 0, 1, 1), `.easeOut` (0, 0, 0.58, 1), `.easeInEaseOut` (0.42, 0, 0.58, 1) |
| `.spring(response: r, dampingFraction: z)` | mass 1, stiffness (2π/r)², damping 4πz/r; the same as `CASpringAnimation(perceptualDuration: r, bounce: 1 − z)` for z ≤ 1 |
| the notice's spring (0.28, 0.72) | `CASpringAnimation(perceptualDuration: 0.28, bounce: 0.28)`: mass 1, stiffness 503.55, damping 32.31 |

Rules the sidebar learned, which hold here:

- AppKit owns a view-backed layer's `anchorPoint`, `position` and `transform`. To scale about a point, add an explicit animation whose transforms carry the translation, as `PeekLayout.growTransform` does.
- End something with a timer, not an animation's completion: a window out of sight may never run the animation to its end.
- A standalone sublayer animates by itself. Change it in `layout()` or on an appearance change inside `CATransaction.setDisableActions(true)`.
- Reduce Motion is honored exactly where `main` honors it.

### D7. Input: what fits, and nothing from macOS 27 alone

- **Mouse handling stays `mouseDown` overrides where it needs the event:** `window.performDrag(with:)` takes the mouse-down itself, and press-then-release tracking is a few lines that match `IconButtonView`. A gesture recognizer is fine where it's simpler; nothing is converted for its own sake.
- **No API that exists only on macOS 27,** not behind an availability check either: a second path means checking the behavior twice. This holds for this change's code only. Elsewhere in Clair such checks are fine, as the downloads ring's is.
- **A right click reaches the next responder in AppKit** when a view's `menu(for:)` is nil. A container with a menu answers nil over an enabled control, so a right click on reload doesn't open the toolbar's menu.
- **Anything over the title bar's height that takes a press** answers `mouseDownCanMoveWindow` false, or the window server drags the window from it. Check each by pressing it right after the window opens.

### D8. Clair's own spring arithmetic

`SpringValue` and `SplitRatioAnimator` import SwiftUI for its `Spring` type alone: `value(target:initialVelocity:time:)`, `velocity(…)` and `settlingDuration`. Phase 1 replaces it with a `SpringCurve` holding the closed forms for under-, critically and over-damped springs. The overlays brief (h) gives the formulas and golden numbers, measured to agree with SwiftUI to about 1e-14, and the settling time of an under-damped spring: `ln((ζω₀ + 1)/0.001)/(ζω₀)`.

The unit tests pin the golden numbers. A test that compares with SwiftUI's `Spring` directly may stay, since the test target may import SwiftUI.

- **Alternative: `CASpringAnimation` for these too.** They drive `layout()` each frame to resize the page, which Core Animation can't.

### D9. Colors

- **`Color.mix(with:by:)` mixes in Oklab with premultiplied alpha.** `NSColor.blended(withFraction:of:)` gives visibly different colors (black mixed with the accent by 0.4: (0, 34, 72) against (0, 54, 102)). Phase 2 adds one Oklab mix for `NSColor`, with the brief's 28 cases as its test.
- **The accent.** In a bare process, SwiftUI's `Color.accentColor` resolved to (0, 136, 255) in Light Mode and (0, 145, 255) in Dark Mode, and `NSColor.controlAccentColor` to (0, 122, 255). Phase 2 measures both in the test copy. The rewritten views use whichever `NSColor` gives `main`'s pixels, through one named helper, and the measurement goes under this decision.
  **As built (phase 2): the accent is `NSColor.controlAccentColor`.** Measured on `main` at `70ad2049` on 2026-12-07 in the test copy, with `compare.sh`'s `overlays` states and the Mac's accent left at its default (multicolour): the tooltip's fill in Dark Mode, black mixed with the accent by 0.4, captured as (0, 29, 72). That is `controlAccentColor`'s (0, 122, 255) mixed so, (0, 29.2, 71.6); with `systemBlue`'s (0, 145, 255), which `Color.accentColor.resolve(in:)` answers in Dark Mode, it is (0, 36.6, 71.6), and an AppKit build that used it captured (0, 37, 72). In Light Mode the notices' gradient came out 2 to 3 levels lighter with `systemBlue`. `NSColor(Color.accentColor)` is `controlAccentColor` too: SwiftUI drew its accent through AppKit's. `OverlayStyle.accentColor` names it, for the notice, the tooltip and their key caps.

- **A grey is an sRGB `NSColor`.** `NSColor(white:)` is in another color space and comes out about 3 levels off.
- **A color on a layer** is resolved inside `effectiveAppearance.performAsCurrentDrawingAppearance` and again in `viewDidChangeEffectiveAppearance`. An incognito window is dark whatever the system is, so never resolve against `NSApp.effectiveAppearance`.
- **A fill that fades between colors** fades from the same white or black at alpha 0, not from `.clear`, or Dark Mode's fade passes through grey.

### D10. The accessibility tree is part of the contract

The runtime suite finds every element by its `clair.*` identifier and reads its `label`, `value`, `isEnabled`, `isSelected` and frame. `compare.sh` compares identifiers, labels, values, types and frames, in tree order.

- **Each view sets the identifier, label, role, value and selected state its SwiftUI form has.** Each brief lists them.
- **A SwiftUI `Text` with an identifier is a static text whose value is its string.** In AppKit that is `ElementView(.staticText, identifier:)` with `setAccessibilityValue`.
- **A `TextLabel` is an element of its own** unless told `setAccessibilityElement(false)`. Inside a composite element, turn it off.
- **A control with no cell** answers `accessibilityHitTest` with itself and gives its own frame, as `IconButtonView` does.
- **An element that mustn't exist.** The suite asserts `!exists` for the toast, `clair.peekSplit` and a collapsed pane header's controls. The code's comments disagree on whether a hidden view leaves the tree. Phase 1 measures it once in the test copy and writes the answer here; until then, a view that mustn't exist is removed from its superview, and a control inside a container that stays is hidden with `isHidden`, never with alpha 0 or a frame off screen.

  **As built (phase 1): a hidden view leaves the tree.** Measured on 2026-12-06 in the test copy (`tests/probe/launch-clair.sh`, macOS 27.2), with `tests/probe/probe.sh send tree` before and after each view was hidden, using views `main` already hides with `isHidden`:

  | The view | How it's hidden | In the tree |
  |---|---|---|
  | `clair.copyURL`, `clair.siteControls` (`IconButtonView`s in the URL field) | `isHidden` at rest | no; yes once the pointer over the sidebar unhides them |
  | `clair.downloads`, `clair.footerNew` (the footer's buttons) | `isHidden` while the New Space form shows | no; yes again once the form closes |
  | `clair.urlField` (an `ElementView` in `URLFieldView`) | its superview, the field, `isHidden` while the New Space form shows | no; yes again once the form closes |

  So `isHidden`, on the view or on an ancestor, takes a view and everything in it out of the tree, and a view that mustn't exist may be hidden rather than removed from its superview. Alpha 0 and a frame off screen weren't measured, and stay ruled out.

- **Order.** A phase dumps `main`'s tree for its surfaces first (`tests/probe/probe.sh send tree`) and adds its subviews in that order.
- **The window's headers stay groups,** not toolbars: the suite uses `toolbars` to find Settings' own.

### D11. The page toolbar

`brief-toolbar.md` has the full structure. The decisions:

- **One class, `PageHeaderView`, a `TitleBarAreaView`, in three instances** for the tab's toolbar or the leading pane's header, the trailing pane's header, and Peek's toolbar. `PageCardView` already takes plain `NSView`s for these and doesn't change. No view controller.
- **`ToolbarArrangement` stays as it is.** It's pure, has 12 tests, and Settings' location bar picker reads its constants. Only the SwiftUI `Layout` over it goes; its switch moves into a tested method.
- **State is one `Equatable` value, `PageHeaderState`,** built from the model and the slot in the observation update. The toolbar reads every tab, so without the comparison it would restyle on any tab's title change.
- **Which controls show depends on the width too,** so `layout()` decides it. A resize changes it without animation.
- **A pane header's controls fade and its host slides** over 0.15 s, ease-in-out, in one `NSAnimationContext` group, when its content changes while the same split stays shown, and not under Reduce Motion. Fading only, with the frames set at once, is the fallback if the slide misbehaves; the pull request says so if it's taken.
- **A press on a blank part of the other pane's header focuses the pane** (D3), then drags the window as now.
- **Control frames are pulled, not pushed.** When the engine asks for an anchor, the controller asks the focused pane's header, which brings itself up to date first. `toolbarControlFramesChanged`, `toolbarFrames` and `toolbarFramesPane` go, and with them the stale anchor.
- **Shared with the sidebar, below its containers:** `NotSecureMark` moves out of `URLFieldView`, and the Site Control Center hangs from D12's presenter in both. `TopRowView` and `URLFieldView` stay as they are. The toolbar's and the sidebar's tooltip lookups stay separate, so no translator's comment changes.
- **One Peek toolbar, moved between the cards,** with the old card's reference cleared when it moves.

- **Alternative: one view for the sidebar's top and the toolbar.** The sidebar splits these controls over two views with full, compact and stripped rows and buttons that show on hover. One view for both would be mostly mode switches.

  **As built (phase 4): what `main` does with the presses the brief marked unverified.** Measured on `main` at `1df69c8c` on 2026-12-07 in the test copy (`tests/probe/launch-clair.sh` through `sidebar-state.sh`, macOS 27.2), with the toolbar shown, the probe's right clicks and the mouse's own events (`build/probe/bin/drag`, `mouse`, and a press held for a set time and moved by a set distance):

  | What | On `main` |
  |---|---|
  | A right click on an enabled plain button (the toggle, reload, the link, site controls, the split button) | Nothing: no menu opens. |
  | A right click on a disabled button (back on a tab with no history) or a blank part | The toolbar's menu: Copy URL, a separator, Hide Toolbar. |
  | A right click on the not-secure lock | Nothing, though a drag from it moves the window as from a blank part. |
  | A drag from the host | Doesn't move the window, and doesn't open the command bar, also when it comes back and ends on the host. |
  | A press on the host that moves, or lasts | Opens the command bar if it moved 4 pt or less and lasted 0.7 s or less; not if it moved 5 pt or lasted 0.8 s. SwiftUI's tap failed past those. |
  | The first click on the host in a window that isn't key | Only brings the window forward: the command bar doesn't open. A second click opens it. |
  | The not-secure lock's accessibility frame | 11.5 × 12 pt, at 399.5, 10 in the toolbar for a host 94 pt wide in a 962 pt toolbar: the image, 12 × 14, drawn with its alignment rectangle centred in its 16 × 24 box and so half a point right of the box's middle, 1 pt in at its top and bottom and half a point in at its trailing side, as in the URL field. |

  So `PageHeaderView.menu(for:)` answers nil over an enabled control and over the lock, and the header takes a press on the lock as its own; `PageHeaderHostView` doesn't accept the first mouse, moves no window, and clicks only for a press that stays within 4.5 pt and ends within 0.75 s; `NotSecureMark` has a `.centred` placement for the toolbar, which reports the frame measured.

  **As built (phase 4): what `compare.sh` and the hand checks found SwiftUI did.**

  - **The host is its padded text, not its room.** SwiftUI offered the padded text the arrangement's width and centred what it took: the text's own width, to a whole pixel, plus 6.5 pt each side, so "localhost" is 69.5 pt in a 70 pt room. Cut with "…", the text took the cut line's width, not all it was offered, and so sat up to a few points right of where an AppKit field drawn across the room would; with too little room for "…" it took all of it, and with none it drew nothing. `PageHeaderHostView.frame(in:header:)` does the same, and hides its text when it has no room: a text field draws its whole text in no width.
  - **The host is a control.** In the title bar the window server drags the window from a press on a plain view, whatever its `mouseDownCanMoveWindow`, and only an enabled control stops it (sidebar D22): as an `ElementView`, the host let a drag from it move the window. It's a cell-less `NSControl`, with `IconButtonView`'s accessibility, and when a control moves while it shows, as the host does when its text changes, the header has AppKit work the draggable area out again.
  - **A right click on the host is the header's.** AppKit lists a menu under the view it opened for: `main`'s menu came from the toolbar's background and was listed after the toolbar's controls, so the host has no menu of its own and the click goes on to the header.
  - **The pane header's fade, recorded in builds slowed 10×,** matches `main`'s at 1200 pt: the same frames at the start and the end, and at most 10 levels apart in between, from the captures' timing. In a pane narrow enough to cut the host, the host's slide differs while it runs: SwiftUI kept the text cut as it was until the end, while the AppKit text is cut again as the host widens. Both end the same.

### D12. One popover presenter

`URLFieldView` and `SidebarFooterView` each hold the same 70 lines: a private anchor view, showing, closing, the delegate's `popoverDidClose`, and the deferred acknowledgement. Phase 1 moves them, unchanged in behavior, into one `PopoverAnchorView`: an invisible view laid over a button, which shows a transient `NSPopover` while its condition holds and it's in a window and not hidden.

- **The popover hangs from the anchor view, not the button.** AppKit lists a popover under the view it hangs from, and `IconButtonView` answers no children, so the Site Control Center would be hidden from XCUITest.
- **Phase 4 gives the toolbar's site-controls button the same presenter,** in place of SwiftUI's `.popover`, with the Site Control Center's content still the hosted SwiftUI view until phase 5.
- **From phase 4 the Site Control Center closes when its anchor goes away** (D3): on `viewDidHide`, on leaving the window, and when its pane stops being the focused one. Closing clears `isSiteControlCenterOpen`, within a turn of the run loop (see "As built" below for why not in the same one, and why that's safe). Nothing hands it over.
- **The button that was clicked presents.** It records itself as the place (`.sidebar` or `.pane(n)`) with the flag, in the same turn, so the header that was focused a moment ago never shows it.
- **A flag left true is the failure to guard against:** it makes every site-controls button ignore clicks and keeps a revealed sidebar from hiding. Phase 4's unit tests walk each way the anchor can go away.

- **Alternative: keep moving it to the other button.** That needs hand-over rules between presenters and an owner for the turn in which the focus changes. The owner chose closing.

  **As built (phase 4): where the place is kept, and when the flag clears.** The model holds the place beside the flag, `siteControlCenterPlace` (`.sidebar` or `.pane(n)`, `.sidebar` until a header's button sets it), and each presenter's condition is the flag and its own place, with a header's also needing its pane to be the focused one: nothing else, not `bubblesInSidebar`, decides which one shows. `PopoverAnchorView` is unchanged: when its header is hidden (the toolbar turned off, page full screen, the split ending) or leaves its window, it closes the popover and clears the flag on the next turn of the run loop, which the place makes safe, since no other presenter wants it meanwhile. When the pane stops being the focused one, the anchor's condition stops holding, which closes the popover without telling the model, so the header clears the flag itself in its update, a turn after the focus changed. In that one turn the site-controls buttons still ignore clicks and a revealed sidebar stays, and no presenter shows the popover, since each wants its own place. Each way is a unit test in `PageHeaderTests`.

### D13. The command bar and find

`brief-command-bar-find.md` has the keys, the metrics and the accessibility contract. The decisions:

- **The field is a plain `NSTextField`** whose delegate handles `control(_:textView:doCommandBy:)`, as the four AppKit fields already in the window do. Up, Down, Tab, Shift+Tab, Return, Esc and Delete arrive there as commands, after the input method has had its turn, so a composition is never submitted or cancelled by them.
- **Option+Cmd+Delete and Cmd+Return** are taken in a `performKeyEquivalent(with:)` override on the panel, which answers false for every other key, and for these two while the field has marked text, so the input method gets them first. Checked against the pinned tree (Chromium 157.0.8103.78, `ui/base/cocoa/command_dispatcher.mm`): the window's delegate goes first and runs only reserved commands, then the view hierarchy, then the delegate again, which hands a menu command to the main menu; and a key-down with Option goes that way too, from `preSendEvent:`. Neither key is a menu accelerator (`accelerators_cocoa.mm`) or a hidden shortcut (`global_keyboard_shortcuts_mac.mm`), and the page's view answers a key equivalent only while it's first responder. A key with both Option and Cmd that nothing handles reaches the override twice, once from AppKit for Cmd and once from `preSendEvent:` for Option, so the override must answer the same both times.
- **One function decides what a key does** from the selector, the modifiers and whether it's a repeat, so unit tests call it without an event.
- **Shift+Tab is swallowed like Tab. Every Return variant submits. Plain Up and Down move the selection** and arrows with modifiers edit the text. Tab in the find field is swallowed.
- **After Tab or Delete changes the model's text, the field is written at once,** through its editor, before the command returns. A wait for the next observation turn lets fast typing land in the old text.
- **Never write to the field while it has marked text,** and never set `stringValue` on a field being edited: that ends the edit.
- **Focus is taken in `updateOverlays`,** one hop after the model changes: add the view, lay the root out, make the field first responder, select all. Not in `showCommandBar`: the engine gives the page the keyboard after `activeTabChanged`, and a focus taken in the same turn loses to it. If something still steals the focus afterwards, fix the order; don't bring back a loop.
- **A second focus request for find** calls a method on the view, which makes the field first responder and selects all of its text, also while it's being edited (D14). `findFocusRequest` goes.
- **Rows are five plain views** shown by index, each with a `HoverTracker`. No table: there are at most five, with no scrolling, reuse or drag. A row remembers the suggestion it showed when the press began, and the release submits only if it still shows that one.
- **The panel's height is 64, or 77 + 50 for each row it shows.** The root reads that in place of `fittingSize`.
- **Find opens as it does on `main`,** including whether it searches the previous term at once; the sub-agent measures that first. Two things can start that search: Chromium's find controller searches the prefilled text itself when it shows the field, highlighting without scrolling (D14), and the SwiftUI view may search again when it appears.
- **Cmd+F with the command bar open** puts the keyboard in the find field, opening it first if it's closed, and leaves the command bar showing, as the brief reads `main` to do; phase 6 measures that first. The same holds when find is already open (D14, `browser-window`).
- **`commandBarHost` and `findHost` are renamed** when they stop holding hosting views, with the two tests that read the first.

  **As built (phase 6): what `main` does with the keys and the opening the brief marked unverified.** Measured on `main` at `4b8a57d3` on 2026-12-07 in the test copy (`tests/probe/launch-clair.sh`, macOS 27.2, keyboard navigation on), with the probe's keys, and with real key events (`build/probe/bin/keys`) where an input method had to see them, through the Japanese Romaji input method:

  | What | On `main` |
  |---|---|
  | The divider and the panel's height | 1 pt: the panel is 127 pt with one row and 327 with five, 77 + 50 for each, and 64 with none. |
  | Shift+Tab in the command bar | Keeps the keyboard in the field and selects all its text: SwiftUI's focus loop had the field alone. Tab in the find field, and Shift+Tab there, do the same. |
  | Up and Down with Shift, Option or Command | Move the selection, as plain Up and Down do. Ctrl+N and Ctrl+P don't. |
  | Option+Return, Ctrl+Return | Option+Return submits as Return does. Ctrl+Return does nothing: the bar stays, and the field's text doesn't change. |
  | The text an input method composes | The field shows it, but the command bar's rows stay those of the text before it, and find doesn't search it, until it's committed: SwiftUI's binding didn't pass marked text on. |
  | Return while an input method composes | Commits the composition and submits the selected row of the text before it: "かな" composed over an empty field opened the empty query's first row. In find it only commits. |
  | Esc while an input method composes | Closes the command bar, or find. |
  | Find opened with its previous term | Searches the term again as a step to the next match: "needle", three times in `tests/probe/pages/find.html`, read "1 of 3" when typed and "2 of 3" when find opened again after Esc, and the page scrolled to the second match. Chromium's own search as find shows (D14) highlights without moving; the step was the SwiftUI view's, which searched the text it opened with as it appeared. |
  | Cmd+F with the command bar open and find closed | Opens find with its previous term, gives it the keyboard with the text selected, and leaves the command bar showing. Esc then closes find, and the command bar stays, without the keyboard. |
  | Cmd+F with the command bar open over an open find | Leaves the keyboard nowhere: the find view's hosting view became first responder, but SwiftUI's focus state was already true, so its field never took it, and typing changed neither field. |
  | A row under the pointer | Tinted, with its × when it can be deleted, only once the pointer has moved onto it from another row. A pointer that came onto a row from the field above it, or from outside the panel, left it plain and showed no ×, with the probe's moves and the mouse's own alike, however long it moved about on the row. |

  So the AppKit views do as `main` does, rather than as this decision and D18 first said: Shift+Tab, Tab in find and Shift+Tab in find select the field's text, every arrow moves the selection whatever its modifiers (a key bound to two commands, as Option+Down is, moves it once), Ctrl+Return does nothing, marked text reaches neither the model nor a search, and find searches the text it opened with once, as its view joins the window. Three differences a person can meet are defects removed by construction (D3), with a Changie fragment each: Return and Esc during a composition only end the composition; Cmd+F over the command bar puts the keyboard in an open find field, as the `browser-window` spec says, wherever it was; and a row takes the hover of a pointer however it came, from its own tracking area, as the sidebar's rows do (and, as D18 says, keeps it while the pointer rests there and the results change). Shift+Tab never left the command bar without the keyboard, so that item of D3 didn't happen on `main`.

  **As built (phase 6): what `compare.sh` found SwiftUI did.** The `command-bar-find` states, against `main`:

  - **SwiftUI's field was an `NSTextField` 2 pt wider than its room each side and 2 pt shorter than VoiceOver read it,** which reads a text field a point larger each way: 22 pt high in the command bar, 16 in find. The AppKit fields take those frames, so their text, caret and accessibility frames are `main`'s.
  - **The divider is white at 10% in Dark Mode,** as SwiftUI's `Divider` was there: AppKit's separator colour came out 5 levels lighter on the panel's fill. In Light Mode the two agree.
  - **A symbol at the body font's size reads, for VoiceOver, as all of its ink,** the faintest edge pixels too, half a point more than `SymbolView.inkBox` gives: find's magnifier and buttons say so (`FindSymbolView.inkFrame`).
  - **What's left:** the command bar's 16 pt magnifier differs on its antialiased edges by up to 40 of 255, in the same box, and find's text by up to 7 in Light Mode; and the row under the pointer, which `main` didn't hover in `compare.sh`'s runs, shows its tint and its ×, measured as `main`'s by hand (246 on the white panel in Light Mode).

### D14. Find: what the engine gives it

Read in the pinned tree (Chromium 157.0.8103.78) and measured on `main` at `1e22984a` with the probe, on 2026-12-06. An earlier form of this decision said, from memory, that Cmd+F with find open did nothing and needed an engine change. That was wrong.

**What Chromium does** (`chrome/browser/ui/find_bar/find_bar_controller.cc`):

- **Cmd+F, Cmd+G and Shift+Cmd+G all run `FindBarController::Show()`,** which calls `FindBar::Show(animate, focus: true)` and then `FindBar::SetFocusAndSelection()`, every time, whether or not find is showing.
- **Then, unless the field holds text the user typed, `Show()` takes the page's selection** (trimmed, up to 250 UTF-16 code units), gives it to the field with `SetFindTextAndSelectedRange`, and searches for it with the selection as the active match and no scrolling. With no selection it searches the prefilled text, highlighting only. The controller's flag for this is true while the last text the user typed isn't empty, so a field the user typed in and then emptied takes the selection again.
- **A tab switch runs `ChangeWebContents()`,** which hides the field when the new tab has no find open, and otherwise prefills the text and calls `Show(animate: false, focus:)` with the tab's `find_ui_focused`: whether the field had the keyboard when the tab was left. Chrome's own find bar keeps that flag (`find_bar_host.cc`, `SetFindBarIsFocusedOnCurrentTab`).
- **The find text is one for the whole app on a Mac.** `FindBarPlatformHelperMac` writes what the user types to the system's find pasteboard and clears every other tab's search, and gives the controller the pasteboard's text when another app changes it (`FindBarController::SetText`). It is made whatever `HasGlobalFindPasteboard()` answers. So two tabs with find open show the same text; that is Chromium's doing and stays. What is typed in an incognito or a guest window isn't written to the pasteboard, so there each tab keeps its own text.

**What Clair does with it** (`ClairFindBar`, `engine/overlay/chrome/browser/clair/window/clair_browser_window.mm`):

- **`Show()` ignores `focus`** and calls `showFindWithText:`, which opens the field or, when it's open, asks it to take the keyboard. `SetFocusAndSelection()` is empty.
- **`SetFindTextAndSelectedRange` only stores the text.** A field that's showing never hears of it.

**Measured on `main`:**

- **Cmd+F with find open and the keyboard in the page** puts the keyboard in the field with its text selected: typing "o" over "Count" left "o". The same with the keyboard already in the field. No code selects it: by reading, the SwiftUI field selects its text as it becomes first responder.
- **Cmd+F with "Counter a" selected in the page** opened the field holding the previous term, "Count", not the selection. By the code, Chromium had searched for the selection and the SwiftUI view then searched for "Count"; the count read "1 of 2", which is "Count"'s.
- **Switching back to a tab whose find was open, left with the keyboard in its page,** put the keyboard in the find field with its text selected: the next key typed replaced the text.

**The decisions:**

- **Cmd+F with find open keeps working, with no engine change** (phase 6). `showFind(text:)` on an open field calls the find view's focus method, which makes the field first responder and selects all of its text, also while it's being edited, as Chrome's `FocusAndSelectAll` does. The `browser-window` spec gains the sentence and a scenario for it; nothing a person meets changes, so it needs no Changie fragment.
- **The engine says whether the field takes the keyboard** (phase 7). `showFindWithText:` gains a `focus` argument and `ClairFindBar::Show` passes its own. With it false, the field shows and the keyboard stays where it is.
- **The engine learns whether the field has the keyboard,** so a tab left with the keyboard in find gets it back there, as in Chrome, and one left with the keyboard in its page doesn't. Phase 7 reads `find_bar_host.cc` and picks how: a call from `ClairUI` when the field gains or loses the keyboard, which sets `find_ui_focused`, or a question the engine asks as the tab is left.
- **A text the engine sets while the field shows reaches the field** (phase 7). `SetFindTextAndSelectedRange` on a showing field tells the window, through the same call with `focus` false. `ClairUI` replaces the field's text when it differs and selects all of it. It doesn't search for it again, since the engine has started that search, and it doesn't write over marked text (D13). The same holds for a text that arrives before the view exists: when find is closed, `Show()` opens it with the previous term and sets the selection in the same turn, and the view is made a turn later. If phase 6 finds that `main` searches when the view opens and keeps that, the view searches only the text find opened with, never one the engine set afterwards; searching the selection again would move on to its next match and scroll the page. This covers the page's selection and a find pasteboard that another app changed; the second was read, not measured, and phase 7 measures it first.
- **`CanPopulateFromSelectedText()` stays true:** Cmd+F takes the page's selection, as in Chrome.
- **It is its own phase** because every push to a pull request that changes the engine key restarts the 20-minute patch check, and the merge waits for an engine build. Phase 6 must not wait on that.

- **Alternative: leave the two defects for a later change.** They are in the code phase 6 rewrites and phase 7 was already an engine phase for find; fixing them there costs one engine build that the plan already had.
- **Alternative: answer false from `CanPopulateFromSelectedText()`,** so Cmd+F never takes the selection. That hides one case and leaves the find pasteboard's.

  **As built (phase 7): what `main` did with the engine's text and the keyboard.** Measured on `main` at `16ad4707` on 2026-12-08 in the test copy (`tests/probe/launch-clair.sh`, macOS 27.2), with the probe's keys and clicks, a real double-click (`build/probe/bin/mouse`), the page's `document.hasFocus()` and `scrollY` over the DevTools protocol, and the app's focused accessibility element, on `tests/probe/pages/find.html` ("needle" three times, "Count" once at the top):

  | What | On `main` |
  |---|---|
  | Cmd+F with "Count" double-clicked in the page, find closed, nothing searched before | The field opened empty, with no count: Chromium searched "Count", and the field never heard of it. |
  | The same after a search for "needle" | The field opened holding "needle", reading "1 of 3": Chromium searched "Count", then the view searched "needle" on from it. The page's selection was gone. |
  | Cmd+F with "Count" double-clicked, find open holding "needle", untouched since it opened | The field kept "needle" and read "1 of 1", "Count"'s count. The page didn't scroll. |
  | Another app setting the find pasteboard to "Count" while find showed "needle", Clair then brought forward | The field kept "needle" and read "0 of 1": Chromium searched "Count", highlighting without selecting a match. |
  | A switch back to a tab whose find was open, by a click on its row or Cmd+Option+Up and Down, left with the keyboard in its page or in its field | The field had the keyboard either way, and the page didn't. |
  | A selection a script made (`getSelection().addRange`) | Cmd+F didn't search it in the one run tried, where a double-click's was: the runtime tests select by double-clicking. |

  So each row but the last is a defect D3 lists. The runtime find class tests Cmd+F with a selection, with find closed after a search and with it open and emptied, and the switch both ways; on `main`'s build the first and the switch back to a page fail.

  **How the engine learns that the field has the keyboard: it asks, as the tab is left.** Chrome's `FindBarHost` keeps `find_ui_focused` from its focus manager's changes (`OnWillChangeFocus`), from `SetFocusAndSelection` and from `RestoreSavedFocus`, and `FindBarController::ChangeWebContents` reads it only when it shows a tab again. Clair's window has no focus manager, and a report from `ClairUI` as the field loses the keyboard would be counted against the wrong tab: `ClairBrowserWindow::OnActiveTabChanged` gives the new tab's page the keyboard before `FindBarController::HandleActiveTabChanged` moves the controller to the new tab, so the field's loss would land on the tab being left, as "not focused", every time. So `OnActiveTabChanged` first calls `ClairFindBar::ActiveTabWillChange()`, which, while find shows, sets the leaving tab's `find_ui_focused` from `-[ClairWindow findHasKeyboard]`: whether the find field is being edited. `EndFindSession` clears it, as in Chrome. A click on a row in the sidebar doesn't take the keyboard (the list refuses first responder), so a switch by click is asked before anything moves it.

  **The text.** `ClairFindBar::Show` passes its text with `focus`; `SetFindTextAndSelectedRange` passes its text with `focus` false while find shows. On an open field, `showFind(text:focus:)` gives the text to the view's one method, which replaces the field's text when it differs and isn't being composed, all selected, and the model's text follows. Before the view is made, a text with `focus` false is the engine's (the page's selection on Cmd+F with find closed, as `Show()` sets it right after opening): the view opens with it and doesn't search it, and a second `Show()` only adds the keyboard. `Show()` passes the controller's text, which `FindFromField` keeps equal to what the user typed, so Cmd+F with the field open still keeps it. Since `HasGlobalFindPasteboard()` answers false, a switch between two tabs with find open now shows each tab's own text, where `main`'s field kept the one it had; typing in one tab clears the others' searches (`FindBarPlatformHelperMac`), so they open with the same text.

### D15. The overlays, the switcher and Peek's buttons

`brief-overlays-animation.md` has a section for each. The decisions:

- **Plain views, no view controllers.** `BrowserWindowController` keeps deciding which pane shows what and pushes values into views that update in place. A view is not replaced to update it: one out of its window for a moment loses its press and its hover. Today's toast and infobar hosts are rebuilt on every pass; the AppKit ones aren't.
- **Shapes are layers** (`cornerRadius` with `cornerCurve = .continuous`, `borderWidth` for SwiftUI's inner stroke, `shadowPath` always). Text is `TextLabel` and symbols are `SymbolView`.
- **New shared views:** `CapsuleLabelView` for the toast and the link status, `KeyCapView` for the tooltip's and the notice's keys.
- **`IconButtonView` gains two options** for Peek's buttons: no tooltip of its own, and an accessibility label apart from its tooltip.
- **`NoticeState`, `NoticePopupView` and `TabSwitcherPanelModel` keep their names,** which tests use.
- **The notice view stays in the tree while empty,** or its observation stops and it never hears that it should show.
- **The notice's 200 ms wait before it's cleared stays; the 30 ms before it springs goes** (D3).
- **Clicks on the toast, the link status, the notice's margin and the strip beside Peek's buttons** go where they go on `main`; the sub-agent measures each first.
- **`SpringProgress`, `EasedProgress` and the banner's own driver stay three.** Merging them is not this change's work.
- **`SelfSizingHostingView` and `NSHostingView.edgeToEdge` are deleted by the phase that removes their last user.**

  **As built (phase 2): what `main` does with clicks, Return and a press during an update.** Measured on `main` at `70ad2049` on 2026-12-07 in the test copy (`tests/probe/launch-clair.sh`, macOS 27.2) with the probe, on `tests/probe/pages/clicks.html`, which counts the presses that reach the page in its title:

  | What | On `main` |
  |---|---|
  | A click on the toast | Taken by the toast: the page doesn't get it. The same 4 pt above and below it, in its hosting view's room; a click 1 pt beside it reaches the page. |
  | Where the toast sits | 36 pt above the page area's bottom, not 16: its hosting view was 68 pt high, 40 pt more than the capsule, which it centred, and the view sat 16 pt above the bottom. The same in a split. |
  | A click on the link status | Taken by it; one 16 pt above its centre, beside it, reaches the page. Its hosting view was the capsule's size. |
  | A click on the notice | Taken by its body, on the text and on the bubble before the text; one in its 12 pt margin, beside or above it, reaches the page. |
  | Return with the crashed page showing | Reloads the page: with the keyboard where the crash left it, after a click on the crashed page, and after a click on the tab's row in the sidebar. |
  | Return with an infobar's OK showing | Not measured: no infobar with an OK button could be raised in the test copy. The ones it can show, such as `--enable-automation`'s, have only ×. The OK button had the same `.keyboardShortcut(.defaultAction)` as Reload. |
  | A press on an infobar's × held 0.6 s while the overlays update | Lost: the bar stayed. The page changed its title every 50 ms (`clicks.html?tick`), and each change made a new hosting view for the bar. The same press on a page whose title stays dismissed it. |
  | A press on the toast while it updates | Nothing to lose: the toast has no action. |

  So the AppKit capsules take the clicks on them and do nothing with them, the toast's also in the 20 pt above and below it that its hosting view covered, and the toast sits 36 pt above the page area's bottom. The notice's body takes its clicks and its margin passes them on. Reload and an infobar's OK have Return as their key equivalent, which Return reaches as it did Reload on `main` (checked by hand on the crashed page). Each view updates in place, so the press on × outlasts the updates: a defect a person could meet, which D3 lists, so this phase has a Changie fragment.

  **As built (phase 3): a click beside Peek's buttons.** Measured on `main` at `aac3b530` on 2026-12-07 in the test copy with the probe, on `tests/probe/pages/clicks.html` opened in a Peek from itself, which counts the presses that reach it in its title. The buttons' hosting view covered a strip from the column to the page area's trailing edge, or, where Confirm has too little room there, 110 pt ending at the column's trailing edge, reaching 62.5 pt over the Peek in a 1200 pt window:

  | Where | On `main` |
  |---|---|
  | Between two buttons, in the 13 pt between the Peek and the column, beside the column in the strip, and in a button's corner outside its disc | The click catcher's: the Peek closes. In a 1200 pt window, a full-screen one and a split's pane alike. |
  | The part of the strip over the Peek, in a 1200 pt window | Lost: neither the Peek's page nor the catcher got it, and the Peek stayed. A click a few points to its left, or below it, reached the page. |
  | The same in a split's pane | The Peek's page. |

  The lost click came from SwiftUI's hosting view, not from a choice: the click reached neither the catcher nor anything else, and the page dropped it. Chromium drops a mouse event unless the window's content view, hit-tested again, finds the page under it (`shouldIgnoreMouseEvent:` in `render_widget_host_view_cocoa.mm`); most likely that second hit test found the hosting view, which a split's own hit testing (`PageCardView.hitTest`) didn't. It covered a corner of the Peek's page where a site's own buttons often are, as an invisible dead area that a split didn't have. The AppKit column answers a hit test with a disc (or Confirm's pill) and nothing else, so its clicks go where `main`'s did, but for that strip over the Peek, where the page now gets them, as in a split: a defect removed by construction (D3), which a person could meet, so this phase has a Changie fragment. Measured on the branch the same way, the rows above hold, and the strip over the Peek reaches the page in a 1200 pt window too.

  **As built (phase 3): the switcher's cards and Peek's buttons, against `main`.** What `compare.sh`'s `switcher-peek` states found, and what the views do for it:

  - **SwiftUI put each view on the window's nearest pixel from where it was laid out** (sidebar D19), here from the panel's unrounded corner: its 937.5 pt content sits a quarter point in from a window on whole points, drawn half a point in. The cards and what's in them are laid out from there, and the title is centred by its unrounded width.
  - **A split's card shows the inner halves of its two previews.** SwiftUI's row offered each page half the card, but a page with a preview took the width its preview has at the card's height, and the row overflowed the card evenly: a page cut to the card's shape is a whole card wide. `SwitcherPreviewView.pageFrames` does the same, reading each preview's shape from its pixels, as SwiftUI did, and, as SwiftUI did, lets a page with a preview take its room before a blank one, which may be left none.
  - **A long title is cut where SwiftUI cut it,** in the room its unrounded width leaves: a quarter point less cuts a letter more ("test…" for "test p…").
  - **A favicon in a page with no preview is scaled by a layer,** as the sidebar's extension icons are (sidebar D20); drawn, its edges came out up to 35 of 255 off.
  - **Each card's frame, as VoiceOver and the runtime suite read it, is what SwiftUI gave:** the preview and the favicons where they're drawn and the title where it was laid out, not the 12 pt around them, unless the card is selected, when the highlight is all of it. A split's card was wider on `main`, by its pages' previews reaching past the card (from 56 pt before it to 80 pt after it in the probe's state); the AppKit card gives what it draws, the preview's own frame. This is the one frame `compare.sh` reports as different.
  - **Peek's glyphs are centred by their alignment rectangles,** as SwiftUI centred a symbol: Close's × and Open in Split View's glyph sit a pixel higher than `SymbolView`'s centring by the image would put them.
  - **The disc's hover and hairline cast their own faint shadows on the disc,** as SwiftUI's shadow fell from each part (as phase 2 found for the capsule), which darkens a hovered disc by 3 levels in Light Mode.
  - **Confirm, recorded in builds slowed 10×, does what SwiftUI's did:** the red pill fades in at its full width and out where it was, the disc fades the other way where it is, "Confirm" fades in and out in place, and the × moves and turns white or back. The buttons ride the Peek's corner out as they did.
  - **In a split, hovering Peek's Close showed the tooltip of the pane header's button under it** on `main`: both were SwiftUI controls, and `TooltipCenter` let the one the pointer entered last own the tooltip. An AppKit control is always inside a SwiftUI one for `TooltipCenter`, so Close's own tooltip shows; and while it shows Confirm, which has no tooltip, it hides the tooltip of whatever is under it, and gives it back as the pointer leaves (`IconButtonView.showsTooltip`). A defect removed by construction (D3), with a Changie fragment.

### D16. Proving nothing moved

Each phase is checked against `main` by machine, as the sidebar's were (its D23):

- **`tests/probe/compare.sh`** captures `main`'s build and the branch's in a list of states and reports the pixels and the accessibility elements that differ. Today it captures the sidebar's strip and the window's top. Phase 1 teaches it to capture the page area, a child panel and a popover's own window, and to run a named group of states, so a phase runs its own in minutes, not the full 4.5 hours.
- **Each phase adds the states for its surfaces first,** and shows that `main` against `main` reports no difference in them, before it rewrites anything.
- **The bar:** no pixel differs by more than the capture's noise (2 of 255), and no identifier, label, value, type or frame differs. A difference that's kept is listed in the pull request with its reason. Edge pixels of symbols differ by up to 34 of 255 between SwiftUI and AppKit; the sidebar's migration accepted that.
- **Animations** are compared by recording (`record.sh`) or, where clicks don't reach the app during a recording, in a slowed build, as the sidebar's were.
- **Each phase runs the runtime classes that drive its surfaces locally,** then the merge queue runs the whole suite.
- **What no runtime test covers is checked by hand with the probe,** in Light and Dark Mode and in an incognito window: find, keyword mode, Option+Cmd+Delete, a row's ×, Shift and Cmd+Return, the scrim, input methods.

The owner also checks the result by eye. That doesn't replace the above.

  **As built (phase 8): the whole comparison, and three differences accepted for later.** `compare.sh` ran every state against the commit before phase 1 (`70ad2049^`), in Light Mode, Dark Mode and with a narrow sidebar (#396). Each difference it found was listed in a phase's pull request, came from other changes merged to `main` since the base, or is known to vary between runs, but for three. The owner accepted those three as they are, to look at later:

  - **A tooltip's key cap:** its glyph sits 1 px (half a point) to the left, inside an unchanged cap, in `hover-tabClose`, `page-peek-close` and `page-peek-beside-hover`, up to 220 of 255 on the glyph's edges. Phase 2's tooltip states match, so it depends on where the tooltip lands on the pixel grid.
  - **`popover-controls-pinned`, Light Mode only:** the hovered tile's tooltip shows over the Site Control Center.
  - **Narrow `top-loading-menu`:** the page is in a different state, the tab still loading where the base had finished, probably from the new tab page's changes on `main` since the base.

### D17. The check that keeps it so (dropped)

**Dropped by the owner during phase 8:** no check is added, and the merge gate doesn't enforce where SwiftUI is imported. Phase 8 only deletes what's left of SwiftUI in the window's files, and `docs/native-window.md` says which files are SwiftUI. The `build-pipeline` delta spec went with it. What follows was the plan.

Phase 8 adds `scripts/check-swiftui-scope.sh`, beside `check-localization.sh`: it fails when a file under `native/ClairUI/` imports SwiftUI and isn't on its list, and when the list names a file that doesn't exist or doesn't import it. The list is the files of the dialogs, the import flow, Settings and About, and the wrappers they need. It is plain `grep`, so it runs in the merge gate's `Lint` job on Linux and adds no macOS job. It has a test file beside it and a line in `scripts/README.md`.

  **As built (phase 8): what was left, and the one file split.** No window file imported SwiftUI by phase 8, so nothing in one was left to delete. Thirteen files import it: `AboutWindow.swift`, `ClairDialog.swift` and the dialogs' files (bookmarks, extension confirmations, Link Rules, Manage Spaces, pinned tabs, profiles), `Import/ImportDialog.swift`, `SettingsWindow.swift`, `ProfilesSettingsView.swift` and `LocationBarPicker.swift`, and `SpaceIconField.swift`. That last file also held `IconPickerView`, the AppKit icon picker that the Space header and the New Space form use, so the window's picker sat in a file that imports SwiftUI; it moved, unchanged, to `IconPickerView.swift`, and `SpaceIconField.swift` keeps only Manage Spaces' wrapper. The unit tests may import SwiftUI (D8). `SidebarActions`, which the headers and the popovers used as much as the sidebar, is `WindowActions`.

### D18. Answers to the briefs' open questions

**`brief-toolbar.md`, section 8**

| # | Question | Answer |
|---|---|---|
| 1 | Does a click on the other pane header's blank area focus the pane? | Yes (D3, D11). |
| 2 | A right click on a plain button | Does nothing, as on `main`. |
| 3 | The host's first click in a window that isn't key | As on `main`; measure it first. |
| 4 | Slide, or fade only | Slide; fading only is the fallback (D11). |
| 5 | Shared control factories | No. The lookups stay separate. |
| 6 | The stale pane's anchor | Fixed by pulling the frames (D3, D11). |
| 7 | One Peek header or two | One, with the old reference cleared. |

**`brief-command-bar-find.md`, section 7.2**

| # | Question | Answer |
|---|---|---|
| 1 | Shift+Tab | Swallowed, like Tab. |
| 2 | Cmd+F with the command bar open | The keyboard goes to find and the bar stays, as on `main` (D13). |
| 3 | Hover after the results change | The row under a resting pointer stays hovered. |
| 4 | Find searching the previous term on opening | As on `main`; measure it first. |
| 5 | Cmd+F with find open and the page focused | Works on `main` already, and is kept (D14). |
| 6 | Arrows with modifiers, Option and Ctrl+Return | As the brief proposes (D13). |
| 7 | Tab in the find field | Swallowed. |
| 8 to 10 | The divider, Return during composition, the properties' names | Measure the first two; rename (D13). |

**`brief-overlays-animation.md`, "Open questions"**

| # | Question | Answer |
|---|---|---|
| 1 | Which accent | The one that gives `main`'s pixels (D9). |
| 2 | Reduce Motion for the notice | As on `main`: it springs. |
| 3 | Clicks on the toast and the link status | As on `main`; measure it first. |
| 4 | A click beside Peek's buttons | As on `main`; measure it first. |
| 5 | The notice's 30 ms | Dropped (D3). |
| 6 | One display-link driver | Not in this change. |

**`brief-popovers.md`, "Owner's calls"**

| Question | Answer |
|---|---|
| May the Site Control Center close when its button goes away? | Yes (D3, D12). |
| Badge text on the popover's tiles | None, as on `main`. |
| Pin for VoiceOver and the keyboard | As on `main`: under the pointer only. |
| Hover fades under Reduce Motion | They stop, as the sidebar's do (D3). |
| The download row as a group | No. One element, as on `main`. |
| Does "Show All Downloads" close the list? | No, as on `main`. |
| Before or after the toolbar | After (phase 5), so no SwiftUI anchor wrapper is written. |

### D19. The keyboard after a rename in the sidebar

Measured on `main` at `1e22984a` with the probe on 2026-12-06, reading the page's `document.hasFocus()` after a click in the page and then:

| Then | The page has the keyboard |
|---|---|
| a click on the active tab's row, on the list's empty area, on reload | yes |
| a tab's rename ended by Return, by Esc, or by a click in the list | no |
| a Space's rename ended by Return or by Esc | no |
| a new folder named, Return | no |

A page has the keyboard only while its view is the window's first responder (`RenderWidgetHostViewCocoa`). When a name field leaves the window, AppKit makes the window itself first responder, and nothing gives the page its turn back: Chrome's own windows do that through their focus manager, which Clair's window doesn't have. So keys go nowhere until the page is clicked. The code before the sidebar's migration (`ed911741`) asked for the page's focus in the same two places as now, the command bar's closing and page full screen, so the defect is older than that migration; the older build wasn't run.

- **A name field that ends its edit gives the keyboard to the page,** through `-[ClairBrowser focusPage]`, as the command bar's closing does: `RenameField` (a tab's and a folder's name) on Return, on Esc and on a click outside it, and `SpaceNameField` on Return, on "Done" and on Esc. What ends an edit and what it keeps don't change: a click outside a Space's name field still leaves it open.
- **Not when something else has taken the keyboard.** The call is made only while the window's first responder is the window itself or the field's own editor, so a click into another field, the command bar or the page's own click is left alone.
- **The New Space form, the icon picker and Tab from the Space's name field** weren't measured. Phase 7 measures them first and gives them the same rule where the keyboard is left with the window.
- **It is in phase 7** by the owner's decision: that phase already settles where the keyboard goes for find. It needs no engine change, so its commits go in after the engine is built (D14).

- **Alternative: have the engine do it,** watching the window's first responder. The engine can't tell an edit that ended from a field that is about to take the keyboard; `ClairUI` can.

  **As built (phase 7): the fields D19 hadn't measured, and how the rule is kept.** Measured on `main` at `16ad4707` on 2026-12-08 in the test copy, with the probe, reading the page's `document.hasFocus()` and the app's focused accessibility element after a click in the page, on a Mac with keyboard navigation on:

  | Then | The keyboard is with |
  |---|---|
  | a tab's rename ended by Return or by Esc | the window |
  | a Space's rename ended by Return, by Esc, or by "Done" | the window |
  | Tab in the Space's name field | the window, with the field still open: no control in the window takes it |
  | a new folder's name ended by Return or by Esc | the window |
  | a click in the list's empty area while a tab's or a folder's name is edited | the field still: the list takes no keyboard, so the click doesn't end the edit (on the branch too) |
  | the Space's icon picker closed by Esc, or by a click in the list | the window |
  | the same picker closed by a click in the page | the page, by the click |
  | the New Space form cancelled by Esc, or by Cancel | the window |
  | the New Space form submitted | the command bar's field, which the new Space's new tab page opens |

  So the rule covers Tab from the Space's name field, which stays open, the icon picker's closing and the New Space form's cancelling too, and not the form's submitting. The controller keeps it in one place, `returnKeyboardToPage()`, which `endRenaming` (a tab's, a pinned tab's, a split's page's and a folder's `RenameField`), `endEditingSpaceHeader` (the Space's name by Return, "Done" and Esc, and the icon picker), `cancelNewSpace` and the Space's name field's Tab call. It notes which field in the sidebar the window's field editor is editing, if any (a field elsewhere, such as find's when Cancel is clicked in the New Space form, keeps the keyboard), waits a turn, for the field to leave the window and for a click that ended the edit to put the keyboard where it goes, and then calls `focusPage` only while the window itself, or the field editor still editing that same field, has the keyboard. The field editor is the window's one shared text view, so another field that took the keyboard, the command bar's included, is told apart by the editor's delegate.

## Risks / Trade-offs

- **About 2,250 lines of tuned views are rewritten, and any can come out a pixel or a state wrong** → D16's comparison runs for every phase, each phase is small enough to review and revert, and the owner checks by eye.
- **The runtime suite reads the accessibility tree** → D10's contract, the tree compared in order, and each phase runs its classes locally before the merge queue runs them all.
- **Focus is stolen from the command bar once the 500 ms loop that kept retaking it is gone** → Phase 6 checks the five ways the bar opens by hand, and fixes the order of calls if one fails.
- **A flag left true after a popover's anchor goes away** disables every site-controls button → D12's unit tests for each way it can go.
- **macOS 15 is never run.** Control sizes differ there, and AppKit's observation tracking is opt-in → real controls in a stack view where sizes matter (D5), views that observe explicitly, and the plist key (D4).
- **Much of what the briefs say about `main`'s SwiftUI was read, not run** → D3: measure on `main` before rewriting, and match.
- **The accent may differ between SwiftUI and AppKit** → D9 measures it in phase 2, before any view that uses it.
- **Phase 7 holds a pull request for an engine build** → It changes only find's text and keyboard, and nothing waits on it but phase 8.
- **Phase 7 changes `showFindWithText:`, which phase 6's find view answers** → Phase 6 builds the view around one method for "show this text, and take the keyboard or don't", so phase 7 changes its callers and not the view.
- **A sub-agent drifts into another phase's work** → D2's rule, each group's "leaves alone" list, and one pull request per phase for the lead to read.
- **`compare.sh` takes over the pointer and keyboard and is slow** → Named groups of states per phase, and the base's captures reused within a session.

## Migration Plan

Nothing is stored or migrated. Each phase is one pull request, reverted by reverting it. Phase 7 is the only one with an engine build: build the engine for its branch before queueing it, after checking that `main` hasn't changed an engine input since the branch was cut.
