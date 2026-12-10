# Design

## Context

See `proposal.md` for why. The state at the start, from `main` at `3611fd63`:

- **The engine owns the window.** `ClairNativeWindow` (an `NSWindow` with a full-size content view and no title bar) is made by the engine, which also sets its delegate (`ClairNativeWindowDelegate`) and places the window controls through its own frame view (`ClairWindowFrame`), at the origin `ClairUI` asks for through `ClairWindowControls`. `BrowserWindowController` is an `NSObject` that sets `window.contentView = rootView`.
- **`BrowserRootView` lays the whole window out by frames** in `layout()`: the sidebar, one or two `PageCardView`s, the split's divider, the floating panel of a revealed sidebar, the loading indicator, the resize handle and every overlay. `WindowLayout` holds its arithmetic. The sidebar's hide, show and reveal are three `SpringValue`s stepped by a display link, each step laying the window out.
- **No constraint exists in the browser window.** 41 files override `layout()` to set frames; `IconPickerView` and others carry comments saying why they don't use constraints. Only popovers use them (`DownloadsList.swift`), since a popover's content is in its own window.
- **Observation is explicit.** 19 files use `ViewObservation`, which reads the model in one `update()` and runs it again a turn after anything it read changes. `BrowserRootView` and `BrowserWindowController` call `withObservationTracking` themselves.
- **`NSObservationTrackingEnabled` is already set** by `package.sh` and checked by `verify-app.sh`. `scripts/run-local.sh`, the probe's launcher and the runtime suite all package through `package.sh`, so every run of Clair has it. On macOS 27 the tracking is on with or without the key (`migrate-window-to-appkit` D4 measured it).
- **Shared pieces were built for parity:** `TextLabel` (a text field whose frame is the text's ink), `SymbolView` (a symbol placed on whole pixels), `IconButtonView` (a cell-less `NSControl`), `onPixels(_:)`, and a pure size function per view (`size(maxWidth:)`, `preferredHeight`).
- **The tab list is an `NSTableView`** already (`TabListTable.swift`), with fixed row heights and cells that set frames.

Two earlier designs set the rules this change lifts: `migrate-window-to-appkit` (archived, `openspec/changes/archive/2026-12-08-migrate-window-to-appkit/design.md`) and `migrate-sidebar-to-appkit` (`git show 43e7a705:openspec/changes/migrate-sidebar-to-appkit/design.md`). Their measurements of what AppKit does stay true and are worth reading before any phase.

## Goals / Non-Goals

**Goals:**

- The browser window is structured by AppKit's controllers and laid out by Auto Layout through containers.
- Views follow `@Observable` models through AppKit's automatic tracking, with no observation code of their own.
- Every phase leaves the window buildable, runnable and shippable, and is one pull request a person can review.
- Layout faults (ambiguity, conflicting constraints) and stale views are caught by machine, in the merge gate and in the runtime suite.
- Less code: no frame arithmetic, no size functions, no pixel snapping, no display link where AppKit animates.

**Non-Goals:**

- The same pixels as `main`, or as Arc. A phase may move things by a few points and says so.
- `NSToolbar` (D5).
- Any change to the engine, `native/ClairHost.h` or the window controls' placement. A phase that finds it needs one stops and tells the lead.
- Dialogs, the import flow, Settings and About.
- Replacing controls whose behavior the specs require and no system control has (D8).
- macOS 27-only API, also behind availability checks.

## Decisions

### D1. What this change overturns, and what it keeps

| Earlier decision | Now |
|---|---|
| `migrate-window-to-appkit` D5: frames in the window, constraints only in popovers | Overturned. Constraints everywhere in the window (D6), with a rule for the views not yet moved (D7). |
| D4: keep `ViewObservation`, never rely on AppKit's tracking | Overturned. AppKit's tracking is the mechanism (D9). |
| D16, and the sidebar's D23: no pixel differs from `main` | Overturned. `compare.sh` reports, a person decides (D12). |
| D3: nothing a person can see changes | Overturned for geometry. Behavior still doesn't change but for the delta specs. |
| D5: a view states its size with a pure function | Overturned. Intrinsic content size, from its content (D6). |
| D6: Core Animation for a layer, a display link for what resizes the page | Kept for layers. What resizes the page is animated by AppKit (D10). |
| D7: no macOS 27-only API; mouse handling where it needs the event | Kept. |
| D9: colors (Oklab mix, layer colors resolved per appearance, fades from alpha 0) | Kept. |
| D10: the accessibility tree is part of the contract | Kept for identifiers, labels, values, roles and order. Frames are free (D11). |
| D12: one popover presenter | Kept. |
| D13, D14, D19: the command bar's and find's keys, and where the keyboard goes | Kept. Only their views' layout changes. |

### D2. The window: `NSWindowController` and a content view controller

- **`BrowserWindowController` becomes an `NSWindowController`,** made with `init(window:)` around the engine's window. It keeps its protocols (`ClairWindow`, `WindowActions` and the others) and its role: the one object the engine talks to. The engine keeps the window's delegate; the controller doesn't set it.
- **The window's content is a view controller tree,** set through `window.contentViewController`:

  ```
  BrowserRootViewController            the window's material, then:
  ├─ BrowserSplitViewController        NSSplitViewController (D3)
  │  ├─ SidebarHostViewController      the sidebar item, which holds
  │  │  └─ SidebarViewController       the sidebar while it's docked (D3)
  │  └─ PageAreaViewController         the page item (D4)
  │     ├─ PanesViewController         NSSplitViewController: one or two panes
  │     │  └─ PaneViewController ×2    a page card: header, page, infobars
  │     └─ Peek, the page drop target, the loading indicator
  └─ overlays                          command bar and scrim, find, toast, link
                                       status, notice, the revealed sidebar
  ```

- **Setting `contentViewController` resizes a window to its content's fitting size.** The controller saves the window's frame before and puts it back after, since the engine restores the frame (`browser-window`, "Window size and placement restored"). Phase 2 has a unit test for it.
- **`pageContainerView`,** which the engine reads to place its own views, stays a property of the controller and answers the root view controller's view.
- **The window's minimum size stays 500 × 300,** set by the controller. Every required constraint must hold at that size: what can't fit gives way by priority (D6), never by a conflict. The sidebar at its widest is the case that needs a rule, since 500 points of sidebar leave a 500-point window no page: D3 gives it.
- **A window controller joins the responder chain** after its window. The controller implements no action the engine's command dispatch should get first; phase 2 checks by running `AppTests`, `CommandBarTests` and `ToolbarTests` locally, which drive the menu's commands.

**As built (phase 2):**

- **`BrowserWindowController` is an `NSWindowController`** made with `init(window:)`, which leaves the engine's delegate on the window (a unit test sets one on the fake window and finds it there after). `NSWindowController.window` is optional, so the controller keeps the engine's window as `browserWindow` too. It doesn't cascade windows.
- **Setting `contentViewController` shrank a 1000 × 632 window to 384 × 32,** its content's fitting size, in a unit test. The controller puts the frame back after, and the minimum stays 500 × 300; a unit test checks both.
- **`pageContainerView` answers the card's active container,** the page's holder or the Peek's, as on `main`, not the root view controller's view as the bullet above says. The engine centres tab-modal dialogs on it and reads the page's size from it (`ClairModalDialogHost::CardRect`, `ClairBrowserWindow::GetContentsSize`): the root view would put a dialog over the sidebar and give the page the window's size.
- **Edit › Copy URL** is answered by the root view controller's view (`WindowRootView.copyCurrentURL(_:)`), as the old root view did, through the responder chain.
- **The page area and the overlays are two islands:** `PageAreaView`, the page's item (the cards, a split's gap, the drop target, the loading indicator and the inset above the cards), and `WindowOverlaysView`, pinned to the window's edges above the revealed sidebar, which takes no presses where no overlay is. A parent is laid out before its children, so the overlays can't read the cards in the same pass: the page area marks the overlays for layout after each of its own, and they read the cards' frames then.

- **Alternative: keep an `NSObject` controller and only swap the root view.** It would work, but view controllers need a parent chain to get `viewWillLayout()` and appearance calls reliably, and the window controller is where AppKit expects the window's logic.

### D3. The sidebar: an item of an `NSSplitViewController`

- **A plain item,** `NSSplitViewItem(viewController:)`, not the sidebar kind (owner's decision): the system's sidebar material and its floating glass on macOS 27 would replace the one translucent material and differ between macOS 15 and 27. The material stays an `NSVisualEffectView` in the root view controller's view, behind the split view, as now.
- **The item owns the width:** `minimumThickness` is the larger of 164 and what the compact top row needs after the window controls (today's `narrowestSidebar`), `maximumThickness` is 500, `canCollapse` is true, and its holding priority is above the page's, so a window resize changes the page and leaves the sidebar. The divider is zero points thick and invisible, with a 6-point effective rectangle for the resize pointer and the drag, which replaces `SidebarResizeHandle`.
- **The page has a minimum, and the sidebar gives way to it** (`browser-window` delta, "The sidebar gives way in a narrow window"). On `main` nothing stops a 500-point sidebar in a 500-point window: the card's width goes to zero (`WindowLayout.blended`). Under Auto Layout that would be a conflict, so the rule is stated:
  - the page item's `minimumThickness` is one page's minimum, `SplitLogic.minimumPageWidth` (210 points) plus the card's margins, required. A split's two panes keep their ratio below that, as `split-view` says, so the page item's minimum is one page's, not two;
  - the sidebar's chosen width, `model.sidebar.width`, is a width constraint on the host's view below required, so the sidebar is at that width whenever the page has its minimum, narrows when it hasn't, down to its own `minimumThickness`, and returns as the window widens;
  - at the window's minimum, 500 points, the sidebar's 164 and the page's minimum both fit;
  - only the end of a divider drag writes `model.sidebar.width` and `SidebarPreferences`. A width the window forced is never stored, so a new window opens with the chosen one.
- **`SidebarPreferences` stays the store** for the width and the hidden state, written when a divider drag ends and read when a window opens. The split view's own autosave isn't used: it is per window, and the spec wants the most recent choice for every new window.
- **Hiding and showing is `animator().isCollapsed`,** in an `NSAnimationContext` group, with AppKit's own duration and curve. The three `SpringValue`s, their display link and `WindowLayout` go. The `sidebar` delta spec says "the system's animation".
- **The model stays the source.** `model.sidebar.isHidden` changes first, and a `ModelEffect` in the split view controller reads the change and collapses or expands the item on the next turn, animated or not. Never from `viewWillLayout()`: collapsing an item changes the split view's arrangement and starts an animation, which D9 keeps out of a layout pass. A divider drag writes the width back to the model.
- **The window controls follow the sidebar** as now, through `ClairWindowControls`: `SidebarViewController.viewDidLayout()` computes `WindowControlsPlacement` from its view's frame in the window. Phase 2 measures whether AppKit lays the sidebar out on every frame of the collapse. If it animates the layer instead, the controls would jump at the end; `ClairUI` then hides them through `windowControlsHidden` for the animation and shows them at their place when it ends, and logs that once per launch, which is the fallback `browser-window` ("Window controls follow the sidebar") already allows. No engine change either way.
- **The revealed sidebar** (hidden, then shown floating over the page while the pointer rests at the window's edge) is not something a split view does. The split item's own view controller is a permanent, empty host, `SidebarHostViewController`, whose view the split view keeps as its arranged subview for the window's life: a split view owns its items' views, and taking one out from under it would break its arrangement. `SidebarViewController` is a child that moves, with `addChild` and `removeFromParent`, between that host and a floating panel among the root's overlays, pinned by constraints to the root's leading edge with the 5-point inset, whose leading constraint animates it in and out. In either place its view is pinned to its parent's edges. The reveal's timing, the tracking area and the overshoot monitors don't change; they move from `BrowserRootView` to a `SidebarRevealController` owned by the root view controller.
- **Docking a revealed sidebar** (Cmd+S while it floats) expands the item without animation of the sidebar itself: the panel stays where it is until the item's animation ends, then the sidebar's view controller moves back to the host. The page narrows under it, as the spec says.
- **Page full screen** collapses the item without animation, from the same effect, and hides the root's material, as now.

**As built (phase 2):**

- **Measured with `tests/probe/record.sh` and Clair's log, AppKit lays the page out on every frame of the collapse,** and doesn't lay out the collapsing item's own view. Hiding and showing each took 0.22 to 0.26 s (AppKit's own duration and curve); the page area's `layout()` ran every 16.7 ms between, with its width moving each time, and the page's links moved with the card's edge in the recording, so the page resizes in step. The sidebar's item and the sidebar got no layout until the end. So the sidebar keeps its width during the motion, pinned to the item's trailing edge (`SidebarHostViewController.holdSidebarWidth`), and slides rather than being squeezed below its minimum. The window controls follow from the page area's layout: the item's trailing edge is where the page area starts, and `SidebarViewController.placeWindowControls()` places them from it on each frame. In the recording they slide with the sidebar both ways, so the fallback (hiding them during the motion) isn't taken.
- **A collapsed item's view is hidden** (AppKit wraps each item's view in a view it hides), so the hidden sidebar leaves the accessibility tree. The runtime suite finds a native window by its card (`clair.card`, `clair.pane.0`) rather than its sidebar, and `resize-walk.sh` lost its exemption for a hidden sidebar past the window's edge.
- **The split view's own placement of the divider is below the chosen width's priority:** `setPosition(_:ofDividerAt:)` didn't move a divider whose item had a width constraint at 300 or more, in a unit test. So the delegate's `splitView(_:constrainSplitPosition:ofSubviewAt:)` moves the chosen width's constant, clamped to the item's limits and the page's minimum. AppKit asks it only when the user moves the divider: during a drag (`BrowserSplitView` tracks the press, and the preferences are written as it ends), and for each step of VoiceOver's splitter (D11), which is written at once. It isn't asked as the window resizes; it's ignored while the item is collapsed or moving. The chosen width is at priority 400, `.sidebarWidth`: below 500, the priority AppKit holds the window's size at, or the window can't be made narrower than the sidebar and the page want (at 900, in a unit test, a 500-point window stayed 720 wide). What inside the sidebar may give way must do so below it, or it widens the sidebar instead: the footer's row, whose end gave way at 740 (D6, as built), made a 180-point sidebar with nine Spaces 194 points wide in `compare.sh`'s `spaces-9`, so its end now gives way at 390.
- **A drag writes `model.sidebar.width` as it moves,** not only at its end as the bullets above say: the top row reads it to choose its compact form, as on `main`. `SidebarPreferences` is written only when the drag ends, and a width the window forces is written nowhere.
- **`splitView(_:canCollapseSubview:)` returning false still lets `isCollapsed` collapse the item,** measured in a unit test, so that's how drags are refused collapse; a double-click on the divider is refused too.
- **The page's item's minimum is 220 points,** one page's 210 and the card's 10-point margin at the trailing edge. The card has no margin beside the docked sidebar; as the sidebar slides away, its leading margin is what the item's edge leaves of 10 points, so the card's edge follows the sidebar's and stops 10 points in.
- **The revealed panel** is the chosen width wide at the same priority, at most the window's width less its inset and the page's minimum, and at least 164 points. Its leading constraint slides it in and out over 0.15 s, ease-out, in place of the reveal's spring (`SpringValue.revealSpring`, deleted with its golden numbers).
- **No animation under Reduce Motion,** for the collapse and the panel (D10: every animation this change adds), and none when a page leaves full screen, where `main` showed the sidebar at once too.
- **Docking** keeps the panel where it floats while the item expands under it, then moves the sidebar into the item: its last step moves it 5 points left and up, from the panel's inset to the item's corner.
- **A state that changes while the last one still moves** (found in review): a change without animation, as a page entering full screen, ends a collapse or an expansion under way, even one towards the same state, and a panel sliding away; a reveal while the panel slides away turns it around where it is; showing the sidebar while it slides away docks it where it's revealed; and collapses and the panel's slides count their motions apart, so one doesn't cancel the other's end. Each motion ends with AppKit's group or at a deadline (0.6 s, `WindowMotion`), whichever comes first: in a unit test's window the split view's group never ends, as it might not for a window out of sight (D10).
- **A divider the page's minimum holds** chooses nothing: a divider that ends, on whole points, at the page's minimum (below the sidebar's maximum) leaves the model and the preferences at a chosen width at least that wide, which the sidebar takes back as the window widens, however far out the drag went and whatever fraction of a point it was proposed at. One that ends anywhere else is chosen, inwards from the page's minimum as at the sidebar's limits (`BrowserSplitViewController.placement`).
- **The split view wraps each item's view in a view of its own that clips it.** The page's item doesn't clip (`PageAreaView` turns it off on its wrapper), so the card's shadow falls 10 points onto the sidebar as on `main`; `compare.sh` found it cut off at the item's edge.

**As built (phase 5):** the window controls are read only as the sidebar is laid out at rest (`SidebarViewController.viewDidLayout()`), not each time they're placed. They're still placed on every frame of a collapse and of the revealed panel's slide, but a read then measured the buttons, which hadn't moved yet, from the moving sidebar's corner: in a unit test that hid, revealed and showed the sidebar in a window on screen, a read mid-slide found the zoom button 298 points from the sidebar's edge, so the narrowest sidebar became 388 points and then more than the item's maximum, which AppKit reported as constraints it couldn't satisfy (the "minimum 738 against the maximum 500" `SidebarPaneTests` logged on `main`). A read whose narrowest sidebar would be past 500 points is ignored, and the item's minimum is never set past its maximum. The read sets `model.windowControls`, which the top row's layout guide follows (D6, as built (phase 5)).

- **Alternative: `NSSplitViewItem(sidebarWithViewController:)`.** The owner chose Clair's look.
- **Alternative: keep the springs, driving a constraint's constant from the display link.** That keeps the hand-built animation this change is meant to remove, and layout on every frame from Clair's own code.

### D4. The page area: a nested split view of panes

- **`PanesViewController` is an `NSSplitViewController`** with two `PaneViewController` items. The second is collapsed while no split shows, so a tab switch between a single page and a split neither makes nor frees views. A `ModelEffect` collapses and expands it as `model.shownSplit` changes, as D3's does the sidebar.
- **The split view's divider is the gap:** an `NSSplitView` subclass whose `dividerThickness` is the gap (`SplitLogic.gap`, about 10 points) and whose `drawDivider(in:)` draws the grabber, which replaces `SplitDividerView`'s frame and tracking code. Its hover fade stays a layer animation.
- **The ratio's rules are the split view delegate's:** `splitView(_:constrainSplitPosition:ofSubviewAt:)` applies the 210-point minimum and the snap to the centre, calling the same pure functions (`SplitLogic.ratio(forDividerAt:…)`, `snappedRatio`), which keep their unit tests. Equal holding priorities make AppKit keep the ratio as the window resizes, which is what the spec asks for a page area too narrow for two pages.
- **The model stays the source for the ratio.** A drag writes `liveSplitRatio`, and the end of a drag stores it through the engine as now. A ratio that changes from elsewhere (a tab switch to another split, a relaunch) is applied with `setPosition(_:ofDividerAt:)` by the same `ModelEffect`, outside a layout pass (D9), and not while a drag is writing it. A position needs the split view's width, so the first one is applied on the turn after the split view's first layout.
- **The double-click's slide to the centre** is an `NSAnimationContext` group that sets the position with `allowsImplicitAnimation`. `SplitRatioAnimator` goes. If the divider doesn't animate that way, phase 3 keeps `SplitRatioAnimator` driving `setPosition` and says so.
- **A pane is a view controller,** `PaneViewController`, whose view is the card: a vertical `NSStackView` of the header, the header's line, the infobars and the page's holder, with the crashed page and the new tab page over the holder. `PageCardView`'s frame code goes.
- **The page's own view isn't Clair's.** Chromium's page and DevTools views keep their autoresizing masks inside a holder view that Clair constrains; Clair never adds a constraint to a view the engine made, and never turns off its `translatesAutoresizingMaskIntoConstraints`.
- **The Peek moves up a level.** Today the Peek's card is inside its tab's `PageCardView` and reaches over the other pane through `peekArea`, a z-position and custom hit testing. It becomes a child of `PageAreaViewController`, above the panes, constrained to a layout guide for the page area and for its pane. Its grow and shrink animations stay Core Animation transforms (`PeekLayout.growTransform`), from the same anchor points.
- **A tab dragged over a single page** slides the page to the half the pointer isn't over, leading or trailing, and back across as the pointer moves (`split-view`, "Dragging a tab onto the page"). The page stays in its own pane, the first, whichever half it goes to: the second pane is the trailing one, so expanding it could only ever free the trailing half, and swapping a page between panes mid-drag would move the engine's view. Instead the panes' split view as a whole is what slides. `PageAreaViewController` pins it to the page area with a leading and a trailing constraint, and a half-width constraint (the page area's width less the gap, halved) that is off at rest. For `.half(.trailing)` the half-width constraint goes on and the trailing pin off, so the page takes the leading half; for `.half(.leading)` the leading pin goes off instead; with no drop both pins are on and the half-width off. The drop zone (`DropZoneView`) is a sibling behind it, pinned to the freed half. The changes are made in an animation group of `SplitLogic.slideDuration`, started by the effect that reads `model.pageDrop`, and `SplitLogic.slidFrame` goes. When the drop makes a real split, the same effect restores both pins without animation in the turn it expands the second pane.
- **A tab dragged over a split** makes the pane under it the drop zone (`split-view`, "Dropping on a split page"), and nothing slides: no half is freed, and the panes keep their ratio. The one `DropZoneView`, here in front of the panes and taking no clicks as now, is pinned to the layout guide of the pane the pointer is over, `.pane(0)` or `.pane(1)`, so it covers that pane's card and follows it if the window resizes during the drag. Its edge constraints are made once for each of its four places (the two halves, behind the panes; the two panes, in front) and switched by `isActive` and its order among its siblings, by the same effect on `model.pageDrop`. Which pane a point is over stays `SplitLogic.dropZone(at:in:split:)`, the gap counting as the nearer pane, read from the divider's live position. `SplitLogic.acceptsDrop` still decides that a tab already in the split shows no zone. The drop itself is unchanged: the controller asks the engine to put the tab in that pane, the tab it replaces leaves the split, and the panes follow `model.shownSplit` as for any other change of a split's tabs.
- **Page full screen** hides the header and removes the card's margins and corners (`isBare`), as now, by constraint constants.

**As built (phase 3):**

- **The card is constraints, not a stack view.** The header's line lies over the page's top row, as on `main`, which a stack would push the page below; and the infobars, DevTools, the new tab page and the crashed view go with the active page into a Peek. So a card (`PageCardView`) pins its header across its top and a `PageSurfaceView` below it, and each Peek has a surface of its own: the infobars across its top, the crashed view over the room below them, the new tab page over `pageGuide`, the page's frame, whose constants its `layout()` sets from `DevToolsPlacement` before its views are laid out, and the engine's page and DevTools placed by hand after (D6, rule 7). A page already in a surface stays there, as on `main`. `pageContainerView` answers the active surface, the card's or its Peek's.
- **The divider takes no room; each pane holds half the gap.** The split view's divider is not the gap, as above, but zero points thick, as the window's is (D3, as built), with the gap as its grip (the delegate's effective rectangle) and each pane a view holding its card with half the gap on the side toward the other pane while a split shows. A divider as thick as the gap stayed beside the page with the trailing pane collapsed, and the split view reads its thickness again only when its style changes (both measured in a unit test); changing the thickness that way left the split view's own constraints contradicting each other on the hosted runner ("Unable to simultaneously satisfy constraints" between its `NSSplitView.Edge.Trailing` constraints, a `+ 10` and a `-(10)-|`), though never on the development Mac. A divider of no width never changes, which is how the window's split view runs on both. The divider's position is the gap's centre, so `SplitLogic`'s ratio functions take it as they are.
- **A pane gives its width away before it collapses.** The split view gives a pane that expands the width it had as it collapsed, above the window's own size: a split shown again after the window was made narrower widened the window, from 720 to 1058 points in a unit test, and to 958 in `compare.sh`'s narrow split. So the effect moves the divider to give the collapsing pane no width first; a pane expands from no width, and the effect lays the window out and then moves the divider to the split's ratio.
- **The cards' shadows fall past the panes**, into the gap and the page area's margins, as on `main`. The split view wraps each pane in a view that clips, as the window's does (D3, as built), and clips again as a pane expands (seen in a unit test), so each card turns its wrapper's clipping off as it lays out; the panes' split view and its controller's view don't clip either. `compare.sh` found the trailing card's shadow cut off at the gap, and the Peek's card casting none: AppKit had put the shadow's opacity, set as the view was made, back to 0, so the Peek's card sets its shadow in `layout()`.
- **Equal holding priorities keep the ratio**, measured: 300 and 700 points of 1010 became 600 and 1400 of 2010, and 150 and 350 of 510.
- **The grabber is a layer** of the split view, placed in its `layout()` and faded by Core Animation, rather than drawn in `drawDivider(in:)`, so its hover fade stays a layer animation; a tracking area over the gap follows the divider. NSSplitView asks its delegate about a double-click only for a pane it may collapse, so the split view's `mouseDown` takes the second press itself.
- **The slide to the centre keeps `SplitRatioAnimator`.** In a unit test, `setPosition` inside an animation group with `allowsImplicitAnimation` didn't move the divider at all, even after the group's duration, and through `animator()` it moved at once. So the spring steps `setPosition` a frame at a time, outside any layout pass, and the pages resize in step. A drag, a split ending and page full screen each stop it where it is (unit tests), and only its end stores 0.5.
- **The model's ratio is applied by the effect**, as above. The split view's own `setPosition` asks the delegate as a user's move does (phase 2 found the same), so the delegate lets a position the effect sets through without taking it for the user's choice. A unit test counts positions set during the split view's layout: none.
- **The half-page slide animates the panes' pins' constants**, not a half-width constraint switched on in a group with implicit animation: a split view laid out inside such a group left its pane 491.5 points wide in a split view 326 wide (in a unit test). A constraint's animator lays the window out on each frame instead, as the revealed sidebar's slide does (D3, as built), and the panes' split view sizes its pane with it. At rest both pins' constants are 0; slid, one is the freed half and the gap, which the page area's `layout()` keeps as it resizes. The pins are just below required: a window made narrower than the half a slid pin last took leaves it unable to hold until the next layout sets it again, and a required pin then conflicted with the panes' widths on the hosted runner; below required, it gives way for that pass. A change without animation (a split the drop made, page full screen) runs in a group of no duration, which ends a slide under way where the new state puts the panes. Each slide ends with its group or at `WindowMotion`'s deadline.
- **The one drop zone** has its four places as above, and moves behind or in front of the panes with `sortSubviews`, which keeps its constraints, where adding it again would drop them.
- **Each card has a `PeekView`**, the Peek's card and its buttons, which the page area pins over the panes' view, above both panes: it covers a split's whole page area, and a single page's card wherever it slides. The card keeps the parent page, its wash and its click catcher, and only the Peek's card and buttons take presses. The grow and shrink animations convert the press they start from into the Peek's coordinates; the closing Peek's ghost card and the wash fading out with it are views made for that animation alone, at the frames the Peek and the card had, which go when it ends (D6, rule 7: an animation's).
- **What in the page area may give way does so below `.sidebarWidth`**, at `.pageContent` (300): the Peek's share of the area's width at `.defaultHigh` made the solver widen the page area rather than narrow the Peek, which narrowed the sidebar to 164 points in a 600-point window (unit tests). The Peek is also no wider than leaves its buttons room beside it in the area, so at 500 × 300 it narrows and its buttons stay in the window (`browser-window`, "Window contents follow the window's size"); the resize walk no longer lists them as known. Whether Confirm grows over the Peek is decided in the Peek's `layout()` from its width (`PeekLayout.confirmGrowsTowardPeek`), before its views are laid out, so the buttons take their place in the same pass.
- **The card's leading inset is set in `layout()`** from where the page area is in the window, as phase 2's frames did. A constraint that preferred the page area's edge, with the window's edge 10 points in as a required minimum, pushed the page area itself 10 points from the window's edge as the sidebar collapsed, and the window controls then read a sidebar far wider than it was (a unit test of page full screen during a collapse found 378 points chosen).
- **The cards' frames follow the panes' items**, which the split view controller adds as its view loads, so the page area loads it before it pins the drop zone, the indicator and the strip to the cards, and makes those once the cards are its descendants.
- **The page-top drag strip** is the page area's, over the leading pane's page, pinned to its surface's `pageGuide`, below the Peeks, so a Peek over the leading pane takes its own presses.
- **The loading indicator follows the active tab** from a `ModelEffect`, which replaced the controller's calls.
- **The model stores `shownSplit`**, set only when it changes, so the panes, their cards and the page area follow it rather than every change of a tab (D9).

- **Alternative: keep one `PageAreaView` that frames two cards.** It is the structure AppKit has a controller for, and the divider's drag, limits and proportional resize are exactly what `NSSplitView` does.
- **Alternative: leave the Peek inside its pane.** A split view doesn't promise that a pane's view may draw and take clicks outside its own frame, and the code that does it today is the kind of coordinate work this change removes.

### D5. No `NSToolbar`

The owner's decision, from the facts:

- A window has one toolbar, in its title bar. Clair's window has no title bar (`browser-window`, "Window layout"), and it shows up to three headers at once: one per pane of a split, and the Peek's.
- A toolbar sets the title bar's height, which the engine's frame view uses to place the window controls. Changing that is an engine change and an engine build.
- With the toolbar preference off, the page card reaches the window's top; an empty toolbar would cover it.

So `PageHeaderView` stays one class in three instances, inside the cards. What changes is its layout (phase 4):

- **Three stack views in a row:** the leading group, the host, the trailing group. The host is centred on the card.
- **Controls are left out by the stack view,** not by arithmetic: each group sets a visibility priority for each control (`setVisibilityPriority(_:for:)`), lowest for the ones `page-toolbar` says go first, and a stack view detaches a view it has no room for. `ToolbarArrangement`'s frame arithmetic goes; what Settings' location bar picker reads from it stays as constants.
- **What gives way, in order,** so that controls leave before the host is cut and the host never leaves the centre. A stack view detaches only when it's made narrower than its content, which its clipping resistance (required by default) otherwise forbids, so that priority is the one to set; a visibility priority only orders the views within a group and isn't on the constraints' scale. From the first to give way to the last:

  | Gives way | Priority | What happens |
  |---|---|---|
  | 1. The clipping resistance of a group's optional controls | lowest of these | They detach, by visibility priority: the pinned extensions, then reload with the link icon. The same two in the toolbar and in a pane |
  | 2. The host's horizontal compression resistance | above 1 | The host's text is cut with an ellipsis, only once its side has no optional control left, and down to no width, where it's hidden |
  | 3. The clipping resistance of a group's core controls | above 2, below required | They detach too, from the host outwards, the outermost last. At the leading end: forward, back, then the sidebar toggle where the header has one. At the trailing end: the indicators, site controls, then the split button, and in a pane × after it |
  | 4. The host's centre on the card, the spacing between a group and the host, the margins | required | Never |

  Each control is in one row of the table and no other. Each group is therefore two nested stacks, its core controls and its optional ones, since one stack has one clipping resistance. Only the host is ever cut: a button is whole or not shown. No control must hold: a header has a sound layout at any width, down to none. That matters in a split, whose panes keep their ratio in a narrow window (`split-view`, "Resizing the panes"): a split dragged to its limit in a wide window leaves a pane a few tens of points wide once the window is small, narrower than back and forward. Row 3 is what happens there (`split-view` delta, "Pane headers in a narrow pane"); the ratio isn't touched.

  Phase 4's unit tests narrow a header step by step and assert that order, since it is read from AppKit's documentation and not yet run here.
- **Reload and the link icon leave together** by being one arranged view: a small stack of the two, with one visibility priority. A stack view detaches its views one at a time, also at equal priorities, so two views with the same priority could be apart for a width.
- **The header's height** is the regular control size's, from its controls' intrinsic heights and the stack's insets, not a constant 32.
- **A pane header's fade** (the other pane's controls coming and going) stays a 0.15 s animation group; hidden controls are hidden in the stack, so the stack closes up.

**As built (phase 4):**

- **Each group is one stack view, not two nested ones, and its clipping resistance changes.** A stack view takes a view it left out back only when its own frame has room for it (measured in a prototype: a stack held at its content's width never took its views back), so a group split into two stacks gets its views back only in the one the slack goes to, and a nested stack's clipping is held by the stack around it. So each group is one `HeaderStackView` filling the room beside the host, and its clipping resistance is `optional` while it holds a control `page-toolbar` leaves out and `core` once it holds none. What the groups left out is read as they lay out (`detachedViews` is current only then), and the arrangement follows in the next constraints pass.
- **The priorities are low and far apart:** the groups' own hugging 20 (250 by default), reload with the link icon's 10, `optional` 50, the host's padding 60, the host 100 and `core` 240, all below the panes' holding priority (250), so a header never moves a split's divider, and below `.pageContent`. Auto Layout weighs a constraint it can't hold by its priority and by how far it misses, not one priority before the other, and the host's width costs one side's room only half of it: at 150, 160 and 170 the host took a 218-point header's room from forward (cut to 72 points, forward left out, in a unit test), and the groups' default hugging pulled the host wider than its text.
- **The host is held at no width while a group has left out a control `page-toolbar` keeps**, so those come back before it does; without it the host, below `core`, took every point of room back first.
- **What `page-toolbar` leaves out is held out on the side that cuts the host,** and comes back one control at a time, when its group's room, measured from the laid-out frames by its controls' least widths, holds it. A stack takes a view back where its clipping resistance lets it, so a group at `core` took an extension back at the host's cost, and the two then swapped every pass until AppKit's limit. The side that cuts the host is the one with less than a point of room to spare as it last laid out (both, when both have none); the other side keeps its own controls, as `page-toolbar` asks ("on that side"). Beside a cut host a control comes back only with a point to spare after it, so the side it returns to doesn't then cut the host and leave it out again: the narrowing and widening tests step a point at a time and find no control leaving or coming back twice. (The first version of this phase held them out on both sides once the host was cut; review found that against "Toolbar in a narrow window", and it's per side now.)
- **Reload and the link icon are one arranged view, `reloadAndLink`,** that stretches from forward to the host, reload at its leading end and the lock and the link icon at its trailing end, so the link icon stays beside the host. A second lock, `hostNotSecure`, shows beside the host while that view is out, and is the first control to go after it: `page-toolbar` keeps the not-secure lock.
- **The margins are the header's, at 999,** not the groups' edge insets: an empty stack view keeps its insets as a required least width, which conflicted in a header a point wide. They give way only once no control shows beside them: the narrowing tests check, at every width from 600 points to none (500 × 300, a 164-point sidebar and a 210-point pane among them), that the outermost control showing on each side is the margin from the card's edge.
- **The host's padding gives way before its text,** and the host is never wider than its text and padding (required).
- **The model and the groups' arrangement are read and set in `updateConstraints()`,** not `layout()`: a stack whose visibility priorities changed during a layout pass was left holding views it had never placed, on top of each other (a unit test).
- **The header's height** is the host's 24 points and 4-point insets, 32 as before; a card pins its header's top and sides only, and its surface's top to the header's bottom. `PageCardView.contentTop` reads the laid-out surface.
- **Spacing and margins are `Metrics.PageHeader`'s,** 4 and 5 points: Arc's pitch, which is Clair's design, where a stack's default of 8 would widen the toolbar by 16 points a group. The link icon's button now ends where the host begins, rather than 1.5 points over it.
- **A pane header's fade** runs from a `ModelEffect` of the header (starting an animation is an effect, D9): a change of the pane's focus or the pointer, in the same split, is applied a turn later inside an animation group with implicit animation that lays the header out, the going controls keeping their place until it ends or `WindowMotion`'s deadline; any other change shows at once, and ends a fade under way. The same effect closes the Site Control Center when its pane loses the focus.
- **VoiceOver reads the controls in their order before,** the host before its link icon, from the header's `accessibilityChildren()`. The site-controls button and its popover's anchor are one arranged view (`HeaderSlotView`), so the anchor goes with the button. The groups take no presses of their own: a press between controls is the header's, which moves the window, focuses the other pane and opens its menu, as before.
- **The tests measured D5's order,** narrowing a header a point at a time and widening it again, with the window laid out until nothing asks for another pass: the toolbar's four "Toolbar in a narrow window" scenarios, a pane's header to nothing and back, reload and the link icon together, the host centred and every shown control whole, inside the header and clear of the others at every width.

- **Alternative: `NSToolbar` while one page shows, headers in a split.** Two implementations of the same controls, and the engine change above.

### D6. Layout rules for the window

1. **Containers first.** A row or a column is an `NSStackView`; a table of aligned cells (the pinned extensions, the favorites, the Site Control Center's tiles, the new tab page's shortcuts) is an `NSGridView`. A view writes its own constraints only for what a container can't say: an overlap, a centre, a ratio. A grid view doesn't wrap: it has the rows and columns it was given. A grid whose column count follows its width (the sidebar's pinned extensions) computes the count with its pure function in `layout()`, before `super.layout()`, and rebuilds its rows only when the count or the items change; the count depends on the width alone, so this settles in one more pass. A grid whose count follows its items (the favorites, the Site Control Center) rebuilds only when they change.
2. **Constraints are made with anchors** and turned on together with `NSLayoutConstraint.activate`. No visual format strings, no `NSLayoutConstraint(item:…)`.
3. **Edges come from guides:** `layoutMarginsGuide` for a container's inner margin, `safeAreaLayoutGuide` where the window's top matters, and Clair's own `NSLayoutGuide`s on the root for "the page area" and "the focused pane", which the overlays pin to.
4. **A view's size is its intrinsic content size.** A custom-drawn view overrides `intrinsicContentSize` from its content and calls `invalidateIntrinsicContentSize()` when the content changes. Nothing reads `fittingSize` to size a view by hand, and no view has a `size(maxWidth:)` or a `preferredHeight`.
5. **Spacing is the system's** where the system has one: a stack view's default spacing, `NSStackView.spacing` set from the control size's standard, and the default layout margins. A number in `Metrics` is for what is Clair's design and not a system metric: the card's corner radius and inset, a tab row's height, a tile's height. A number that only existed to match a SwiftUI measurement is deleted, not carried over.
6. **What gives way is said by priority.** Text has a low compression resistance and truncates; a control has a high one and doesn't shrink; one view per row has a low hugging priority and takes the slack. No required constraint may fail at the window's minimum size or the narrowest sidebar.
7. **No frame is set by hand,** with three exceptions: a view the engine made (D4); a layer or a drawing inside a view's own `layout()` or `draw(_:)`, in the view's own bounds; and an animation's transform. `onPixels(_:)` goes: Auto Layout puts alignment rectangles on whole pixels.
8. **`translatesAutoresizingMaskIntoConstraints` is false** on every view Clair makes and constrains. A small helper sets it as a view is added to a container, so it isn't forgotten.
9. **Constraints are made once.** A view makes them in its initializer or `loadView`, and changes constants, priorities and `isActive` afterwards, in `updateConstraints()` when the model drives them (D9). Nothing removes and rebuilds constraints on an update.
10. **Each window lays out left to right,** as `add-localization-support` D11 decided. Constraints still use leading and trailing anchors.

**As built (phase 1):**

- **`NSStackView` holds its edge insets at `defaultHigh`, not required,** and a control's compression resistance is `defaultHigh` by default. The two tie in a stack too narrow for its controls, and that layout is ambiguous: `expectSoundLayout` caught it in the footer with nine Spaces at 164 points. So a control resists at `NSLayoutConstraint.Priority.control` (760), just above the stack's edges: `IconButton` and `NSImageView.symbol` set it, and a stack too narrow gives up its margins, or leaves controls out by their visibility priority (D5), before it squeezes one. The leading and trailing insets tie with each other in that case too, so a stack that may be too narrow must say which end gives way.
- **The footer's row may be longer than the footer** with more Spaces than its room holds at 14 points each, which pushes the plus button out past the sidebar's edge, as on `main`. The row's leading edge is pinned as required and its trailing edge below `defaultHigh` (740), so only its end gives way. (Phase 2 moved its end to 390, below the sidebar's chosen width: D3, as built.) That keeps `main`'s behavior; whether the plus should rather be left out is the switcher's phase's to decide.
- **The helper is `addSubview(constrained:positioned:relativeTo:)`;** the label and symbol factories are `NSTextField.label(_:font:color:isElement:)` and `NSImageView.symbol(_:size:weight:color:isElement:)`, in `AutoLayout.swift`.

**As built (phase 3):** the new tab page's shortcuts are a grid of two columns, the labels leading and each row's key caps (`NewTabKeyCapsView`, drawn, with an intrinsic size) trailing, in a column under the logo, centred in the page. The columns' widths are set once, as the view is made: the caps' widest, and the rest of the design's 280 points or the widest label, so a longer language widens the list rather than clipping a label. What fits (the block, the logo alone or nothing) is still `NewTabPageLayout`'s rule, which `layout()` applies before the column is laid out, as a grid's count (rule 1); its frames went. A grid's rows aren't views, so VoiceOver reads each row as an `NSAccessibilityElement`, the label with its keys as its value (add-new-tab-page-shortcuts D7). A label's frame is two points wider each side than its text, which the grid lines up by.

**As built (phase 5):**

- **The sidebar's root is one column** (`SidebarRootView`): the top, the favorites, the pager, the banner's slot and the footer in a vertical `NSStackView`. A vertical stack's `.width` alignment isn't one AppKit documents: it pins its views at 250 and 260 only, so the footer's row, whose end gives way at 390, moved the footer 142 points in (a unit test). So the column aligns at `.leading` and each view's width is the column's, which a stack keeps across detaching a hidden view (measured in a prototype: a detached view stays a subview and keeps its constraints). The pager takes the slack and gives way first (hugging and compression resistance 1), the favorites next (2); the pager stays at least the Space header and the list's 8-point slack tall at 999, since the list's scroll view logs a conflict when it's shorter than its slack (phase 6, "For later"). The favorites' drop zone's opener, which reaches over the top and down to the Space header, is a view over the column that takes only drags and hands them to the favorites (`FavoritesOpenerView`), as the favorites' frame reached over the top before. The banner reaches up over the list from its slot: its view is pinned to the slot's bottom outside the column, above it while it shows and behind it while it leaves.
- **The top row is laid out around a layout guide the window controls set** (`TopRowView.windowControlsGuide`): from the row's leading edge to the zoom button's trailing edge, centred on the controls, its constants from `model.windowControls` in `updateConstraints()`. Hide-sidebar starts 7 points after the guide, and may come 3 closer before back; back, forward and reload, or the compact row's back, forward and menu, are a stack at the trailing edge. The row chooses the compact row from its own width and its buttons' sizes ("Narrow sidebar"), in `updateConstraints()`, and `layout()` asks for another pass when the width it's given wants the other row; what the row holds doesn't change its width, so it settles in that pass. With the controls where macOS 27 draws them that is still 218 points. Hide-sidebar's constraints are below `.sidebarWidth`, or a row about to turn compact widened the sidebar instead (a unit test dragged a sidebar to 164 points and got 217).
- **The URL field is a row** whose text takes the slack and is cut first; the row's end gives way at 390, as the footer's does, so every indicator and both buttons in the narrowest sidebar push its end past the field rather than widen the sidebar. A button fading out keeps its place until it's hidden, so the text gets its room back at the fade's end rather than its start.
- **The pinned extensions are a grid view** whose column count comes from `PinnedExtensionsGrid` in `layout()`, before `super.layout()`, and whose rows are built again only when the count or the tiles change; each tile is as wide as the first, so a shorter last row stays at the leading edge. A tile's horizontal compression resistance is below `.sidebarWidth`, so a count from a wider sidebar squeezes the tiles until the next pass rather than widen the sidebar.
- **Containers take no presses of their own:** the columns, the rows' boxes and the grid answer no hit, so a press between sections still reaches the root, which moves the window.

### D7. While both kinds of view share the window

Auto Layout is on for the whole window from the first constraint in it, which is phase 1. Until its own phase, a view that still sets frames is an island:

- **Its container places it by constraints.** The island's root has `translatesAutoresizingMaskIntoConstraints` false. Until it has a real intrinsic size, its old size function feeds `intrinsicContentSize`.
- **Inside, it sets its subviews' frames in `layout()`, as now.** Those subviews keep their autoresizing masks. That is AppKit's supported way to lay out by hand under Auto Layout.
- **A frame is set once per pass.** The crash the earlier rule guarded against (`migrate-sidebar-to-appkit` D18: a view whose frame moved twice in one pass asked for another pass, until AppKit threw) came from that, and its two known cases were fixed then. D12's checks run on every phase, and a view found doing it is fixed in that phase.
- **An island never contains a constrained view,** except through a container that is itself an island boundary. A phase moves whole subtrees.
- **Phase 1 proves the rule before anything depends on it:** it turns Auto Layout on by converting one view that is always in the window, the sidebar's footer, and runs the unit tests, the whole runtime suite locally and the resize walk. If islands can't live under Auto Layout, the change stops there and the phases are re-planned leaf-first inside popovers and panels only.

**As built (phase 1): the rule holds.**

- **How Auto Layout is turned on.** The sidebar's root, still an island, places the footer by constraints across its bottom (leading, trailing and bottom; the footer's height is its intrinsic height). It keeps setting its other sections' frames in `layout()`, after `super.layout()`. Inside the footer, the Space switcher is an island: its intrinsic width comes from `width(items:dot:in:)`, its least width is a constraint, and it sets its items' frames in its own `layout()`. The footer still pushes its downloads button's frame to the root, which reports the controls' frames to the window. It sends it from the `layout()` of the view that holds the button, because a stack view lays its views out after the footer's own `layout()`.
- **The unit tests pass:** 1194 tests, up from 1162, on macOS 27.2.1.
- **The resize walk passes in every state.** It ran in all ten states, from 500 × 300 to 1920 × 976 and back, in six steps each way. AppKit logged no layout fault and the layout check reported nothing, apart from one known item. At 500 × 300 the Peek's buttons beside its card reach 12.5 points past the window's trailing edge. `main`'s build does the same, so the walk lists it as known, for phase 3.
- **The runtime suite holds.** All of it ran locally, apart from the three update classes, whose update package needs `dmgbuild`, which this Mac hasn't. Nothing threw or hung, and `logs/layout.log` stayed empty. One test failed on both tries: `NativeWindowStructureTests/testBrowserWindowLayout`, with "The playing tab shows no speaker". `main`'s build fails it the same way on this Mac, whose only output is a virtual sound device. One Peek test passed on its retry.
- **No island set a frame twice in a pass,** and none needed a fix.
- **The layout check first reported AppKit's own views.** While a tab was renamed, the field editor's TextKit views reported ambiguous layouts. The check now skips them (D12, as built).

- **Alternative: convert everything in one pull request.** About 28,000 lines with no point to review or revert.
- **Alternative: bottom-up, leaves first, the root last.** Each leaf would be converted while its container still frames it, so nothing could be checked at its real size until the last phase.

### D8. Controls: what is replaced, and what stays

Replaced by the phase that converts each view that uses them; the old class is deleted by the phase that removes its last user:

| Today | Becomes | Why |
|---|---|---|
| `TextLabel` (35 uses) | `NSTextField(labelWithString:)`, through a small factory that sets the font, the color, truncation and the low compression resistance | Its custom cell existed so a frame could be the text's ink. A label's alignment rectangle and baseline do that for Auto Layout. |
| `SymbolView` (23 uses) | `NSImageView` with a symbol configuration and `contentTintColor` | Its pixel placement existed for frames. |
| `IconButtonView` and `IconMenuButtonView` (plain uses) | `IconButton`, an `NSButton` subclass: borderless, image only, with Clair's hover fill and tooltip | `NSButton` gives the press, the action, the disabled state, the accessibility and the intrinsic size it wrote by hand. |
| `onPixels(_:)`, `size(maxWidth:)`, `preferredHeight` | nothing | D6. |
| `SeparatorLine` | `NSBox` with the separator type, where the color is the system's | A system control exists. |

Stays Clair's own, with an intrinsic size and no frame code:

| Control | The specified behavior no system control has |
|---|---|
| `TooltipCenter`, `TooltipContentView`, `KeyCapView` | Clair's tooltips with their keys, "never the system's" (`sidebar`) |
| The hover fill and the dimming while the window isn't key (`HoverTracker`, `FadingFillView`) | `sidebar`, "Icon controls" |
| `ReloadButtonView`, `HistoryButtonView`, `SplitButtonView`, `ExtensionButtonView` | reload and stop's timing, the history menu on a press, the split button's menu, an extension's badge and icon |
| `NotSecureMark`, `PageIconView`, `LoadingIndicatorView`, `CapsuleLabelView` | drawn marks and animations |
| `PopoverAnchorView`, `MenuBuilder`, `ElementView`, `Fills.swift`, `ColorMix.swift` | not layout |
| The tab list's `NSTableView` and its drag and drop | already AppKit's own |

- **`IconButton` keeps Clair's hover fill** rather than a system bezel style: the spec asks for a rounded highlight under the pointer that dims with the window, the same on macOS 15 and 27, and system bezels differ between the two.
- **The buttons that stay are `IconButtonView` subclasses today** (`NavigationButtons.swift`, `PinnedExtensions.swift`). Each moves onto `IconButton` in the phase that converts the first view showing it, keeping its own behavior, so `IconButtonView` has no subclass left by phase 9.
- **A phase that finds a control in neither table** decides by the same test, system control unless a spec requires what none has, and adds a row here.

**As built (phase 1):** `IconButton` (`IconButton.swift`) is an `NSButton` subclass with a cell of its own, which tells the button while it's drawn pressed, so the button dims as a whole as `IconButtonView` did; the cell's own highlight and its dimmed image while disabled are off. The hover fill is the layer's background colour, faded with a `CABasicAnimation`: a sublayer would draw over the cell's image. It keeps `IconButtonView`'s answers to accessibility where `NSButton`'s differ: it is an element out of a window too, its frame is its bounds rather than a point larger each side, a hit test answers the button rather than its cell, and a pull-down's label is empty rather than nil, which would have let the plus symbol's own description, "add", stand in for it. Its alignment rectangle is its frame (no bezel insets). With `makeMenu`, it is the pull-down `IconMenuButtonView` was. A glyph given as a view is pinned to the button's edges. The footer's downloads button moves onto it with its drawn glyph, which is a row of the second table:

| Control | The specified behavior no system control has |
|---|---|
| `DownloadsGlyph`, the downloads button's glyph | the running downloads' progress on its ring (drawn by hand before macOS 26), and the dot for unseen downloads (`sidebar`, "Downloads") |

**As built (phase 4):** `HistoryButtonView`, `ReloadButtonView` and `SplitButtonView` are on `IconButton`; the sidebar's top row, an island until phase 5, turns their autoresizing masks back on and sets their frames. `SplitButtonView` keeps its own menu (`makeSplitMenu`), not `IconButton`'s pull-down, so VoiceOver still reads it as a button. A page header's pinned extension is a `ToolbarExtensionButton`, on `IconButton` with `ExtensionGlyphView` (still an island) as its glyph; `ExtensionButtonView` keeps the sidebar's and the Site Control Center's tiles. `NotSecureMark` is an image view placed by constraints, its intrinsic size the symbol's box; the URL field still sets its frame. Reload's two glyphs are image views centred by constraints.

**As built (phase 5):** the top row's hide-sidebar and compact menu are `IconButton`s, and it places its buttons by constraints. The sidebar's pinned extension is a `PinnedExtensionTile`, on `IconButton` with the field's fill and `ExtensionGlyphView` as its glyph; `IconButton` gained `pressChanged()`, for a subclass that dims its parts on their own, as the tile dims its fill and its icon. `ExtensionGlyphView` places its icon, puzzle piece and badge by constraints around its box, for the sidebar's tile, the header's button and the Site Control Center's tile alike, without the pixel placement (`layoutFrame`) it had; `ExtensionButtonView` is the Site Control Center's tile alone. The URL field's text, magnifier, indicators and buttons are system controls or `IconButton`s in a stack.

- **Alternative: keep every custom control and only give it an intrinsic size.** The owner chose to replace the ones that exist only for parity.

### D9. Observation: AppKit's automatic tracking

- **A view reads the model where AppKit tracks it:** `updateConstraints()` for what changes constraints, `layout()` for what it sets on its subviews and layers, `updateLayer()` or `draw(_:)` for what it draws. A view controller reads it in `viewWillLayout()` (content for its views) and `updateViewConstraints()`. AppKit runs the method again when a property it read changes.
- **Phase 1 measures which methods are tracked,** on macOS 27 with a unit test for each of the six above, and writes the answer under this decision. `migrate-window-to-appkit` D4 measured `layout()` and `updateLayer()`; the others are from Apple's description. A method that isn't tracked isn't used for reading the model.
- **Typical shape:** a row's `layout()` sets its label's text, its icon and its controls' hidden states from the model, then calls `super.layout()`. Setting a hidden state or a text there is allowed even though it can change the layout: it invalidates the layout for a second pass, which Auto Layout handles, unlike a frame set twice (D7).
- **Read narrowly.** A view that needs one tab's title reads that tab, not `model.allTabs`, or every tab's change lays it out. Where a view needs a value derived from much of the model, the model exposes it as a stored, `Equatable` property that only changes when the value does, as `PageHeaderState` is built today.
- **`ViewObservation` goes** from views. The 19 users drop it as their phase converts them, and phase 9 deletes the class.
- **Effects stay explicit.** Showing a popover, giving a field the keyboard, starting an animation, collapsing or expanding a split view's item, moving a divider or telling the engine something isn't drawing or layout and must not happen inside a layout pass. Those keep an explicit `withObservationTracking`, through one small helper, `ModelEffect`, which is `ViewObservation` renamed and stripped of its view. Its users: `PopoverAnchorView`, the controller's overlay and keyboard updates (`updateOverlays`), the sidebar reveal, and the two split view controllers (D3, D4).
- **macOS 15.** There the tracking depends on `NSObservationTrackingEnabled`, which every package already has, and which nobody here has seen work on macOS 15. Two guards:
  - **A check at launch** (`native-layer` delta): `ClairUI` lays out an off-screen view that reads an observable object in `layout()`, changes the object, and looks at whether the view needs layout. When it doesn't, `ClairUI` logs an error with the macOS version. The check is a unit test on macOS 27 too, where it must pass.
  - **A packaged build is run on macOS 15.6 once the window is finished** (task 9.8, the owner's decision): in phase 9, on a Mac or a virtual machine the owner provides. Until then, releases that carry the earlier phases rest on the key and the launch check's log.
- **If the tracking turns out not to work on macOS 15,** the fix is contained: `ModelEffect` can drive `needsLayout` for a view, so a base class or a helper restores tracking there without touching how views are written. That is a contingency, not part of the plan.

**As built (phase 1):** measured by `ObservationTrackingTests` on macOS 27.2, all six methods are tracked, so none is removed from the list: a view's `layout()`, `updateConstraints()`, `updateLayer()` and `draw(_:)`, and a view controller's `viewWillLayout()` and `updateViewConstraints()` each run again in the next pass after a value they read changes, and not after one they didn't read. AppKit marks the view as the value changes (`needsLayout` or `needsUpdateConstraints` is true at once, which is what `ObservationCheck` looks at); the method runs in the next pass, a turn later or when something lays the window out. `draw(_:)` is called only in a window that shows. The typical shape holds: a row whose `layout()` sets a label's `stringValue` and a symbol's `isHidden` before `super.layout()`, in a stack, changed four times, shows each change after one pass with at most three `layout()` calls (one for the change, one for what setting the text and the hidden state invalidated), is left not needing layout, and `expectSoundLayout` finds no fault at 40 and 400 points. `ModelEffect` (`ModelEffect.swift`) starts at once when made, or with `start()`; `stop()` and releasing it end it. The launch check is `ObservationCheck.runAtLaunch()`, called from `NativeLayer.start(host:)`.

- **Alternative: keep `ViewObservation`.** It works everywhere, and it is the per-view observation code the owner wants gone.
- **Alternative: both, tracking through `ViewObservation` only on macOS 15.** A second path that can't be tested where it runs.

### D10. Animation

| What moves | Use |
|---|---|
| A pane or the sidebar collapsing, a divider moving | `NSSplitViewItem.animator()`, or `setPosition` in an animation group (D3, D4) |
| A constraint's constant, or a view shown or hidden in a stack | `NSAnimationContext.runAnimationGroup` with `allowsImplicitAnimation`, then `layoutSubtreeIfNeeded()` |
| A layer's transform, opacity, color or bounds, with nothing laid out from it | Core Animation, as `migrate-window-to-appkit` D6 |
| A window's alpha | `NSAnimationContext` and `animator()` |

- **The display-link drivers go where AppKit animates:** the root's three springs (D3), `SplitRatioAnimator` (D4), the sidebar's banner slot (`EasedProgress`), the favorites' room (`SpringProgress`) and the tab row's speaker (`SpringProgress`). Their curves become the nearest `CAMediaTimingFunction` or AppKit's default, since their numbers were SwiftUI's.
- **The loading indicator and the update banner's own driver stay:** they draw a frame at a time and lay nothing out.
- **`SpringValue`, `SpringProgress`, `EasedProgress` and `SpringCurve` are deleted** by the phase that removes their last user; phase 9 removes any that are left without one. The notice's spring is Core Animation's already.
- **Reduce Motion** is honored where `main` honors it, and for every animation this change adds.
- **End something with a timer or the animation group's completion handler,** not a layer animation's completion, which a window out of sight may never reach.

**As built (phase 5):** the banner's slot opens and closes in an animation group (`SidebarRootView.moveSlot`): the slot's height, the banner's slide and its alpha, with the window laid out inside the group, over 0.12 s with ease-in, from a `ModelEffect` on the banner's state; no slide before the window shows, and only the fade under Reduce Motion, as on `main`. A banner back while its slot slides out is a new banner in a new slot, and the one leaving goes at once; each slide ends with its group or at `WindowMotion`'s deadline, and out of its window at once. `EasedProgress`, whose last user it was, is deleted. The URL field's buttons fade by `WindowMotion` too, at once out of sight or under Reduce Motion.

### D11. Accessibility

- **Every element keeps its `clair.*` identifier, label, value, role, enabled and selected state,** and the order among its siblings. The runtime suite finds elements by them.
- **Frames are free.** A test that asserts a measured offset is rewritten to assert the relation the spec states.
- **Containers add no elements:** a stack view and a grid view aren't accessibility elements. A split view is: `NSSplitView` reports a split group and a splitter. Phase 2 and phase 3 read the tree with `tests/probe/probe.sh send tree`, and keep the group out of the tree if the suite's queries are disturbed by it (`setAccessibilityElement(false)` on the split view, with its children still reported), and otherwise leave it, since a splitter is what VoiceOver users expect of a resizable pane.
- **`NSButton` and `NSTextField` report themselves.** A label inside a composite element is turned off as an element, as `TextLabel` was.
- **The window's headers stay groups,** not toolbars: the suite finds Settings' toolbar as the only one.

**As built (phase 3): the panes' split group shows only with a split.** `PanesSplitView` is an accessibility element only while a split shows, with its splitter, which keeps `clair.splitDivider` and "Split view divider" as `SplitDividerView` had; a single page is its card alone, as on `main`, rather than a group of one.

**As built (phase 2): the split view's group stays.** `tests/probe/probe.sh send tree` shows the window's content as a `SplitGroup` holding the sidebar's group, a `Splitter` whose value is the sidebar's width, and the card, where `main`'s window held the sidebar and the card directly. The suite finds elements by identifier among a window's descendants, so neither disturbs its queries, and the splitter is how VoiceOver resizes the sidebar: each of its steps is a chosen width (D3, as built). `compare.sh` reports the group and the splitter as element differences, since it compares roles and order. The collapsed sidebar leaves the tree with its item (D3, as built), so the runtime suite finds a native window by its card.

### D12. Checks, by machine

Phase 1 builds these, and every phase after runs them.

- **A layout check inside `ClairUI`,** on only when the environment has `CLAIR_LAYOUT_CHECK`. After a window's layout settles, it walks the window's views, and logs an error naming each view whose layout is ambiguous (`hasAmbiguousLayout`). The probe's launcher and the runtime suite set the variable; a shipped Clair never does.
- **A unit-test helper,** `expectSoundLayout(of:sizes:)`, which puts a view or a view controller in an off-screen window at each given size, lays it out, and fails on an ambiguous view or on a constraint conflict that AppKit reports during the pass. How the conflict report is caught in-process (AppKit writes it to standard error) is phase 1's to find and write here. Each phase adds a call per view it converts, at the smallest and the largest size the view can take.
- **The runtime suite fails on layout faults.** `tests/runtime/run.sh` already reads the log after a run; it also fails the run when the log has AppKit's "Unable to simultaneously satisfy constraints" or the layout check's error from Clair's process. That puts the check in the quality checks with no new job.
- **A resize walk,** `tests/probe/resize-walk.sh`: with the test copy in each of a list of states (sidebar shown at its default width and at its widest, hidden and revealed; toolbar on and off; a split; a Peek; the command bar and find open; page full screen), it resizes the window from 500 × 300 to the screen's size and back in steps and fails if the log gains a layout fault or an element of the tree leaves the window. Written as a script file, as `CLAUDE.md` asks.
- **Observation tests.** For each view a phase converts, a unit test changes the model property the view shows and asserts the view shows the new value after a layout pass, with nothing telling the view. They run on macOS 27, where they prove the view reads the model in a tracked method.
- **`tests/probe/compare.sh` reports, and a person decides.** Its accessibility comparison stops comparing frames. Its pixel comparison stays as a before-and-after report: each phase runs its groups against `main`, and puts in its pull request what moved and by how much, for the owner's eye. No difference fails anything.
- **Each phase runs the runtime classes that drive its surfaces locally,** then the merge queue runs the whole suite.

**As built (phase 1):**

- **AppKit doesn't write a conflict to standard error** in the test process: a capture of descriptor 2 around a conflicting pass got nothing. It logs "Unable to simultaneously satisfy constraints" through the unified log, at the error level, in subsystem `com.apple.AppKit`, category `Layout`. `expectSoundLayout` (`native/ClairUITests/SoundLayout.swift`) reads the process's own log with `OSLogStore(scope: .currentProcessIdentifier)` for that subsystem and category at the error and fault levels. The log's clock can run a fraction of a millisecond behind `Date()`, so the helper reads from 50 ms before it starts and leaves out the entries it saw then. A conflict is often reported as the view joins the window, before any size is set, so the first size's faults count from there.
- **The helper's container has a frame of its own,** inside the window's content view: a window whose content has required constraints grows to fit them, which hid the conflict at 164 points. It pins the view to that container, which it sizes to each size.
- **`LayoutCheck`** (`native/ClairUI/LayoutCheck.swift`) starts from `NativeLayer.start(host:)` when `CLAIR_LAYOUT_CHECK` is set to anything but empty or 0. A run loop observer after each turn (before the run loop waits, after AppKit has laid the windows out and Core Animation has committed), at most once a second, walks the content views of the browser windows, which `BrowserWindowController` registers, and of their child windows, and logs `Layout check: <class> (<identifier>) has an ambiguous layout, at <frame>, in <superviews>` once per view, through `NativeLayer.logger`. It looks only at shown views whose autoresizing mask is off, and not inside AppKit's own views: a field editor's TextKit views, private `_NS…` views and a control's own parts answer that they're ambiguous while a tab is renamed, which the first run of the check found.
- **`tests/runtime/run.sh`** passes `CLAIR_LAYOUT_CHECK=1` to the tests (`TEST_RUNNER_CLAIR_LAYOUT_CHECK`), and the harness on to Clair. After the run it writes `log show --start <the run's start>` for process `Clair`, AppKit's `Layout` errors and faults and the check's reports, to `logs/layout.log`, and fails the run when there's any. `tests/probe/launch-clair.sh` always sets the variable, and `tests/probe/resize-walk.sh` reads the log the same way. An empty read proves nothing, so both also fail when `log show` fails, and when the log has no "The layout check is on" from Clair since it launched: the check didn't run, or the log wasn't read. `LayoutCheck` logs that line at the notice level, since the log drops info messages within the hour. The runtime suite asks for the line once per run, not once per launch: every launch it makes goes through `Harness.start`, which passes the variable, and the update tests' relaunches by Sparkle can't carry it, so a per-launch check would fail them. The walk asks for it from the process each launch leaves running. `expectSoundLayout` likewise reports each read of the process's log that fails, rather than taking it for a log without errors.
- **The resize walk** moves and resizes the window through System Events, as `compare.sh` already did, at 500 × 300, the screen's visible size and `--steps` sizes between, up and back down. An element "leaves the window" when its frame reaches past the window's edge by more than a point; what's in a scroll view, a table or the page is clipped by them and isn't looked at, and until phase 2 a hidden sidebar lies wholly past the leading edge, still in the tree, which the hidden state lets pass. A page in full screen takes the screen and is checked once, not resized.
- **`compare.sh`** strips each element's frame from the tree it compares, and writes where a capture of a window or the page area was taken to a file beside it, which it reports as a move. It prints pixel differences and moves as a report and exits 1 only for a tree that differs. A mode's captures record their format (`capture_format`, 2) once the mode is finished, and `--keep-base` reuses only those, so captures from before this change, whose trees held frames, are taken again. Its states gained a `footer` group, whose lines sit among the sidebar's. The probe scripts that change Clair's preferences (`compare.sh`, `resize-walk.sh`, `sidebar-state.sh`, `launch-clair.sh`, and the new `preferences.sh`) take one lock per user, since the preferences domain is one per user. `compare.sh` and `resize-walk.sh` keep their copy of the preferences in one place per user and remove it once they've put it back. A copy still there, left by a run that didn't finish, stops the next run until the owner puts it back or sets it aside with `preferences.sh`, since Clair may have been used since. The walk reads Clair's log from its start in every state and reports only lines no state before reported, so no fault falls between two reads; the Clair each launch leaves running must have logged "The layout check is on" from its own process.

**As built (phase 2):** the hidden sidebar leaves the tree with its collapsed item, so `resize-walk.sh` no longer lets anything of it lie past the window's edge in its `hidden` state; the runtime suite's `nativeWindow` finds a window by its card (`clair.card`, or `clair.pane.0` in a split) rather than its sidebar.

### D13. Phases, and who does them

One lead agent runs the change and writes no implementation. For each phase, in order, it starts one sub-agent (the `Agent` tool, model `opus`, effort `high`), hands it that phase only, verifies its work, merges its pull request, and only then starts the next.

| Phase | What | Needs |
|---|---|---|
| 1 Foundations | The checks (D12), the launch check and the tracked-methods measurement (D9), the new shared controls (D8), the rules in the docs and an ADR, and the pilot: the sidebar's footer on constraints, which turns Auto Layout on (D7) | nothing |
| 2 The window and the sidebar pane | `NSWindowController`, the root view controller, the sidebar's split view, collapse, reveal, docking, resize, the window controls (D2, D3) | 1 |
| 3 The page area | The panes' split view, the pane view controller, the Peek's host, the page drop, the loading indicator, the new tab page (D4) | 2 |
| 4 Page headers | `PageHeaderView` on stack views with visibility priorities, in its three places (D5) | 3 |
| 5 The sidebar's sections | The sidebar's root, the top row, the URL field, the pinned extensions, the favorites, the Space header, pager and switcher, the New Space form, the icon picker, the update banner | 2 |
| 6 The tab list | The cells of tabs, folders, splits and pins on constraints, the row views, the insertion line | 5 |
| 7 Over the page and the window | The toast, the link status, the notice, infobars, the crashed page, find, the command bar and its rows, pinned to the root's guides | 3 |
| 8 Panels and popovers | The tab switcher's cards, the tooltip's content, the Site Control Center, the downloads list, the extension popup's window | 1 |
| 9 What's left | Delete what has no users, the last frame code, the docs' final pass, the whole comparison | all |

The phases run one at a time although some don't need each other: most edit `BrowserWindowController.swift` and the shared controls.

**What the lead gives a sub-agent:** the phase's number and its task group in `tasks.md`; this file; the proposal and the delta specs; and the rule below.

**The rule for a sub-agent:** do your own group's tasks and nothing else. Don't convert a view another group names, even a small one in the way: place it as an island (D7). Repair any test your change breaks, in whichever file. When something belongs to another phase or to none, write it under "For later" in your pull request and tell the lead. When what you find contradicts this design, correct this file in your own pull request with an "As built" note under the decision, and carry on. Never change an engine input.

**Each phase:**

- starts from `main` after the phase before it has merged, in its own worktree, on a branch `refactor/idiomatic-appkit-<n>-<name>`;
- deletes the frame code it replaces in the same pull request, so nothing is kept twice, but for the shared classes D8 and D10 keep until their last user goes;
- lands its unit tests, its changes to the runtime tests, and its part of `docs/native-window.md`;
- adds a Changie fragment (Changed) when a person can see or feel its difference, and says in its pull request when there is none;
- ticks its tasks but its closing one, which the next phase's pull request ticks once the checks have passed;
- follows `CLAUDE.md`, "Git and PRs", for its checks, CodeRabbit and the merge queue.

**What the lead verifies before merging a phase,** itself, not from the sub-agent's report:

1. A clean build of `ClairUI` with no new warnings, and its unit tests passing.
2. No layout fault: the unit helper's tests pass, and a run of `scripts/run-local.sh` driven by the resize walk leaves no ambiguity or conflict in the log.
3. The window resizes properly: the resize walk passes, and live resizing by hand in the test copy is smooth in the phase's states.
4. `@Observable` updates work: the phase's observation tests pass, and in the test copy the phase's views follow a change made from elsewhere (a title, a load, a download, the toolbar preference).
5. The phase's runtime classes pass locally, then the pull request's checks and the merge queue's quality checks pass.

- **Alternative: phases in parallel, each in a worktree.** The shared files conflict, and each phase's checks mean less while `main` moves under it.

### D14. Numbers in the specs

- **A number that is behavior stays:** the sidebar's 164 to 500 points, a pane's 210 points and the 20-point snap, the reveal's 50 and 250 points and its timings, the page-top strip's 59 points, the favorites tile's 47 points, the switcher's "about" sizes, the extension popup's place.
- **A number that is a coordinate goes,** replaced by the relation it stood for. The delta specs do this for `page-toolbar` ("Toolbar placement", "Toolbar controls", "Toolbar in a narrow window"), `split-view` ("Pane headers"), `browser-window` ("Top row follows the window controls") and `sidebar` ("Navigation controls").
- **"About" numbers stay** as written (the card's inset of about 10 points, the gap of about 10): they describe the design and leave room for a system metric.
- **A phase that moves something a spec still states** corrects that spec in its own pull request, through this change's delta specs, rather than keeping a number alive with a constant.

### D15. Tests

- **Unit tests that pin frames are rewritten** by the phase that converts their view, to assert what the spec says: the order of controls, which are shown at a given width, what is aligned with what, that a view has an intrinsic size, that text truncates before a control shrinks. Ten files hold most of them (`SidebarFooterTests`, `PeekTests`, `OverlayViewsTests`, `PageHeaderTests`, `WindowContentTests`, `TabListCellTests`, `SplitTests`, `SiteControlCenterTests`, `LoadingIndicatorTests`, `NewTabPageViewTests`).
- **Tests of pure logic don't change:** `SplitLogic`, `TabListLogic`, `PinsLogic`, `SpacesLogic`, `URLDisplay`, the command bar's keys.
- **Tests that compare with SwiftUI** (`FillsTests`, `OverlaysTests`, the spring's golden numbers) stay while what they test stays, and go with `SpringCurve` if it does.
- **Runtime tests that read measured offsets** (`NativeWindowTests` has most; `ProfilesTests`, `FoldersTests`, `SplitViewTests`, `RestoreTests`, `SharedTabsTests` a few) are changed by the phase that moves what they measure, to the relation the spec states.
- **A phase never deletes a test to make the suite pass.** A test with nothing left to assert is deleted with a line in the pull request saying what it tested and why that's gone.

### D16. Docs

- **Phase 1 adds `docs/adr/0005-how-the-browser-window-is-laid-out-and-kept-up-to-date.md`,** in the form of the others: the two earlier rules, why they were right then, why they are lifted, and what replaces them.
- **Phase 1 rewrites the traps in `docs/native-window.md`,** "Layout" and "Observation", to D6, D7 and D9, and adds the island rule for as long as islands exist. Each later phase rewrites the paragraph about its surface. Phase 9 removes the island rule and the pointers to the migrations' designs that no longer describe the code.
- **Phase 1 adds the rules for new window code to `CLAUDE.md`,** in a short section beside "Text in ClairUI": containers and anchors, intrinsic sizes, where to read the model, and the checks to run.
- **Code comments that cite "migrate-…-to-appkit D<n>" for a rule this change lifts** are removed with the code they explain.

## Risks / Trade-offs

- **Islands under Auto Layout loop or throw, as the old rule feared** → Phase 1 turns Auto Layout on with one view and runs everything before any other phase starts; D7 says what happens if it fails. The checks run in every phase after.
- **macOS 15.6 is never run, and the tracking there rests on a plist key** → The launch check logs it, task 9.8 runs a packaged build there once the window is finished, and D9's contingency restores tracking without rewriting views. The owner accepts that releases before that check ship unverified on macOS 15.
- **AppKit's collapse animates the layer, not the layout, so the page doesn't resize in step or the window controls jump** → Phase 2 measures it first; D3's fallback hides the controls during the motion, and a page that only resizes at the end would send the phase back to driving the item's width in an animation group with `layoutSubtreeIfNeeded()`.
- **Setting a content view controller, or constraints at the window's minimum, changes the window's size or blocks resizing** → D2's frame save and restore, a unit test, and the resize walk from 500 × 300.
- **A split view's own behaviors surprise:** a double-click on a divider, a collapse when a pane is dragged small, its accessibility elements → The delegate refuses collapse by dragging for both split views; D11 covers the tree; phases 2 and 3 check each by hand.
- **Moving the Peek out of its pane breaks its animations or its clicks** → It keeps its transforms and its anchor points; `PeekTests` and the runtime Peek classes run in phase 3; the strip beside its buttons is checked by hand as `migrate-window-to-appkit` D15 measured it.
- **The look drifts further than the owner likes** → `compare.sh`'s report in every pull request shows what moved, and the owner reviews each phase before it merges. A number the owner wants back goes into `Metrics` as a design constant.
- **System metrics differ between macOS 15 and 27,** so the window looks different on each → That is what following the system means; Clair's own constants in `Metrics` are the same on both.
- **The runtime suite's element queries break on a changed tree** → D11, and each phase runs its classes locally before the merge queue.
- **About 28,000 lines change over nine pull requests while other work lands on `main`** → Phases merge one at a time from a fresh `main`; work on the window during the change goes into the phase that owns the file, or waits.
- **A sub-agent drifts into another phase's views** → D13's rule and the island boundary.
- **Tracking invalidates more than `ViewObservation` did,** laying out a row for a change it doesn't show → D9's narrow reads; phase 6 measures the tab list with a few hundred tabs while pages load.

## Migration Plan

Nothing is stored or migrated: `SidebarPreferences` and the split ratios keep their formats. Each phase is one pull request, reverted by reverting it; phases 3 to 9 each depend on the ones before, so a revert of an early phase means reverting the later ones first. No phase needs an engine build.

## Open Questions

- **Which machine runs task 9.8's check on macOS 15.6?** It needs a Mac or a virtual machine on that version, and a virtual machine means a tool the development machine doesn't have, which `CLAUDE.md` says to ask about first. It blocks no phase before the last.
- **Does the split view's group stay in the accessibility tree?** D11 gives the rule; phases 2 and 3 answer it from the tree and the suite.
