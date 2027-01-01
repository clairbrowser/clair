# The native window

Clair's browser windows are native, built by `ClairUI` in AppKit, with its dialogs, Settings and About in SwiftUI, while Chromium keeps the browser behind them: tabs, navigation, sessions, profiles, extensions and its own dialogs. This page describes how the two halves meet, where things are, the rules for layout and text in `ClairUI`, and how to add a hook when a Chromium surface misbehaves in the native window. [ADR 002](adrs/002-how-clairs-interface-integrates-with-chromium.md) records why they are joined this way.

## Architecture

```
Chromium (engine)                                   ClairUI (Swift)
──────────────────────────────────────────          ─────────────────────────────
Browser ── BrowserWindow ─▶ ClairBrowserWindow       BrowserWindowController
                              │  owns                  │  NSWindowController, ClairWindow
                              ▼                        │
                           ClairNativeWindow (NSWindow) ◀── styled and filled by ClairUI
                              │  (its delegate stays the engine's)
                           ClairChromiumBrowser ──── ClairBrowser ────▶ (calls in)
                              (Objective-C bridge)  ◀── ClairWindow ──── (pushes out)
```

The window's content is a tree of view controllers, which `BrowserWindowController` sets as the window's `contentViewController`:

```
BrowserRootViewController            the window's material, then:
├─ BrowserSplitViewController        NSSplitViewController: the sidebar's item and the page's
│  ├─ SidebarHostViewController      the sidebar's item, which holds
│  │  └─ SidebarViewController       the sidebar while it's docked
│  └─ PageAreaViewController         the page's item: PageAreaView, and over the panes
│     │                              the Peeks, the drop zone, the strip and the
│     │                              loading indicator
│     └─ PanesViewController         NSSplitViewController: the page, or a split's panes
│        └─ PaneViewController ×2    a pane's card, PageCardView
├─ RevealedSidebarPanel              the hidden sidebar, revealed over the page
└─ WindowOverlaysView                find, the link status, the notice, the command
                                     bar and its scrim, pinned to the root's layout
                                     guides, and a download's glyph in flight
```

- **Chromium keeps the browser.** `ClairBrowserWindow` implements Chromium's `BrowserWindow` for normal browsers. Each of its methods is forwarded to `ClairUI`, answered from the `NSWindow`, handled by a helper in the overlay, or belongs to a feature the native window doesn't have, in which case it does nothing and logs once ("Clair: … isn't available in the native window").
- **Every normal window is native while `ClairUI` runs.** `browser_window_factory.cc` asks `clair::CreateNativeBrowserWindow` first. Pop-ups, app windows, Picture-in-Picture, undocked DevTools, the profile picker and the task manager stay Chromium's. Without `ClairUI.framework` (the bare engine that `engine.yml` smoke-tests) Chromium builds its own window. With the framework present but failing to load, Clair shows an alert and quits.
- **The contract is `native/ClairHost.h`.** `ClairHost` is what Chromium does for the whole app, `ClairBrowser` is its side of one window, and `ClairWindow` is `ClairUI`'s side of it. The header's opening comment states the contract's rules: how changes are pushed, what crosses as snapshots, and how a window closes and is activated. The header is an engine input: changing it changes the engine key and needs an engine build.
- **Every page is a tab in a real `Browser`.** A Peek is a tab directly after its parent in the tab strip, and a tab that another window of the profile took is still in a `Browser`. A `WebContents` outside a tab strip isn't an option: Chromium calls `tabs::TabInterface::GetFromContents` throughout, which `CHECK`s, so tab-modal dialogs, permission prompts and more would crash. A hidden second `Browser` isn't one either: its bubbles, dialogs and DevTools attach to the wrong window.
- **A window with no tab has a hidden one.** Chromium closes a `Browser` whose tab strip is empty, and takes its active page to be there throughout. So a window that shows no tab, or a still of a tab another window took, has a *placeholder* active: a new tab page marked before it joins the strip (`ClairSpaceTabs::MarkPlaceholder`), which is in no Space, has no row and isn't saved. `ClairUI` never hears of it: `activeTabID` is `ClairTabIDNone`. `ClairBrowserWindow::ShowNoTab` is the one way into the state, and once a tab becomes active every placeholder in the strip closes, whichever path made it. The first page Chromium gives a window it opens becomes its placeholder (`clair::NewTabIndex`). One that something else navigates, such as an extension or a bookmark, becomes an ordinary tab. A command that acts on the active tab reaches the placeholder unless it's on the list in `clair_native_window.mm` (`ActsOnShownTab`): add a new one there.
- **A split is Chromium's** (`TabStripModel`'s `SplitTabCollection`), so Chromium saves, restores and moves it. It holds two panes because `AddToNewSplit` `CHECK`s for two tabs and a split keeps one ratio. Chromium ends a split when a tab is moved or inserted between its two tabs, which is why a pane's Peek sits after the whole split. Going past two panes means patching `SplitTabCollection` and its session commands, or keeping a table of Clair's own as the Peeks have, with saving, tab restore and moves between windows then Clair's to write. `ClairUI` is ready for it: its panes are a list, and the contract names a pane by its tab, not its side.
- **A window is a group of browsers.** A Chromium `Browser` has one profile, one window and one tab strip. So what the user sees as one window is a `ClairWindowGroup`: at most one `Browser` for each profile, its members, one shown and the others ordered out, swapped in place when the Space's profile differs. Several browsers in one `NSWindow` would break `chrome::FindBrowserWithWindow`, command dispatch and window ownership throughout the overlay, and one `Browser` for each Space would swap windows on every switch and couldn't be empty. In macOS full screen the incoming member covers the full-screen one as a child window: a second full-screen window would cost a 0.6 s transition between macOS Spaces.
- **Spaces and pins are Clair's own records,** in Chromium's Local State ([ADR 008](adrs/008-saved-sidebar-data-is-shaped-for-sync.md)). A Space isn't a Chromium tab group, which can't be empty and which extensions can edit. A pin isn't a Chromium tab, which would vanish with a failed or skipped session restore and cost a tab each. What the engine acts on is in Local State and not in `UserDefaults`, which is one store for the bundle ID whatever the data folder: Local State follows `--user-data-dir`, so a test copy's and the probe's profiles are their own. `UserDefaults` is for preferences only `ClairUI` reads.
- **What extensions see, and the user doesn't.** `chrome.windows` lists a window for each member of a group, hidden ones included. `chrome.tabs` lists a Peek as a tab, and `pinned: false` for every tab. It lists a window's placeholder as a "New Tab": closing it leaves the window as it was, and loading a page in it makes it a tab. An extension that creates a bookmark in the Bookmarks Bar gets `bookmarks.onMoved` straight after `onCreated`, as Clair moves it to Other Bookmarks. All accepted.

## Where things are

- **The engine's side** is new files in `engine/overlay/chrome/browser/clair/`, with the window's in `window/`, and patches in `engine/patches/clair/`. A feature keeps its state and rules there.
- **`ClairUI`'s side** is `native/ClairUI/`, with unit tests against a fake Chromium in `native/ClairUITests/` (`FakeBrowser.swift`, `FakeHost.swift`).
- **Runtime tests** on a packaged Clair are in `tests/runtime/ClairRuntimeTests/`.
- **What a feature must do** is in its spec in `openspec/specs/`. Why it is built as it is, is in the comments of its code and its patch's header, and in [the ADRs](adrs/README.md) for the decisions that are hard to change.

This page doesn't list each feature's files or walk through its code: read the code.

## AppKit and SwiftUI

The browser window is AppKit: the sidebar, the page's toolbar and headers, what shows over the page, the command bar and find, and the window's child panels and popovers. New code in the browser window is written in AppKit too. That is the only place AppKit is required: dialogs, the import flow, onboarding, Settings and About are SwiftUI, each in a window of its own, and a new window or dialog may be SwiftUI as well.

The window is laid out by Auto Layout through containers and kept up to date by AppKit's observation tracking; [ADR 005](adrs/005-how-the-browser-window-is-laid-out-and-kept-up-to-date.md) records why, and "Traps" below has the rules. The entries before it are a map of which class owns each part of the window. Each class's comments say how it works and why.

- **The window and the sidebar's pane.** `BrowserSplitViewController` is a split view of two items: the sidebar's, which owns the sidebar's width and its collapse, and the page's. `BrowserRootViewController` collapses and expands the sidebar's item as the model says and, while the sidebar is hidden, moves `SidebarViewController` into `RevealedSidebarPanel` when `SidebarRevealController` reveals it. `RevealedSidebarEdge`, a grip across the panel's trailing edge, resizes the sidebar there as the split view's divider does docked: both go through `BrowserSplitViewController.placement(forDividerAt:chosen:limits:splitWidth:pageMinimum:)`, and the reveal is held while it's dragged (`SidebarRevealController.isHeld`). `BrowserWindowModel.sidebarHold` says what else keeps a hidden sidebar out: a popover of its own, the New Space form or the icon picker, or a window with no tab. The window controls follow the sidebar wherever it is (`SidebarViewController.placeWindowControls()`), but in full screen, where AppKit has them in the title bar it reveals, which `TitleBarFillView` makes opaque over a page in full screen. The chosen width, `model.sidebar.width`, is a constraint at `.sidebarWidth`, below the page's minimum and the window's size. What may give way in the sidebar does so below that priority, and in the page area below `.pageContent`, or it pushes the sidebar wider instead of giving way; `AutoLayout.swift` has the priorities in order.
- **The page area.** `PageAreaViewController`'s view, `PageAreaView`, lays out around `cardGuide`, where the cards go: `CardMargins` works out their margins, corners and shadow from where the sidebar ends. In it, `PanesViewController` is a split view of two `PaneViewController`s, each a card (`PageCardView`), the second collapsed while no split shows. Around and over the panes, the page area holds the drop zone for a tab dragged onto the page (`DropZoneView`), the Peek (`PeekView`, one per card), a `PaneHoverBand` over each pane's header, the strip over each pane's page that drags the window (`PageTopDragStrip`) and the loading indicator.
- **The sidebar.** `SidebarViewController`'s view, `SidebarRootView`, is one vertical `NSStackView`:

  | Section | View | Rules that need no view |
  | --- | --- | --- |
  | The top: the top row, the URL field, the pinned extensions | `SidebarTopView`: `TopRowView`, `URLFieldView`, `PinnedExtensionsView` | `PinnedExtensionsGrid` |
  | The favorites | `FavoritesView` | `FavoritesLayout` |
  | The pager: a Space's header and tab list, or the New Space form | `SpacePagerView`, `BlankWindowHeaderView` in a blank window | `SpaceSwipe` |
  | The media player's cards | `MediaPlayerStackView` of `MediaPlayerCardView`s | `MediaPlayers`, `MediaTabs`, `MediaPlayerState` |
  | The update banner's slot | `UpdateBannerView` | |
  | The footer, with the Space switcher | `SidebarFooterView`, `SpaceSwitcherView` | `SpacesLogic` |

  In a window too short for them all, the pager gives up its room first, then the favorites clip.
- **A swipe between Spaces.** `SidebarRootView` takes the gesture wherever on the sidebar it starts, and the pager follows it by `SpaceSwipe`'s rules, with the neighbouring Space's page drawn beside the window's own. As the fingers lift on another Space, the pager leaves a `SpaceSwipeEnd` in the model and asks the engine for the Space; `shownSpaceDidChange` puts it in the `SpaceSlide`, so the slide goes on from there, in the window of another profile too.
- **The downloads list.** `DownloadsListView` lies over the bottom of that column, above the footer, while the pointer is on the footer's downloads button or on the list: rows alone, with no panel. `DownloadsListHover` says when it opens and closes, from where the footer and the list say the pointer is, and `DownloadsListShade` clears what's behind it, with a mask over the pager and by fading, then hiding, the players and the banner. The list tells `HoverTracker` that it covers what's under it (`cover(_:)`), so no tab there hovers or shows its tooltip. The list, the button's mark for unseen downloads and its progress ring are the whole app's: `ClairDownloads` in the overlay follows every loaded profile, incognito and guest ones included, and sends every window the same snapshot. It also keeps a bookmark of each finished file, so that `-[ClairBrowser fileOfDownload:]` finds one that was moved, with the file's ID, since a bookmark leads first to whatever is at the old path, which may be a later download, and tells Chromium's download where it is before opening or showing it (`moved-download.patch`), so that Chromium's own code does. The bookmarks are in the profile's prefs, not in `ClairUI`'s `UserDefaults`: an incognito window's are never saved, and one goes as Chromium drops its download from the history, which `ClairUI` can't tell from a profile being unloaded. Asking looks at the disk, so ask as the answer is needed, never for each snapshot: `BrowserWindowModel` looks as the list opens, from the newest download until the rows are full, leaves out those whose file is gone, and looks again as a row is used. A row's menu, and its actions for VoiceOver, are `DownloadMenu`'s. A download the user cancelled is `cancelled`, and one that ended without its file in any other way is `interrupted`, whatever Chromium calls it: Chromium records one it found no place for, and one an extension cancelled, as the user's own cancel, so `cancelled-download-reason.patch` keeps the difference. Its row says why in Chromium's short words (`failureText`), or in `ClairUI`'s where those don't fit a row (`failure`).
- **The tab list.** An `NSTableView` (`TabListTableView`, with `TabListTable.Coordinator` as its data source, delegate and drag source) with one `TabListCell` subclass per kind of row: `TabCell`, `PinCell`, `FolderCell`, `SplitCell`, `NamedSplitCell`, and `BoundaryCell` for the divider with "New Tab". `TabList` works out the rows from the model, `TabListChange` how the table shows an update, `TabListPress` what a press does, `TabListDropPlace` where a drop lands and `TabListReveal` which row the list scrolls to.
  - A row that comes or goes joins or leaves the table at once, since the table's own animations show a new row only as they end and can't be added to one another. The coordinator then moves the rows' layers from where they were, with additive animations, and fades a picture of each row that went.
  - A cell reads what it shows of its tab from the tab's own observable, `TabRowState` (`BrowserWindowModel.rowState(of:)`), never from `model.tabs`, so a tab's change lays out its own row and no other.
  - A row with a title is placed by anchors, not a stack view, which made scrolling half again as slow (`TabListCells.swift`).
  - A unit test shows a split's row hovered with `SplitCell.showHover(_:)`: calling `box.onHover` alone leaves the row's tracker not hovered and its button hidden.
- **Rows selected together.** The `tab-selection` spec says what Cmd+click and Shift+click do. The table's own selection stays off. The selection is the window's, `BrowserWindowModel.selection`, a `TabSelection` of the rows picked; what's selected is derived from it (`selectedRows`), so a row that leaves the list leaves the selection with nothing telling it. Its rules are in types that need no window: `TabSelection` and `TabSelectionLogic` (picking, ranges, what a drag carries), `TabListPress.effect` (what a press does to the selection), `SelectionDrop.plan` (the calls a drop of several rows makes) and `PinsLogic.selectionMenu` (the menu). `BrowserWindowController+Selection.swift` runs them: the drop's plan in one turn, the menu's commands, the end of the selection when the active tab or the Space changes, and Cmd+W, which Chromium asks about through `-[ClairWindow closeSelection]`. Cmd+W is Chromium's `IDC_CLOSE_TAB`, which Chromium dispatches before AppKit's menus, so nothing in `ClairUI` could catch it. The selection is `ClairUI`'s own state because `TabStripModel`'s can't hold a pinned tab without a page or a folder, and Chromium acts on it; the table's would select on the press of a row that is then dragged.
- **Around and over the page.** `SharedTabBorderView` is the line around the card of a tab another page shares; `PageCardView` and `PeekView` each own one. `WindowOverlaysView` owns the link status, the notice popup, find, the command bar, a download's glyph in flight and the button it lands on over the page while the sidebar is hidden (`DownloadLandingView`), and places them by constraints to the root's layout guides: `pageAreaGuide`, where the cards go, and `focusedPaneGuide`, the focused pane's page below its header. Everything Clair says for a moment is a `Notice` in the one popup (`NoticeState`, `NoticePopupView`), a short confirmation such as "Copied Link" too, in a capsule instead of the card. `NoticeHolderView` has the popup's motion, hover, swipe and drag, whichever it holds. As a swipe sends the popup away, a monitor takes the rest of the gesture and its momentum, which AppKit would send to the page now under the pointer. The infobars and the crashed page are in the active page's `PageSurfaceView`, with the engine's page and DevTools.
- **Above the page.** The page toolbar, a split's pane headers and the Peek's toolbar are three `PageHeaderView`s, pinned across the top of a `PageCardView` or a `PeekView`. The developer bar is one of these too, showing `PageHeaderContent.developer`: a view of its own would copy how the groups leave controls out, and the card would swap views as a tab goes between sites. `PageHeaderPolicy` is the one rule for where the controls are, the sidebar's top row or a header, from the toolbar preference, the pane count, whether the page is in developer mode (`DeveloperModeModel`, one for the app) and whether the sidebar is hidden. The runtime suite and `tests/probe/sidebar-state.sh` turn developer mode off for their own servers' addresses before each launch (`ClairDeveloperModeOffSites`), so that their pages look as any website's. Each side of the host is one `HeaderStackView`, which leaves out the controls it has no room for, in the order the class's comment gives. When Chromium wants an anchor for a bubble, the window asks the header for its controls' frames (`controlFrames()`, which lays out first) rather than keeping frames the headers sent. The sidebar, the headers and the popovers ask the controller to act through one protocol, `WindowActions`. A header's background is its page's colour, from `PageColors`, the app's record of what was last read of each tab's page; `BrowserWindowController+PageColors.swift` reads it from the engine's preview of the page.
- **In child panels and popovers.** The tab switcher (`TabSwitcherPanel`), the tooltip (`TooltipWindow`, shown by `TooltipCenter`), a closed folder's popover (`FolderPopoverController`, `FolderPopoverPanel`) and the footer's plus menu (`PlusMenu.swift`) are child panels; the last two take the keyboard ("Input" below). The Site Control Center (`SiteControlCenter.swift`) and the protected media balloon (`ProtectedMediaView.swift`, [below](#protected-media)) are popovers, each made anew as it opens and shown by a `PopoverAnchorView`. They share the site-controls button's popover: `BrowserWindowModel.siteControlsPopover` says which of them shows, and `siteControlsPopoverPlace` from which button (`SiteControlsPopover.swift`). Its view controller sets `preferredContentSize` to the content's fitting size before the popover shows, and again, from a `ModelEffect`, as what it lists changes. The tip on the downloads button (`DownloadsTip.swift`) is TipKit's popover, which gives the keyboard straight back to what had it. `ExtensionPopupWindow` holds only the engine's page.
- **Over the window.** The command bar (`CommandBarPanelView`) and find (`FindBarView`). The developer bar's URL is edited over the bar, not in the command bar: `DeveloperAddressPanelView` covers the `PageHeaderView`, with the URL as a `DeveloperAddressField` where the header has it, and the command bar's rows (`SuggestionRowsView`) under it. It works on a `CommandBarModel` whose session is in the engine's `ClairCommandBarModeAddressBar`, which leaves out what Clair adds to Chromium's suggestions for the command bar. `BrowserWindowController.updateOverlays`, a `ModelEffect`, adds and removes each and gives it the keyboard. Each field is a plain `NSTextField` whose delegate takes the keys as the field editor's commands, after the input method has had its turn. Typing in one tab's find field clears every other tab's search: Chromium's `FindBarPlatformHelperMac` writes what is typed to the system's find pasteboard, whatever `HasGlobalFindPasteboard()` answers.
- **SwiftUI, outside the browser window** but for the downloads button's tip, whose text TipKit takes as SwiftUI's. `ClairDialog` and the dialogs built on it, the import flow, onboarding, Settings and its pages, and About. A SwiftUI view that shows an AppKit control does it through a thin `NSViewRepresentable` wrapper, as Manage Spaces' `SpaceIconField` and `ProfilePopup` do. No other file in `native/ClairUI/` imports SwiftUI; the unit tests may, to compare with it.
- **Shared pieces,** for any AppKit view in the window. "Traps" has the rules for using them.
  - *Adding views* (`AutoLayout.swift`): `addSubview(constrained:)` adds a subview to be placed by constraints; `orderSubviews(_:)` reorders subviews without taking any out, which would drop its constraints.
  - *Text:* `NSTextField.label(_:font:color:isElement:takesClicks:)`, a label that truncates before the controls beside it give way (inside a row that takes its own presses, as a tab's, pass `takesClicks: false`, so that VoiceOver and XCUITest find the row under it); `WrappingLabel`, text that wraps in the width it's given; `CapsuleLabelView`, a line of text in a capsule; `KeyCapView`, a shortcut's key.
  - *Symbols and icons:* `NSImageView.symbol(_:size:weight:color:isElement:)`, an SF Symbol at its own size; `SymbolDrawing`, one in one colour, centred on whole pixels, for what a view draws itself; `VibrantSymbolView`, one drawn with a popover's vibrancy; `PageIconView`, a page's favicon, its spinner, or the globe or blank square of a page without one; `BlankPageIcon`, that square in each place's look, for what a view or a drag draws itself and for a menu's item; `NotSecureMark`, the red lock of a page without HTTPS.
  - *Priorities* (`AutoLayout.swift`), highest first: `.control` (760), a control's resistance to being squeezed; `.sidebarWidth` (400), the sidebar's chosen width; `.pageContent` (300), what may give way in the page area; `.overlayFit` (200), an overlay's hold on its room, below the panes' holding priority (250); `.overlayText` (190), what an overlay cuts short.
  - *Stack views:* `NSStackView.hugsItsViewsAcross()` and `holds(_:)`.
  - *Controls:* `IconButton`, an `NSButton` with Clair's hover fill, press, tooltip and dimming, or with `makeMenu` a pull-down; `PopoverButton`, the raised button of Arc's Site Control Center for any popover, a tile with a symbol, or as wide as its row with a title and maybe a symbol before it; `TitledElementView`, an element of the sidebar that hovers and says its title in full in a tooltip; `HoverTracker`, the pointer coming over a view and leaving it; `TooltipCenter`; `MenuBuilder`; `ElementView`, a view VoiceOver reads; `PopoverAnchorView`, an invisible view over a button that shows a transient popover while the model wants it, and tells the model once when it closes. The popover has the system's animation, or none with Reduce Motion.
  - *The model:* `ModelEffect`, and the checks `LayoutCheck` and `ObservationCheck`.
  - *Colors, sizes and motion:* `Fills.swift` and `OverlayStyle` (colors), `Metrics` (the sizes that are Clair's design), `NSColor.mix(with:by:)` (a mix in Oklab with premultiplied alpha), and `SpringValue` with `SpringCurve` (a damped spring stepped a frame at a time). `SplitRatioAnimator` steps the panes' divider along a timing curve in the same way, since an animation group doesn't move it.
- **Traps.** The rules for code in the browser window; [ADR 005](adrs/005-how-the-browser-window-is-laid-out-and-kept-up-to-date.md) has why.
  - *Layout: containers and constraints.*
    - A row or a column is an `NSStackView`, and a table of aligned cells an `NSGridView`. Write constraints only for what a container can't say (an overlap, a centre, a ratio), with layout anchors, turned on together with `NSLayoutConstraint.activate`.
    - Add a constrained view with `addSubview(constrained:)`, or a stack view's `addArrangedSubview` or `addView(_:in:)`, which turn its autoresizing mask off.
    - Make constraints once, in the initializer or `loadView`, and change their constants, priorities and `isActive` afterwards; never rebuild them on an update. Update a view in place too, so a press on it outlasts the update.
    - A table's cells are the exception (`TabListTable`). The table takes a row's views out of the window and puts them back as the list scrolls, which moves every constraint they hold. So a row of a long list is placed by anchors, with views made only when the row needs them, and its layout looks up a string in the catalog only when what it words changed (a tooltip only on hover).
    - An overlay over the page or the window relates to the page's guides only by its place and by a room it holds to at `.overlayFit`, with what it cuts short below that. A required constraint between an overlay's content and a pane would move the divider, and one with the window would hold the window open.
  - *Layout: sizes and priorities.*
    - A view's size is its intrinsic content size, which it invalidates when its content changes. Nothing reads `fittingSize` to size a view, and no new view has a size function; only a panel's or a popover's window is sized from its content's fitting size.
    - Spacing is the system's where it has one; a number in `Metrics` is Clair's design.
    - Say what gives way by priority: a label has a low compression resistance and truncates; a control resists at `.control`. `NSStackView` holds its edge insets at `defaultHigh`, not required, so a control at `defaultHigh` ties with them and is ambiguous in a stack too narrow for it.
    - No required constraint may fail at the window's minimum size, 500 × 300, or at the narrowest sidebar, 164 pt.
    - `NSViewController` takes a constant width or height off its own view once it has a `preferredContentSize`, and puts its own there at 501, which a label's hugging or resistance beats. Hold a popover's width on a view inside.
    - A row that may be longer than its container, as the footer with more Spaces than fit or the URL field with every indicator, pins its start as required and its end below `.sidebarWidth`, so only the end gives way. Anything else in the sidebar that may give way (a label, a tile, hide-sidebar's place) does so below it too, or it widens the sidebar.
    - Auto Layout weighs each constraint it can't hold by its priority and by how far it misses, so two priorities close together don't decide what gives way when one would miss by more points than the other. Keep such steps far apart, as the page headers do.
    - A text field's alignment rectangle, which anchors and stacks place, is its text's, 2 pt in from its frame at each side.
  - *Layout: stack views.*
    - A stack view holds its views' alignment across its direction (a row's centres) at 260 and sets nothing on its own size that way, so a row whose height nothing else sets is ambiguous: call `hugsItsViewsAcross()`, and `holds(_:)` for each view.
    - A vertical stack's `.width` alignment isn't one AppKit documents: it holds its views' edges at 250 and 260 only. Align a column at `.leading` and make each view as wide as the column, which a stack keeps across hiding the view.
    - A stack view that leaves out views it has no room for (a clipping resistance below required, visibility priorities) takes one back only when its own frame has room for it, so give the room to the stack, not to a neighbour that would take it first. Change its views and priorities in `updateConstraints()`, not in `layout()`, where a stack can be left holding views it hasn't placed.
    - An empty stack view keeps its edge insets as its least width.
    - A stack view's default distribution, `.gravityAreas`, spaces its views with `>=` constraints, which `expectSoundLayout` reports as ambiguous: set `distribution = .fill`.
  - *Frames that stay.* Don't set a subview's frame by hand, with three exceptions: a view the engine made, a layer or a drawing inside a view's own bounds (in `layout()` or `draw(_:)`), and an animation's transform. `cd native/ClairUI && grep -nE 'override func layout\(\)|(\.|^ *)frame = |setFrameSize|needsLayout = true' $(grep -L 'import SwiftUI' $(find . -name '*.swift'))` lists every candidate. A new hit is one of these kinds, or it's frame code to convert:
    - *The engine's views.* `PageSurfaceView` places the page and DevTools in `layout()`, in the room its constraints leave; `ExtensionPopupWindow` fills its content with the extension's page.
    - *A layer or a drawing in the view's own bounds,* placed in `layout()`, with the `setFrameSize` or `needsLayout = true` that places it again after a resize, a new backing or a new state. Most hits are this kind, as `CapsuleLabelView`'s capsule and `PageCardView`'s shadow.
    - *An animation's own views,* made for the animation alone: the closing Peek's card and wash (`PageCardView`) and the pictures of the rows that slide away as a folder closes or fade as their tabs close (`TabListSlideOverlay`). A download's glyph in flight (`DownloadFlightView`) is pinned by constraints and moves by its layer's animated transform.
    - *No frame at all.* A `layout()` that reads the model, or chooses from its width before its views are laid out, as a grid's count; a `needsLayout = true` that asks for that pass when what it reads isn't something AppKit tracks, as a row given another tab; and a `setFrameSize` that moves a tracking area (the update banner's `HoverRegion`).
    - *A window's own frame* (a panel's, a popover's or the extension popup's place on the screen) is the window's, not a view's layout.
  - *Observation.*
    - A view reads the model where AppKit tracks it: `layout()` for what it sets on its subviews and layers, `updateConstraints()` for what changes its constraints, and `updateLayer()` or `draw(_:)` for what it draws. A view controller reads it in `viewWillLayout()` and `updateViewConstraints()`. AppKit runs the method again when a value it read changes, with nothing else telling the view (`ObservationTrackingTests` shows it for all six).
    - Setting a label's text or a view's hidden state in `layout()` before `super.layout()` is fine: it invalidates the layout for a second pass.
    - Read narrowly, one tab rather than every tab, or the view lays out for every change of what it read.
    - What isn't drawing or layout (showing a popover, giving a field the keyboard, starting an animation, collapsing a split view's item, telling the engine) goes in a `ModelEffect`, never in those methods.
    - A press that shows a panel may show it from its event handler, as the plus button does (`WindowActions.plusMenuPress(_:on:)`): an effect runs a turn later, inside the button's own tracking of the pointer, and an event handler isn't a layout pass.
    - Don't add a view to the window in `updateConstraints()` when it lays itself out as it joins, as a Space's page with its table does: it joins inside AppKit's constraints pass, and AppKit aborts (`_enumeratingSubviewsCount`). Swap such views from a `ModelEffect`, as `SpacePagerView` does.
    - On macOS 15 the tracking rests on `NSObservationTrackingEnabled`, which `package.sh` writes into Clair's Info.plist and `verify-app.sh` checks. `ObservationCheck` logs an error with the macOS version at launch when it doesn't work.
  - *Checks.*
    - Each view gets a unit test that calls `expectSoundLayout(of:sizes:)` at its smallest and largest sizes, which fails on an ambiguous view and on a conflict AppKit logs, and an observation test that changes what it shows in the model and finds it shown after a layout pass.
    - A suite that calls `expectSoundLayout` takes the `.readsTheLayoutLogAfterEachTest` trait: reading the process's log takes over a second, and with the trait it's read once, after the test's body and off the main thread, so a conflict fails the test at its end.
    - Run a suite with `xcodebuild -project native/ClairUI.xcodeproj -scheme ClairUI -destination "platform=macOS,arch=arm64" test -only-testing:ClairUITests/SidebarFooterTests`, for example.
    - With `CLAIR_LAYOUT_CHECK` in its environment, Clair logs an error for each view it finds ambiguous twice, a tenth of a second apart, in a browser window or its child windows (`LayoutCheck`). `tests/probe/launch-clair.sh` and the runtime suite set it, and `/usr/bin/log show --last 10m --predicate 'process == "Clair" AND eventMessage BEGINSWITH "Layout check:"'` shows what it found.
    - `tests/runtime/run.sh` fails a run whose Clair logged that error or one of AppKit's layout errors, such as "Unable to simultaneously satisfy constraints", and writes them to `logs/layout.log`. It also fails when it can't read the log, or when the log doesn't show "The layout check is on", since an empty read proves nothing.
    - `tests/probe/resize-walk.sh` resizes the window through its sizes in each of its states and fails on the same faults, or on an element past the window's edge. `tests/probe/compare.sh --group <group>` reports what moved and fails only when an element's identifier, label, value, role or order changed.
  - *Colors.* Resolve a layer's color inside `effectiveAppearance.performAsCurrentDrawingAppearance`, and again in `viewDidChangeEffectiveAppearance`, never against `NSApp.effectiveAppearance`: an incognito window is dark whatever the system is. Fade a fill from the same white or black at alpha 0, not from `.clear`, or Dark Mode's fade passes through grey.
  - *A page header's appearance* is its page's colour's, light or dark, not its window's, which is what gives its controls their colours. What opens from one would take it too, so a menu is told `followWindow(of:)`, and `PopoverAnchorView` gives its popover the window's.
  - *Animation.*
    - AppKit owns a view-backed layer's `anchorPoint`, `position` and `transform`: to scale about a point, add an explicit animation whose transforms carry the translation.
    - A standalone sublayer animates any change by itself, so change it in `layout()` or on an appearance change inside `CATransaction.setDisableActions(true)`.
    - End something with a timer, not an animation's completion, which a window out of sight may never reach.
    - An animator sets its value at its next frame, even in a group of no duration: set the value itself too where the layout that follows needs it.
    - A view an `NSStackView` detached is still its subview, so find it in `detachedViews`, not by its superview. Taken back in an animation group, it slides in from where the stack view left it; to fade it in where it belongs, remove its layer's `position` and `bounds` animations once the group's layout pass has run (`PageHeaderView.fade(to:paneIDs:)`).
  - *Input.*
    - In the title bar the window server drags the window from a press on anything but an enabled control, whatever its `mouseDownCanMoveWindow`: check a control there by pressing it right after the window opens.
    - Two ways to keep the title bar from moving the window don't work: setting `isMovable` when the press arrives, since the window server already has the old state, and answering false to `mouseDownCanMoveWindow` in a view whose `hitTest` returns nil, since AppKit asks the view under it.
    - A right click goes on to the next responder when a view's `menu(for:)` answers nil.
    - Chromium's page view hit-tests the window's content view again for every mouse event, and drops the event unless that finds the page (`shouldIgnoreMouseEvent:` in `render_widget_host_view_cocoa.mm`). So a view over the page answers `hitTest` with nil everywhere but what it draws, as `PeekControlsView` does for its discs: anywhere else it makes a dead area that neither the page nor Clair gets.
    - A page gets keys only while its view is the window's first responder. When a field leaves the window, AppKit makes the window itself first responder, and Clair's window has no focus manager to give the page its turn back, as Chrome's have. A view that took the keyboard and goes away calls `returnKeyboardToPage()`.
    - A child window that takes the keyboard leaves its parent not key. One that should leave the parent looking key, as the folder's popover and the plus menu, adopts `StandsForParentWhileKey`, and code that asks whether the window is key asks `isKeyForHover`. Both are panels of Clair's own because nothing simpler works: an `NSPopover` draws its arrow, corners and material by the system's rules and closes by them too, an `NSMenu` of views has no arrow or fade, and a view in the browser window can't reach past the sidebar over the engine's view. The folder's popover becomes key once it has grown, and a key monitor passes keys on meanwhile: taking the keyboard a turn after it shows lagged the screen, and with the browser window kept key the field drew no caret.
    - An `NSPopover` takes the keyboard within its browser window, which stays key, and as it closes gives it back to the view that had it. If that was a page's view and the tab went to another site meanwhile, Chromium has hidden it and the page that shows gets no keys. So the site-controls popover calls `returnKeyboardToPage()` as it starts to close (`PopoverAnchorView`'s `gone`): once the closing animation has ended is half a second too late for the next key.
    - AppKit doesn't move Tab between a popover's controls: it stays at the first. A popover whose content takes the keyboard itself, so that no focus ring shows as it opens, steps through them with `tabsThroughPopover(_:)` in its `keyDown(with:)`.
    - A scroll view takes every trackpad gesture over it, even one it can't scroll by. It passes the start and the moves of a sideways one up to a view that answers `wantsScrollEventsForSwipeTracking(on:)`, but never the end, so that view follows the rest with an event monitor (`SidebarRootView.followSwipe`). A gesture it does scroll by, it takes from the app's queue in a loop of its own.
    - Never set `stringValue` on a field being edited, which ends the edit, nor write to one that has marked text.
    - Give a view the keyboard a turn after the model changes, as `updateOverlays` does, not in the same turn as `activeTabDidChange`, after which the engine gives the page the keyboard.
  - *Keys.* The engine's window sends keys through Chromium's `CommandDispatcher`, in this order:
    1. A key-down with Command or Control is offered as a key equivalent first, and so is one with Option. A key with both Option and Command that nothing takes is offered twice, so a view's `performKeyEquivalent(with:)` answers the same both times.
    2. The window's delegate runs View › Hide Sidebar, a Space's number, Edit › Copy URL and Chromium's reserved commands (New Tab, New Window, New Incognito Window, Close Tab, Close Window, Reopen Closed Tab, next and previous tab, Quit) before any view. So Cmd+T and Cmd+W act while typing in any field.
    3. Every view in the window is asked, wherever the keyboard is. An override answers false for every key but its own, and while its field has marked text.
    4. The delegate hands a menu command to the main menu. Cmd+L, Cmd+F and Cmd+G run only after the views declined them.
    5. Otherwise the key goes to the first responder. For a text field that is the window's field editor, which runs it through the input method and then sends a command to the field's delegate (`control(_:textView:doCommandBy:)`), so handling keys there never cuts a composition short.
    6. An Esc nothing took reaches the window's `cancelOperation:`, which counts it toward the two that leave full screen, as `ClairBrowserWindow::HandleKeyboardEvent` does with one the page left unused.

    In page full screen the exclusive-access manager sees every key before step 5, and the page's view takes a key equivalent only while it is first responder.
  - *macOS versions.* The browser window's code uses no API that exists only on macOS 27 (`NSControl.Events`, a drag started from a gesture, `NSTextSelectionManager`), not behind an availability check either: nothing runs macOS 15, so a second path would be one nobody checks. Elsewhere in Clair such a check is fine.
  - *Accessibility.* The runtime suite finds elements by their `clair.*` identifiers and reads their labels, values and frames, and `tests/probe/compare.sh` compares the tree's identifiers, labels, values, roles and order, not its frames. A hidden view, or one inside a hidden view, leaves the tree. A label is an element of its own unless it's made with `isElement: false`, as one inside an element VoiceOver reads as a whole is. The window's headers are groups, not toolbars: the suite finds Settings' toolbar as the only one.
  - *Lifetimes.* Don't keep a `weak` reference to a window in a view helper: views still update while their window is being freed, and forming the reference then aborts Clair.

## Localization

Every piece of text `ClairUI` shows comes from one Xcode String Catalog, `native/ClairUI/Localizable.xcstrings`, with English as its source language. Chromium's own menus, pages and dialogs follow Chromium's translations. The specs [`localization`](../openspec/specs/localization/spec.md) and [`translation-sync`](../openspec/specs/translation-sync/spec.md) say what must hold.

- **A lookup.** The English text is the key, ClairUI's bundle is named, and a comment tells translators where the text shows and what each placeholder is:

  ```swift
  String(localized: "Close Tab", bundle: #bundle, comment: "Menu item of a tab in the sidebar. Closes that tab.")
  Text("Create Space", bundle: #bundle, comment: "Button of the form that makes a Space. Makes it.")
  ```

  - Without `bundle: #bundle` the lookup reads Chromium's app bundle, finds nothing and shows English forever.
  - Don't wrap a lookup in a helper function: the compiler then drops the comment.
  - SwiftUI controls whose literal initializers take no bundle (`Button("…")`, `Label`, `Toggle`, `TextField`, `Picker`, `.help`, `.accessibilityLabel`) take a looked-up `String` in place of the literal.
  - Constants stay `String`s (`static let title = String(localized: …)`), read once per launch: the language can't change while Clair runs.
  - Two other designs were rejected. Generated symbols (`String(localized: .closeTab)`) show the raw key for a missing translation, so every language would have to be complete in every pull request. Copying ClairUI's compiled tables into the app's `Resources`, so that the default bundle works, would make `package.sh` rename every language to Chromium's folder names, and unit tests would never see a translation.
  - A string used in several places with the same meaning is one entry. When the same English means something else, one use takes its own key with the English as its default: `String(localized: "Downloads button: New", defaultValue: "New", bundle: #bundle, comment: …)`.
  - Rewording a string's English makes it a new string. Every language's translation of the old wording is gone until it's translated again, in the catalog and in Crowdin: `crowdin.yml` leaves `update_option` unset on purpose, since keeping the old translations would ship a translation of the old sentence. Changing only the comment keeps them.
- **Sentences with counts and names.** A sentence is one lookup with its values interpolated, never joined from pieces: `"Delete your “\(name)” folder?"`, `"Deleting it closes its \(count) tabs."`. English's own plural forms go in the catalog as plural variations (Vary by Plural in Xcode's catalog editor), and a sentence with two counts varies by each through the catalog's substitutions, as `SpacesLogic.deletionMessage` does. Interpolated numbers are written in the region's format ("1,234"), and a list of phrases is joined with `ListFormatStyle`.
- **What isn't looked up.** Log messages, accessibility identifiers, `UserDefaults` keys, symbol names, URLs, the name "Clair" on its own, version numbers, and text from the user, a website, an extension or Chromium. Show these with `Text(verbatim:)` or a `String` variable in SwiftUI, and a plain `String` in AppKit. Those forms are for values and signs: Clair's own wording in a literal there fails the merge gate. A name Clair gives (a new Space's, a new folder's) is looked up when it's made, then stored like any name the user typed.
- **The engine's text.** Wording of Clair's that the engine shows or stores comes from the catalog too, through `ClairEngineText` in `ClairHost.h`. To add one, add a value to `ClairEngineText`, its lookup in `ClairUIMain.text(for:name:)`, and its English in `clair::EngineText`, which the engine falls back to when `ClairUI` can't answer. The contract changes, so it needs an engine build. Only the alert shown when `ClairUI` can't load stays English: the catalog didn't load either.
- **Chromium's menus by tag, not title.** Chromium's menu titles are in its language, so find its menus and items by their command tags (`IDC_VIEW_MENU`, `IDC_ABOUT`) or through AppKit (`NSApp.helpMenu`). Never compare a menu item's title with English. An item of Clair's that the engine has to find gets a tag of its own in `ClairHost.h`, as `kClairHideSidebarTag` does.
- **Which language shows.** Foundation gives `ClairUI` the main bundle's language when the catalog has it, and English otherwise, never a second choice: Chromium runs in that same language.
- **The merge gate.** `scripts/check-localization.sh --derived-data <dir>` runs after the merge gate builds `ClairUI`. It checks that every lookup names the bundle, that no plain literal holds Clair's wording, that the catalog lists exactly the strings the build extracted, each with a comment, and that it holds only the languages in `"supported"` (its header has each check). A missing translation fails nothing. It can't see a sentence joined from pieces, a menu item found by its title, or a plain `String` constant shown without a lookup. In a translation pull request it doesn't check a format specifier a translator got wrong (`%@` dropped, `%lld` turned into `%d`) or the catalog's top-level fields: read the diff.
  - After adding, changing or removing a string, sync the catalog: build `ClairUI` in Xcode, or run `scripts/check-localization.sh --derived-data <dir> --write` after an `xcodebuild` with that `-derivedDataPath`.
  - Use a derived data folder only this checkout builds into, since a deleted source file's `.stringsdata` stays behind.
  - Sync joins the comments of a key used in several places, one per line.
  - The catalog is one JSON file, so two pull requests that both add strings conflict in it. Keep both sides' entries, with their comments and plural variations, then sync to drop what neither side's source uses. Taking one side alone loses what the other wrote only in the catalog, such as English's plural forms, which the sync can't bring back.
- **Tests run in English.** `ClairUI.xcscheme`'s test action sets English and the United States region. The runtime suite and `tests/probe/launch-clair.sh` write `AppleLanguages (en)` and `AppleLocale en_US` into Clair's preferences before each launch; the probe takes `--language <id>[,<id>]…` for another. They aren't launch arguments, because Chromium opens `(en)` and `en_US` as tabs.
- **Translations.** Translators work in the Crowdin project [Clair Browser](https://crowdin.com/project/clairbrowser), in all of its languages ([ADR 004](adrs/004-how-clairs-interface-gets-its-translations.md) has why). Translations are made there, never by editing the catalog.
  - `.github/workflows/crowdin.yml` uploads the catalog's English and brings back the languages in `crowdin.yml`'s `export_languages`, after a push to `main` that changes the catalog, daily, and by hand (`gh workflow run crowdin.yml`).
  - They come back as one pull request from the branch `l10n_crowdin`, rebuilt by each run. Don't push to it. It merges like any other pull request, with no Changie fragment.
  - Setting up the project and the workflow's credentials: [Crowdin](setup.md#crowdin) in `docs/setup.md`.
  - `export_languages` takes Crowdin's language ids, while the catalog and `"supported"` take Xcode's. Clair ships English and:

  | Language | Crowdin id | Xcode id |
  |---|---|---|
  | French | `fr` | `fr` |
  | Spanish | `es-ES` | `es` |
  | German | `de` | `de` |
  | Italian | `it` | `it` |
  | Japanese | `ja` | `ja` |
  | Korean | `ko` | `ko` |
  | Dutch | `nl` | `nl` |
  | Polish | `pl` | `pl` |
  | Russian | `ru` | `ru` |
  | Chinese Simplified | `zh-CN` | `zh-Hans` |
  | Chinese Traditional | `zh-TW` | `zh-Hant` |
  | Brazilian Portuguese | `pt-BR` | `pt-BR` |
  | Turkish | `tr` | `tr` |
  | Vietnamese | `vi` | `vi` |
  | Indonesian | `id` | `id` |
  | Ukrainian | `uk` | `uk` |

- **Shipping a language.** Xcode compiles every language the catalog holds, so a language ships only once it's added, in one pull request with no source changes:
  1. Add its Crowdin id to `export_languages` in `crowdin.yml` and its Xcode id to `"supported"` under `"localizations"` in `native/ClairUI.xcodeproj/project.xcproj`.
  2. Run `crowdin download -l <Crowdin id>` to bring in its translations (after `crowdin login`; see "Development tools" in `docs/building.md`).
  3. Build `ClairUI`, so the catalog check passes.
  4. Run the doubled-strings pass, and check the app under `tests/probe/launch-clair.sh --language <Xcode id>`.
  5. Add a Changie fragment (New) saying Clair's interface is available in that language.

  To take a language off, remove it from both lists and its entries from the catalog in one pull request, with a Changed fragment. Right-to-left languages aren't supported.
- **Translations made outside Crowdin.** Translations that arrive another way, such as a catalog a translator filled in Xcode, go into Crowdin first and reach `main` only through the translation pull request, never through a commit of the catalog.
  1. Start in a checkout of `main` whose catalog is clean (`git status native/ClairUI/Localizable.xcstrings`), or in a fresh worktree: the last step discards every change to it.
  2. Put the translations in `native/ClairUI/Localizable.xcstrings`, keeping its English as it is on `main`.
  3. For each language they cover, run `crowdin upload translations -l <Crowdin id> --import-eq-suggestions` (after `crowdin login`; add `--dryrun` first to see what it would import). It imports the catalog's translations in that language, unapproved unless `--auto-approve-imported` is given, and leaves Crowdin's English untouched.
  4. Discard the local changes: `git restore native/ClairUI/Localizable.xcstrings`.

  The catalog has to hold every translation the language already has on `main`, not only the new ones: with `--import-eq-suggestions`, Crowdin takes a string without an entry as its English, which then covers the string's translation. Importing again doesn't undo it, since Crowdin skips a translation it already has: each English one has to be deleted in Crowdin.

  Without `--import-eq-suggestions` Crowdin skips every translation that reads the same as its English, such as "OK", and a string with substitutions whose own format stays `%1$@, %2$#@tabs@` then comes back with an empty format.
- **The doubled-strings pass.** `tests/probe/launch-clair.sh --double-strings` launches the test copy with `NSDoubleLocalizedStrings`, which shows every string that goes through a lookup twice ("Close Tab Close Tab") and leaves text that bypasses the catalog single. Walk every surface: the sidebar and its menus, the menu bar, the toolbar, the command bar, Settings, each dialog and prompt, the import flow, the update prompts and About.
  - Clair's text shown once is a missing lookup. Other text that stays single is Chromium's, macOS's, a name or a page's.
  - Anything that clips at double length clips in a longer language.
  - A plural string reads as its format (`#@value@ %#@value@`, or find's "lld of lld 1 of 1"). That is Foundation doubling the format, not a missing lookup.

  Known at double length, so not new findings:
  - Long Space names in Manage Spaces' list truncate, at a fixed size taken from Arc or Dia and left until a language needs it wider.
  - At the narrowest sidebar, 164 pt, an ellipsis cuts short the New Space form's title, button, "Profile" label and placeholder, the update banner's lines ("New Clair Version Available" in English too) and the tab rows' titles.

## Onboarding

What onboarding shows, and when, is in [`openspec/specs/onboarding/spec.md`](../openspec/specs/onboarding/spec.md). The engine's side is `engine/overlay/chrome/browser/clair/clair_onboarding.{h,mm}`, called from `engine/patches/clair/onboarding.patch`: it holds each launch and refuses every browser until Get Started (`-[ClairHost finishOnboarding]`), then runs the held launches again. `ClairUI`'s side is `native/ClairUI/Onboarding/`: `OnboardingModel` has the four screens (the welcome, the import, privacy, the location bar), and `OnboardingButtons` each one's row. The last two are the settings themselves, so what they choose holds even if the user quits before Get Started.

- **Ask before creating a browser.** While onboarding shows, `GetBrowserWindowCreationStatusForProfile` refuses every browser. Chromium code that creates one without asking first can crash on the refusal, so a new caller checks the status and does nothing when it's refused. `Browser::Create` and `CreateBrowserWindow` `CHECK` that the status is `kOk`. On each engine update, look for new callers that create a browser without asking. The ones known, and where each is stopped: session restore (the hold in `StartupBrowserCreator::LaunchBrowser`), `ClairWindowGroup::OpenInSpace` and `EnsureMember` (they ask first), `DoOpenBookmark` and `TabRestorer::RestoreByID` (patched to ask), and a Dock click (`HandleReopenForOnboarding`). Left alone, because nothing reaches them with no window open: `ExtensionInstallUIDesktop::OnInstallSuccess`, a `.crx` download with no page, `BackgroundModeManager`'s status icon menu, `ShowSingletonTab(Profile*)` and `BrowserCloseManager`'s downloads page.
- **The refusal is the safety net.** What the user meets is `ClairUI`'s disabled menu items, which alone would leave the Dock menu, AppleScript and Help's links. A hidden browser window behind onboarding was rejected: Chromium shows and activates windows from many places, so "exists but must not show" can't be held at one point.
- **The state is in Local State.** `UserDefaults` is outside the data folder, so a throwaway `--user-data-dir` would share it with the user's own Clair, and the engine, which holds the windows back, couldn't read it. `IsChromeFirstRun()` alone is true only once, so it couldn't bring onboarding back after a quit.
- **The first profile is renamed, not replaced.** Chromium makes and loads its first profile before any of Clair's code can decide, and the Space store always has a Space. The renamed profile keeps the directory `Default`, which nothing shows.
- **Running it by hand.** `tests/probe/launch-clair.sh --first-run` shows it, and `--keep-profile` alone shows it again until Get Started ([the probe's README](../tests/probe/README.md)).

## Importing from another browser

What the import brings over is in [`openspec/specs/browser-import/spec.md`](../openspec/specs/browser-import/spec.md), and what it leaves out on purpose in [Product decisions](product.md#left-out). Each source's files are read in `native/ClairUI/Import/`, and the engine writes the neutral plan they make (`clair_importer.{h,mm}`). The exceptions are a Chromium-based browser's last session, history and favicons, which `ClairUI` copies and the engine reads (`ReadChromeSession`, `ReadChromiumHistory`, `ReadFavicons`). Chromium's own importer was rejected: every source would need patches to its enums and its utility process, and a parsing test would need an engine build.

- **Adding a Chromium-based browser** (Brave, Edge, Vivaldi) is a descriptor, an icon and a fixture.
- **When a reader stops working,** fix it in `native/ClairUI/Import/`, with no engine build, and update its fixture; one of the engine's three needs an engine build. The formats were read from Arc 1.170 (its link rules from 1.174.3), Dia 1.58.2 and Safari 26 in November 2026; Chrome's come from Chromium's own code. Dia changed its database and its key scheme once already, in 1.55.
- **Chrome's tabs will stop importing.** Chrome's `EncryptSessionStorage` feature writes both `Sessions` and `Sessions_Encrypted` today and still reads the clear one. A later stage writes only the encrypted folder, whose key is the "Chrome Safe Storage" keychain item, and reading it means asking for that item, as the Dia import does. Bookmarks, history and extensions still import.
- **Only an open panel counts as consent.** macOS protects some apps' data from other apps: a plain read of Chrome's folder is refused with a "Data Access Blocked" notification, even for a notarized build and with `NSAppDataUsageDescription`. The user's choice in an open panel on that folder is what macOS takes as consent, so nothing in a protected folder is read before the panel. A source's descriptor says whether it is protected.
- **A repeat import in another language doesn't find the first.** The engine merges a repeat import into the profile and Space of the same name, and the names given to what a source left unnamed ("Imported", "Folder", "Space") are in the language shown.

## Exporting and importing Clair's data

What an export holds is in [`openspec/specs/data-export/spec.md`](../openspec/specs/data-export/spec.md), and why its file is as it is in [ADR 010](adrs/010-clairs-export-has-a-format-of-its-own.md). The engine gathers the data into a snapshot (`clair_exporter.{h,mm}`, `-makeExportSnapshotOfProfiles:…`), and `native/ClairUI/Export/` writes the file. `ClairExportSource` reads it back into an import plan, so the import's writer is the same for every source.

- **`ClairUI` can't read Clair's own files instead,** as it reads Arc's: Chromium holds an exclusive lock on its history and favicon databases while it runs, and Local State and the session files lag behind the screen.
- **A profile whose tabs haven't come back yet** gets a member in the frontmost window first, and the export waits for its session restore. Otherwise its Today tabs would be missing with nothing to say so. That needs a regular window, so with incognito windows alone the export opens one.
- **An export that gets no further for a minute fails,** and names what it was reading. It isn't only a precaution: when a profile's history database can't be opened, Chromium never answers the task that reads it. Chromium first shows an alert of its own about a damaged profile, and the time stands still while that's open.
- **What failed in an import** is listed at its end. Each skip the engine or a reader reports has a reason, a kind of item and a profile, and `ImportSkipReason.isFailure` says which reasons are failures. A new reader reports what it can't read, rather than returning nothing.
- **Adding a setting:** give it a field in `ClairSettings`, read and set in `ClairSettingsStore`, or name its key as left out in `ClairSettingsTests`, which fails until one is done. A field is optional, and its name is the file's own.
- **Adding a kind of item:** an optional field in `ClairExport`, the snapshot and the plan. The engine's half needs an engine build.
- **Never edit a `Clair Export <version>` fixture.** Users have files like it. A new version of the format gets a new one.
- **What merges.** An import matches by name and address, so two Spaces of one name in a profile, two profiles of one name, two folders of one name in one place, and an address listed twice in one Space each come back as one.
- **The file may come from someone else.** `ClairExportFile` reads only the files an export has and follows no link, and what they say goes through every plan's checks.

## The sidebar's records

Backups and sync both read the sidebar as one record for each item, and write it back the same way: a Space, a folder, a split, a pinned tab or favorite, a Today tab, a profile's name. `-[ClairHost sidebarRecords]` in `ClairHost.h` has their form, and `clair_sidebar_records.{h,mm}` makes and applies them.

- **A Today tab's ID and sort key are session tags,** since it has no record of its own. They're given when the records are first read. A tab keeps its ID as it's pinned, unpinned, moved to another profile or brought back, so other Macs see one item change and not two.
- **A removal is noted where it happens.** The stores compare what they save with what they saved last, and a Today tab's is noted as its tab closes, unless its window closes with it or Clair quits. Code that takes an item away for another reason has to go through `-applySidebarChanges:`, or it's removed on every Mac.
- **"unread" isn't "empty".** A profile's Today tabs are known only while it has a window and its session is restored. Code that reads the records has to leave those Spaces' tabs as it knew them.

### Backups

What a backup holds and when it's made is in [`openspec/specs/sidebar-backup/spec.md`](../openspec/specs/sidebar-backup/spec.md). `native/ClairUI/Backup/` has it all. The files are in `Sidebar Backups` in the data folder, as JSON.

### iCloud sync

What syncs is in [`openspec/specs/icloud-sync/spec.md`](../openspec/specs/icloud-sync/spec.md), and why it works as it does in [ADR 011](adrs/011-sync-through-cloudkit.md). In `native/ClairUI/Sync/`, `SyncState` decides what each change means, `SyncController` runs it, and `CloudKitTransport` is the only file that knows CloudKit.

- **CloudKit ends a process that uses it without the entitlement.** `CloudKitTransport.isSupported` comes before anything else of it, and a package without a provisioning profile has the switch turned off.
- **Test a change to `CloudKitTransport` with the real iCloud** ([Local checks](testing.md#local-checks)). `FakeCloud` and `FolderTransport` are kinder than it is: they answer at once, and say when a zone is gone.
- **What is missing comes back,** so while a whole sidebar takes another's place, nothing may compare the two (`SyncController.isPaused`).
- **Anything can change while iCloud is waited for:** the user turns sync off, restores a backup or signs in with another account. After each `await` that leads to a change, compare `operation`.
- **Adding something that syncs:** a property of a record needs the engine's two halves and nothing in iCloud. A new kind of record also needs its place in `SyncState.finishReceiving` and `change(isComplete:)`. Raise `SidebarRecord.version` only for what an older Clair would damage: it stops syncing until it's updated.

## Resetting Clair

What Settings › Advanced › Delete All Data & Reset… deletes and keeps is in [`openspec/specs/data-reset/spec.md`](../openspec/specs/data-reset/spec.md). `ClairUI` asks (`DataResetDialog`) and calls `-[ClairHost deleteAllDataAndQuit]`. The rest is the engine's, in `engine/overlay/chrome/browser/clair/clair_data_reset.{h,mm}`, called from `engine/patches/clair/data-reset.patch`.

- **The wipe has 10 seconds.** It runs at the very end of the quit, and Chromium's shutdown watchdog (`shutdown_watchdog_mac.cc`) kills a release build whose teardown takes longer than that, the wipe included. A step added to the wipe goes after everything that matters more than it, and never waits: not for the user, and not for a large folder to be deleted.

## Blank windows

A blank window (File › Blank Window, [`openspec/specs/blank-window/spec.md`](../openspec/specs/blank-window/spec.md)) holds tabs that are in no Space. To Chromium it's a normal browser of a regular profile, so its pages, history, extensions and sign-ins are as in any window. To Clair it's a window like an incognito one, with a tab list of its own.

- **What makes one** is `clair_blank` in `BrowserWindowCreateParams`, set as it's created and never changed (`blank-window.patch`). `clair::IsBlankBrowser()` reads it. The session file marks the window with it, so one that comes back is blank still.
- **Its tabs' Space** is an ID of its own, `window-` and a UUID, that no Space has. It's written with each tab as a Space's is, so a tab closed there and brought back finds its window.
- **Regular profile or regular window?** They were one question before, and `ClairSpaceTabs::is_regular()` answered it. It's now only about the profile: whether it keeps Spaces, pins and history. Ask `ClairBrowserWindow::ShowsSpaces()` whether a window shows Spaces, and `ClairSpaceTabs::IsUserSpace()` whether a tab's Space is one the user made. In `ClairUI`, `BrowserWindowModel` derives `showsSpaces`, `showsPins` and `listsOwnTabsOnly` from `-[ClairBrowser isBlank]` and the profile's kind; don't read `profileKind` for those.
- **Its group** is a `ClairWindowGroup` of one browser that never takes a member of another profile, since it shows no Space that could need one. The group isn't regular, so nothing that looks for the last active regular window finds it.
- **Pages from outside** skip it. Chromium's `FindTabbedBrowser()` finds no blank window unless its caller asks, so a link, a notification or a Help item opens in a regular window. What the user does in the window in front, such as opening a bookmark from the menu bar, stays there.
- **Automatic closing** leaves its tabs alone, as it does an incognito window's.

## Closing the last window

Closing the last regular window keeps its Today tabs for the window that opens next: [`openspec/specs/spaces/spec.md`](../openspec/specs/spaces/spec.md), "Closing a window keeps its tabs", and [`openspec/specs/browser-window/spec.md`](../openspec/specs/browser-window/spec.md), "Reopening with no window open".

Nothing of Clair's stores the tabs. Chromium's `SessionService::WindowClosing` leaves the last window of a profile in the session file until another window of that profile opens, and the reopen is session restore, arranged as a launch's. Clair's part is in three places:

| What | Where |
| --- | --- |
| Asking every page before any closes, committing the close, reopening | `ClairWindowGroup`, in `window/clair_window_group.{h,mm}` |
| Tagging the open pinned tabs and favorites so they come back not open | `ClairSpaceTabs::WriteUnloadTags`, and `space-session.patch`, which drops them on restore |
| Reopening from the Dock, File › New Window and Restore Last Closed Tab | `last-window-reopen.patch` and `peek-session.patch` |
| Leaving a blank window out of all of it | `blank-window.patch` and `window/clair_blank_windows.{h,mm}` |

A blank window doesn't count as open here. If it did, Chromium would take the regular window that closes for one of two, and drop its tabs for good. So a blank window opening starts no restore, and one closing commits none. The Dock icon, too, opens a regular window beside a blank one, where Chromium only brings the open window forward. Two things follow, since a profile can now stay in use while its last regular window's tabs wait:

- **The session file is rebuilt meanwhile.** Chromium rewrites it from the open windows every 250 commands, which the waiting window isn't one of. `SessionService` keeps that window's commands as it closes (`kept_commands_`) and writes them again with each rebuild. Clearing history takes the deleted pages out of them, but for the page each tab is on, as in an open tab.
- **The profile stays loaded** until its tabs are back, held by a `ScopedProfileKeepAlive` in `ClairWindowGroup`. Chromium unloads a profile as its last window closes, and a profile loaded again starts a new session, which would leave the waiting tabs behind. A profile that stays loaded also remembers which window each closed tab was in, so `clair::WindowInPlaceOf()` gives one that closed in a window now gone to the window open now; Chromium would open one for it.

## Protected media

Clair has no Widevine module, so it can't play media protected by it, and says so (`protected-media` spec): as a tab arrives at a service on a list, and on any other page once it has tried to play and failed. All of it is in `ClairUI`, but for the hook that reports a page's request:

- **The list** is `ProtectedMediaSites.known`: a service's name, a host, which its subdomains match too, a path where only part of the host counts, and the site its setting is kept under, the host's registrable domain. To add a service, add its line there, its case in `ProtectedMediaSitesTests` and its name in the spec; no engine build. List a video service whole, so that the user learns before signing in, and a music service by its player's host where it has one. Two hosts with the same service name are one visit, as `max.com`, which redirects to `hbomax.com`.
  - *Checked* in December 2026 from the United States, signed out, by the address each front page ends at: all of them but Amazon's stores other than `amazon.com` and `amazon.de`, taken to be laid out alike, and `jiohotstar.com`, which redirects to `hotstar.com` there and may not from India. Only Netflix, Disney+ and Spotify were seen failing to play.
  - *Left out,* unchecked: Joyn, Rakuten TV, SkyShowtime, NOW, WOW, Showmax, Audible, Canal+, OSN+, Anghami and U-NEXT.
- **When it shows** is `ProtectedMediaLogic`'s, on the app's one `ProtectedMediaModel`, which every window shares because a tab can move between them. It records, for each tab, the service the message last showed for and its page's attempt, and `ProtectedMediaPreference` keeps the sites it's off for in `UserDefaults`. A visit to a service goes by the service's name; the setting and an attempt go by site, which for a page that isn't listed is the engine's `-siteForURL:`, as `ClairUI` has no list of public suffixes. It isn't a Chromium content setting, which would be each profile's own and needs a new type in many Chromium files.
- **On any other page,** the engine tells `ClairUI` that the page asked for Widevine (`-tabDidRequestProtectedMedia:`) when it did within 5 seconds of a click or a key in it. The message shows if the tab then plays nothing for 5 seconds, once until the tab goes to another site, and in a tab that isn't active only once it is. `engine/patches/clair/protected-media-request.patch` says where the request is caught, and `clair::KeySystemRequested` in the overlay decides which ones count. It goes by the page's last click or key, not by Chromium's transient activation alone, which a page spends by going full screen or opening a window.
- **Playing** is `-[ClairTab isPlayingMedia]`, not `mediaPlayback`: Chromium gives a video with no sound, or muted since it began, no media session, so a page playing one after its request would get a false message. The cost is a missed one where a silent preview loops elsewhere on the page.
- **Where it shows** is `BrowserWindowController+ProtectedMedia.swift`'s: the balloon from the page's header's site-controls button, else the sidebar's, else a notice in the page's corner, which stays until it's answered and goes with its page as the balloon does.
- **For tests,** `CLAIR_TEST_PROTECTED_MEDIA_SITES` adds entries, separated by commas, each a host or a host and a path: `launch-clair.sh --env CLAIR_TEST_PROTECTED_MEDIA_SITES=localhost`. The listed domains can't be served from a local server. In a runtime test, `evaluate` and `navigate` act as the user and so count as a click in the page, unless `asUser` is false: a page that asks as it loads then gets the message.
- **Open in Safari** can't ask for a private window: Safari has no URL scheme, launch argument or AppleScript command for one.

What pages do in Clair, measured in December 2026, signed out unless said otherwise, by logging every key-system request and media event:

| Page | Asks for Widevine | Plays |
|---|---|---|
| A YouTube watch page, YouTube Music, a Twitch channel | no | yes |
| CNN's videos | yes, as it loads | yes |
| SoundCloud Discover | yes, as it loads | nothing to play yet |
| A Spotify track | yes, as it loads | no |
| Shaka Player's demo, Bitmovin's DRM demo | yes, as it loads | no |
| Shaka Player's demo, on pressing Play on a Widevine stream added under Custom Content | yes, through `decodingInfo` | no |
| Netflix, Disney+, HBO Max and YouTube TV | no | nothing to play yet |
| Netflix, signed in, on pressing play | yes, once | no |
| Disney+, signed in, on pressing play | yes, then `waitingforkey` a second later | no |

So a request alone says little, and the streaming services make theirs only when the user presses play, too late to tell someone who signed in for it: hence the list, and for the rest the click and the wait. A page that asks as it loads and fails only later, without asking again, gets no message. What was considered instead:

- **A message on any request** would show on every visit to CNN and SoundCloud.
- **The page's `encrypted` or `waitingforkey` event:** no page fired `encrypted`, as a player refused the key system never loads the media, and Netflix fires neither.
- **A script in the page** that wraps the calls misses a player in another site's frame, and a page can tell it's there.
- **Chromium's use counter** for these calls, which needs no patch, counts once a page, so a second attempt in a single-page app is missed, and it doesn't say which key system was asked for.

## Capture Full Page

File › Capture Full Page, the button in the Site Control Center and the one in the developer bar take a picture of the whole page (`page-capture` spec). The engine's `clair::PageCapture` makes the picture, and `BrowserWindowController+PageCapture.swift` asks for it, covers the page meanwhile and opens it.

1. The engine takes the page's input away and copies the page as it shows. `ClairUI` puts that copy over the page (`PageCoverView`), so the user sees it stay still. The cover also takes the keyboard from the page: the engine ignores clicks and keys, but Paste and an input method's text reach a page that has it. "Capturing Page…" shows until the end, and can't be sent away (`Notice.isOngoing`). It isn't the faded `StillView`, which says that another window has the tab.
2. It scrolls the page to its bottom and back to its top, so that what loads or appears on scroll is there, for at most 8 seconds: a step of 80% of the window every 40 to 120 ms, faster on a taller page, then 0.5 to 1.5 s at the top.
3. Chromium's Paint Preview records the page, from its top: a fixed header is recorded where the page is scrolled to, and belongs at the top. The page is then scrolled back.
4. Paint Preview's sandboxed process turns the recording into pixels, 4,096 rows at a time, and the engine writes them as a PNG, off the UI thread. A page of more than 160 million pixels is drawn smaller.
5. `ClairUI` marks the file as a draft and opens it in Preview.

- **Why Paint Preview,** and not DevTools' `Page.captureScreenshot`: measured in December 2026 with Chromium 159, in a window 1,380 pt wide. Paint Preview took 1.8 s for a page 40,066 pt tall on a Retina display, where DevTools' gave no answer in 15 s, nor for a Wikipedia article 27,000 pt tall. DevTools' also resizes the page's view, which the page hears of. The two pictures were alike, WebGL, video, `backdrop-filter` and frames of other sites included, but for the shading of a few buttons. Scrolling and joining copies of the screen would repeat fixed headers.
- **Not before a page has loaded.** A script in a tab's empty first document, as the scroll is, has Chromium hide the address the tab is loading, so `-[ClairTab canCaptureFullPage]` is false until the first page is there.
- **What isn't in the picture:** the hidden part of an area that scrolls inside the page, as in many web apps, and what a feed loads after 8 seconds.
- **The capture is the app's,** not a window's (`PageCaptures`): a tab goes to another window when its own closes or when it's selected there, and its capture goes on. Every window covers the page and shows the notice while it has the tab. One runs at a time, since a picture takes up to 640 MB while it's made.
- **The draft mark** is AppKit's: `NSDocument.isDraft` writes the extended attribute `com.apple.document.draft`, with a hash of the file's name in it. Any AppKit app that opens the file then takes it for a document that was never saved: Preview asks to save it as its window closes, Cmd+S shows the save dialog, and Don't Save deletes the file. Set it through `NSDocument` once the file has its last name, never by hand. Without the mark the file opens all the same.
- **On a virtual Mac,** Preview may take 16 seconds to open, with an empty window that can't be saved, while a browser shows a page, whatever opens it: it waits for the virtual graphics card (seen in December 2026 with macOS 27.3). Start Preview before Clair to check a capture there.

## Content blocking

The engine blocks; `ClairUI` chooses ([Content blocking](content-blocking.md) has the engine's side). The contract's calls, all on `ClairHost`:

- **The lists:** `blockLists` is the catalog, in the order to show it, and `enabledBlockListIDs` the ones that are on. `-setEnabledBlockListIDs:asDefaults:` turns exactly those on. No category is stored: whether one is on follows from its lists.
- **Defaults:** the engine has none. `blockListsWereChosen` says whether the user ever chose, and setting the lists with `asDefaults` leaves it as it is.
- **Starting:** nothing is blocked until `-startContentBlocking`. Only a `ClairUI` with the settings to turn blocking off may call it, once, from `+startWithHost:`.
- **Excluded sites:** `contentBlockingExcludedSites` and `-setContentBlockingExcluded:forSite:`, by site as `-siteForURL:` gives it. It counts from the page's next load, so whoever sets it for a page that shows reloads it (`WindowActions.setContentBlocked`).
- **Changes** reach `-[ClairSpacesObserver contentBlockingDidChange]`, once per run-loop turn. `ContentBlockingModel` hears them through `SpacesModel` and is the one place in `ClairUI` that makes these calls: Settings › Privacy (`PrivacySettingsView`), its dialog of lists (`BlockListsDialog`), onboarding and the Site Control Center draw from it.

## Working on it

- **`ClairUI` only:** `scripts/run-local.sh` packages the checkout's `ClairUI` with the published engine and opens it with a throwaway profile (see "Running Clair locally" in [`building.md`](building.md)). Unit tests use `FakeBrowser` and `FakeHost`, so most window logic can be tested without an engine.
- **Overlay or patch changes:** they change the engine key, so they need an engine build (`gh workflow run engine.yml -f ref=<branch>`). Nothing else compiles the overlay, so before pushing, read the Chromium code you're calling in the runner's workspace (read only, see "Editing patches" in `building.md`), and check the overlay against that tree's headers.

## Adding a hook

Chromium code that assumes a Views `BrowserView` crashes or does nothing for a native window. When a surface fails:

1. Find the call site in Chromium's source and the smallest place to branch: usually where it looks up the `BrowserView`, a Views widget or a `BrowserWindowFeatures` controller that a native window doesn't create.
2. Put the behaviour in the overlay: a function in `window/clair_window_hooks.{h,mm}` (or a new overlay file), which does nothing for Chromium's own windows (`clair::IsNativeWindow(browser)` or `clair::IsInNativeWindow(view)`), so the bare engine behaves as Chromium.
3. Add a hunk to `engine/patches/clair/native-window-hook.patch` that calls it, as "Editing patches" in `building.md` says: made against `build/base` (after ungoogled-chromium's patches, before Clair's), with any earlier Clair patch to the same file applied first. Clair's series applies with no fuzz.
4. Explain the hunk in the patch's header, with what failed without it.
5. Add any new overlay source to the `BUILD.gn` hunk for its directory, then build the engine and check the surface on the packaged app.
