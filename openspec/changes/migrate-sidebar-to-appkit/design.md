# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what was measured in Arc 1.174.2 and what the spike showed.

`TabList` (`native/ClairUI/SidebarView.swift`) already flattens the list into `[Item]` with stable IDs: the pinned rows from `PinsLogic.pinnedRows`, one boundary row for the divider and "New Tab" (`polish-sidebar-drops` D2), and the Today rows. A SwiftUI `List` shows them, and on macOS a `List` is itself an `NSTableView` with a hosting view per row. The rows carry their own behavior: a click, a double-click to rename, hover, the close and speaker buttons, and `RowClickCatcher` for the menu and the middle click.

What the `List` forces today:

- **No slide for a folder.** `add-tab-folders` tried an offset and mask per row, and Core Animation on the row views. Both failed, and folders change at once.
- **`PinnedSectionReveal`:** expanding the pinned section offsets the whole list, and only while the list doesn't scroll (`TabList.revealHeight`).
- **Height plumbing.** The list is capped at its rows' height, so the space below it is the sidebar's and moves the window (`ship-plain-ungoogled-build` D18). `listHeight`, `spaceBelow`, `room` and `tabListHeight` pass through four views for that.
- **Helpers that reach the table from inside a row:** `TableMenuInstaller`, `ScrollerControlSize`, and `FolderDropArea`, since the table takes drags before a row's drop target.

The engine reports a folder's toggle in a later task (`pinnedItemsDidChange`), not during the click.

Arc's list is an `NSOutlineView` as wide as the sidebar, in a scroll view that reaches down to the footer, fed by its own diffable data source, which calls `insertItems(at:inParent:withAnimation:)` and `removeItems(at:inParent:withAnimation:)`.

## Goals / Non-Goals

**Goals:**
- Phase 1: replace the `List`, behind `TabList`'s existing row model, and add the behavior the specs name: the slides, Arc's drop places with their line, band and split preview, selecting and shrinking on the press, and the favorites overshoot.
- Phases 2 to 8: write every view of the sidebar in AppKit, with nothing seen or done differently, proven against `main` pixel by pixel.
- Leave pieces the rest of the window can use when it's rewritten: the shared controls, the colors, hover, tooltips, menus, observation, and the comparison tooling.
- Keep the app shippable after every phase.

**Non-Goals:**
- Changing how anything in the sidebar looks at rest, or its menus.
- Animating any other change to the list.
- A tree data source, or anything for nested folders.
- Any change to `ClairHost.h` or the engine.
- The rest of the main window (D14 lists it), and what opens from the sidebar in a window of its own.

## Decisions

D1 to D13 are phase 1, the tab list. D14 to D23 are the rest of the sidebar.

### D1. Phase 1 moves only the list, behind `TabList`

`TabList` stays a SwiftUI view that works out its rows as now. Its `List` becomes `TabListTable`, an `NSViewRepresentable` around an `NSScrollView` and an `NSTableView` with one column. `updateNSView` hands the coordinator the new rows; the coordinator is the table's data source and delegate.

Each cell is an `NSHostingView` of the row's existing SwiftUI view, built by the function `TabList.row(_:)` is today, with no sizing options of its own. The table reuses cells, so each root view takes `.id(item.id)`: a reused cell would otherwise carry one row's `@State` (hover, the speaker) to another.

Row heights come from the row model: `TabRow.pitch`, plus `TodayDivider.height` for the boundary row while the divider shows. No row sizes itself.

The table has the plain style, no selection, refuses first responder, and has no intercell spacing, grid or header. It spans the sidebar's width, as Arc's, and the rows' 8 pt inset is padding in each cell, so a band can reach both edges (D7). The active row's pill stays the row's own.

*As built (task 1.2):* the spike's table showed every row as the `List` does.

- **Alternative: AppKit rows from the start.** The spike proved the table with hosted rows, and it carries every change of behavior. The rows are rewritten in phase 3 (D17), against a list that already works, so the two risks aren't taken at once.

### D2. A flat table, not an outline view

The rows are a flat `NSTableView`, though Arc uses `NSOutlineView`:

- A closed folder still lists its tabs whose page is open (`tab-folders`, "The folder row"). Closing a folder therefore removes some of its rows and keeps others, which isn't an outline item collapsing. Arc inserts and removes items too.
- `PinsLogic.pinnedRows` and `PinsLogic.listDrop(destination:)` are flat. A table's "above row N" is `listDrop`'s `destination`.
- A folder holds no folders (`add-tab-folders` D1), so the indent is the row's padding, as now.

*As built (task 1.3):* the spike's flat table slid a folder's tabs under its row, the rows below following, within two frames of Arc's recording.

- **Alternative: `NSOutlineView`.** It needs a tree data source and drops mapped from a parent and child index. It would indent AppKit's own insertion line in a folder, which D6 draws instead.

### D3. The coordinator diffs the rows and animates two kinds of change

`TabListChange`, plain Swift, compares the rows before and after an update by ID and returns the removals, insertions and moves, with one of two styles:

- **Slide**, when the rows that come or go are all tabs of a folder whose `isOpen` changed, or the pinned section's `collapsed` changed. The table removes with `.slideUp` and inserts with `.slideDown` in one `beginUpdates`/`endUpdates`, in an `NSAnimationContext` group of 0.2 s opening and 0.22 s closing, ease-out. Arc measured about 200 ms and 250 ms; the spike's values came within two frames of it, and task 2.3 tunes them against the recording.
- **At once**, for everything else, as the `List` changes now: the same removals and insertions with no animation, so the rows that stay keep their cells, and a row under a press, a drag or a rename keeps its view.

The change is read from the two states, so nothing has to remember a click until the engine's update arrives.

It's also at once with Reduce Motion, when the table isn't in a window, when the Space changed, and for the page sliding out (`SpacePager`).

Rows that stay get their hosting view's root view set again, which SwiftUI diffs.

`SpaceHeaderView.collapseAnimation` still animates the chevron. The rows follow the table's timing.

*As built (task 2.3):* recorded at 60 fps on a folder of four tabs, Clair's opening was 24% of the way at its first frame, 47% at 50 ms and done by 183 ms (Arc: 22%, 45%, 99.7%), and its closing 62% at 67 ms, 91% at 150 ms and done by about 217 ms (Arc: 46%, about 90%, 99% at 217 ms). Its frames came 33 to 50 ms apart, so the lengths stayed 0.2 s and 0.22 s. A list that scrolls slides the same, and with Reduce Motion the rows change in one frame.

Arc hides the tabs' titles on the first frame of a close and slides only their icons. Clair keeps the titles: the slide reads better with them, and it looks like a side effect in Arc.

- **Alternative: animate every difference.** Out of scope (see the proposal); `TabListChange` is where it would be added.

### D4. The list fills the room down to the footer

The scroll view takes all the room between the Space header and the footer, as Arc's does. The table's empty area below its rows behaves as the sidebar does:

- **A drag moves the window,** as the space below the list does now (`sidebar`, "Moving the window from the sidebar"): the table's `mouseDown` calls `performDrag(with:)` where there's no row.
- **A right-click opens the sidebar's own menu** (`add-tab-folders` D10): the table's `menu`.
- **A drop there** is the place after the last row, the end of Today.

`PinnedSectionReveal`, `TabList.revealHeight`, `room`, `listHeight`, `spaceBelow`, `tabListHeight`, `TableMenuInstaller` and `ScrollerControlSize` go. The coordinator reports whether the rows overflow, for the line above the footer (`sidebar`, "Sidebar footer"), and sets the scroller's control size itself.

*As built (task 1.2):* a drag from the spike table's empty area moved the window.

- **Alternative: keep the cap at the rows' height.** The height would have to grow before rows slide in and shrink only after they slide out, in step with SwiftUI's layout. That timing is the problem this change removes.

### D5. The table starts drags and takes them

The table is the drag source. The press monitor of D8 sees the button go down on a row and, once the pointer has moved more than 4 pt with it down, calls `beginDraggingSession(with:event:source:)` on the table with one pasteboard item of `SidebarDragItem.type` and the row's payload. The pasteboard type is unchanged (`polish-sidebar-drops` D1), so `FavoritesDropArea`, the Space header and the split drop on the page keep working. The image is the row lifted as Arc lifts it (`drag-row-lifted.jpg`): the cell as it's drawn, over the active pill with a shadow, at the row's width. The row stays where it is until the drop. A drag only moves within Clair.

The double-click, hover, the buttons and `RowClickCatcher` are the rows' own and don't change. The click that selects a tab moves to the table (D12).

*As built (task 1.2):* `.onDrag` in a hosting cell started the drag, the table's `validateDrop` and `acceptDrop` read the item and moved the row, and a click, a double-click, the row's menu, its buttons and hover worked as before.

*As built (task 3.1):* with `.onDrag`, each row could be dragged only once: a second drag of the same row never started, whether the first was dropped on the row itself or moved it. SwiftUI's preview also drew the rows' AppKit pieces (`RowClickCatcher`, the tooltip) as placeholders. The table starting the session itself, as D17 planned for phase 3, fixes both, and the image is a snapshot of the cell.

- **Alternative: `.onDrag` in each cell,** as the spike did; see above.

### D6. Drops and their places

The table registers for `SidebarDragItem.type` and reads the item from the drag pasteboard, as `FavoritesDropView` does. The table asks `validateDrop` only when its own proposed row changes, which is too coarse for these zones and the split's side, so the place is worked out on every `draggingUpdated` and again at the drop. The row being moved, which `listDrop` needs as `movingPinnedRow` or `movingTodayRow`, is found by the item's ID.

`TabListDropPlace`, plain Swift, works out the place from the row under the pointer, how far down the row the pointer is, which half of the sidebar it's in, and the dragged item, with Arc's zones:

| Row under the pointer | Top quarter | Middle half | Bottom quarter |
|---|---|---|---|
| A closed folder | Above it. | **On it:** the folder's first tab, with the band (D7). | Below it. |
| An open folder | Above it (the whole upper half). | | The folder's first place (the whole lower half). |
| A tab that takes the split (D9) | Above it. | **The split**, with the preview (D9). | Below it. |
| Any other row, and a folder dragged over any row | Above it (the upper half). | | Below it (the lower half). |
| No row | | The end of Today. | |

"Above" and "below" are gaps: `PinsLogic.listDrop(destination:)` then `TabList.target(of:)`, as `onMove` and `onInsert` do now, so a gap under an open folder's row or between its tabs is in the folder. The table is told with `setDropRow(_:dropOperation:)`.

The table's feedback style is `.none`, since a flat table can't indent AppKit's own line. The insertion line is a view of Clair's own over the table, drawn as Arc's, which is AppKit's: 2 pt, the accent color, from 23 pt to the row's trailing inset, with a hollow ring about 7 pt across at its leading end, and starting 16 pt further in when the place is in a folder (`arc-reference/screenshots/drop-open-folder.jpg`). No line shows for a drop on a closed folder or a split.

`FolderDropArea` and `FolderDropView` go.

### D7. The accent band

A drop that would land in a closed folder by its row, or on the Space header, shows a band instead of the hover pill, as in Arc:

- **Over a closed folder:** the folder's row, 41 pt.
- **Over the Space header:** the header's height.

Both span the sidebar's width with square corners, behind the row's content, in the accent color at 50%, which is what Arc's measured (122, 127, 241 over 222, 219, 240). The table draws the folder's band as a view under its rows, placed from `rect(ofRow:)`, and `SpaceHeaderView` draws its own in place of the pill it shows for `isDropTarget`.

- **Alternative: the hover pill, as now.** It's hard to see under a dragged row.
- **Alternative: a band over an open folder's row and tabs.** Arc 1.174.2 shows none there: the lower half of the row is the folder's first place, with the line. An older Arc drew a band over the folder's tabs (`ship-plain-ungoogled-build`'s `drag-into-folder.jpg`).

### D8. The pressed size

The coordinator keeps one local event monitor for the left button's down, drag and up, which passes every event on. On a press in the table it finds the row under the pointer and publishes its ID in `TabListPress`, an observable the rows read, unless the press is on one of the row's buttons: the speaker, while it shows, and the close or − button at the trailing end. Their frames come from the row's own metrics (`TabRow`'s constants and whether the tab plays or is muted), not from a hit test into SwiftUI. A Today tab's row, a pinned tab's, a split's and "New Tab" draw at 0.99 of their size about their centre while theirs is the pressed row, pill and content together. A folder's row doesn't, as in Arc. A drag of more than 4 pt, the release, or a drag entering the table clears it. The size changes at once, with no animation of Clair's own, so Reduce Motion needs nothing more.

*As measured (task 1.1):* Arc draws a pressed tab's row, and "New Tab", about 1 pt narrower each side, 0.99, within two frames of the press, and back within three of the release.

*As built (task 1.4):* the spike's monitor shrank the pressed row (422 → 418 px) and left the click, the double-click, the drag and the row's buttons working.

- **Alternative: a gesture on each row.** A zero-distance drag gesture beside `.onDrag` and the taps wasn't tried: the monitor needs none and serves D12 too.

### D9. A row dropped on a tab's row makes a split

Arc makes a split when a tab is dropped on the middle of another tab's row (`arc-reference/screenshots/drop-on-tab.jpg`, `drop-side.jpg`).

- **The zone:** the middle half of the target's row (D6).
- **The side:** the half of the sidebar the pointer is in. Leading of the middle, the dropped tab is the leading pane; trailing of it, the trailing pane. Either way the dropped tab is focused and the window shows the split.
- **The preview:** while the drag is in the zone, the target's row draws as the split row it would become, from `SplitRows`' chips: the chip on the pointer's side is filled with the accent color, where the dragged tab will go, and the other is the row's tab, faint. The coordinator publishes the target's ID and the side in `TabListDropState`, an observable the rows read, as the press. No line or band shows.
- **The pairs:** a Today tab dropped on a Today tab's or a pinned tab's row, and a pinned tab or favorite dropped on a Today tab's row. These are the pairs Split with Tab › makes (`add-split-view` D9), and they give what that gives: a Today split row, a pinned tab keeping its row.
- **No split, so the place is the nearer gap:** onto a split's row or a row whose page is in a split, from a split's row or a folder, of a pinned tab or favorite onto a pinned tab's row, and of a tab onto its own row. Incognito and guest windows have no pins, so only Today pairs arise there.

`SidebarDropTarget` gains `.split(onto:side:)`, naming the target's tab or pin, and `drop(_:on:)` calls the existing `split(tab:with:side:)`, opening a closed pin's page first (`whenPinOpens`). `ClairHost.h` doesn't change.

`TabListDropPlace` decides whether a pair is accepted, so the table, the preview and the tests share it.

Where Arc differs, and Clair doesn't follow:

- **A Today tab dropped on a pinned tab** makes a pinned split in the pinned tab's place in Arc. Clair has no host call for that, and a split with a pinned tab is a Today split everywhere else (`split-view`, "A split with a pinned tab or favorite").
- **A tab dropped on a split's row** adds a pane in Arc, under a band. Clair's splits have two panes.

*As probed (task 4.1):* Arc makes a split of every pair D9 accepts, and of a pinned tab dropped on a pinned tab too. A pinned tab or favorite dropped on a Today tab leaves the pinned section or the grid for the Today split; a Today tab dropped on a pinned tab, in a folder or not, makes a pinned split in the pin's place. Clair keeps each pin and favorite where it is and makes a Today split, as Split with Tab › does, and makes no split of two pinned tabs, which would need the pinned split host call that Arc's other cases need too.

- **Alternative: moving the pins as Arc does.** Unpinning a dragged pin, or pinning a dropped Today tab into a pinned split, makes a drop do more than Split with Tab › does, and the pinned split needs a host call Clair doesn't have.

- **Alternative: a follow-up change.** The drop places, the row's states and the Arc probe are all being built here, so it would repeat them.
- **Alternative: the accent band on the target's row.** It doesn't say which side the tab will take.

### D10. Checking against Arc

- **Animation:** `tests/probe/record.sh` records Clair opening and closing a folder and pressing a row at 60 fps, compared with `arc-reference/README.md`'s tables.
- **Drops:** `build/probe/bin/drag` with `shots:` sweeps a dragged row down each kind of row in 2 pt steps in Clair, compared with the `drop-*.jpg` frames.
- **Look:** Clair is captured at 2 px per point in Light Mode with the probe and compared with:
  - `ship-plain-ungoogled-build`: `window.jpg`, `window-inactive.jpg`, `tab-hover-tooltip.jpg`, `folder-expanded-hover.jpg`, `drag-row-lifted.jpg`, `drag-into-folder-dropped.jpg`;
  - `add-tab-folders`: `folder-closed.jpg`, `folder-closed-selected.jpg`, `new-folder-inline.jpg`, `drop-on-folder.jpg`, `drop-below-last-tab.jpg`, `drop-below-last-tab-after.jpg`, `drag-out-above.jpg`, `close-this-folder.jpg`;
  - `add-split-view`: `pinned-split-shown.jpg`, `today-split-hover.jpg`;
  - this change: every file in `arc-reference/screenshots/`.
- **Before and after:** the same captures of `main`'s Clair, to show no row moved.

### D11. Tests

- **Unit:** `TabListChange` (a folder opening and closing, one that lists open tabs while closed, the section collapsing with a selected tab, a tab added during a toggle, a Space change); `TabListDropPlace` (every cell of D6's table, the pairs D9 accepts and refuses, each side); and the press (which rows shrink, which select).
- **Runtime suite:** unchanged tests must pass, apart from `FoldersTests`' drags onto an open folder's row, which aim at its lower half. The rows keep `clair.tabRow`, `clair.pinRow`, `clair.folderRow`, `clair.splitRow` and `clair.newTabRow`, and the table carries `clair.tabList`. New tests open and close a folder and check the rows listed after the animation, and drop a Today tab on a Today tab's row and check the split's row.

### D12. A tab is selected on the press

Arc selects a tab when the mouse button goes down on its row, and opens or closes a folder, or the command bar from "New Tab", on release.

The press monitor of D8 does it: on a press on a Today tab's row, a pinned tab's, or a split's chip, outside the row's buttons as D8 tells them, without Control, it calls what the row's or the chip's click calls now. Those rows lose their `onTapGesture`. A folder's row and "New Tab" keep their click, which acts on release.

It follows that a drag of a row selects its tab first, as in Arc, and that a double-click to rename selects on its first press, as it does now.

The table's coordinator tells each row's kind and ID from the row model, so it needs no hit test into SwiftUI: for a split's row, the chip is the half of the row the pointer is in.

- **Alternative: a press gesture on each row.** It would compete with `.onDrag` and the double-click, which the monitor leaves alone.

### D13. The favorites drop zone forgives an overshoot

In Arc a drag counts as over the drop zone up to about 10 pt above its box, so the zone is targeted the moment it opens, with the pointer just above the Space header (`arc-reference/screenshots/favorites-overshoot.jpg`).

The zone's `FavoritesDropArea` reaches 10 pt above its box. It applies to the drop zone only (`show-favorites-drop-zone`), not to the grid or the dismissable box, which weren't measured.

Task 6.1 first checks where Clair's pointer is when the zone opens, since Clair's header and zone may not sit exactly where Arc's do.

### D14. The whole sidebar becomes AppKit, as the first part of the window

"The sidebar" is everything `SidebarView` draws in its own view tree. After phase 8 none of it is SwiftUI, and `SidebarView` is gone.

The owner plans to write the whole main browser window in AppKit. So what this change builds that isn't the sidebar's alone is built for the window: named without "sidebar", kept apart from the sidebar's files, and free of anything that assumes it sits in the sidebar.

What stays SwiftUI after this change, for later changes:

| Part | Where |
|---|---|
| The page toolbar and the pane headers | `PageToolbar.swift` |
| The command bar | `OverlayViews.swift`, `CommandBarModel.swift` |
| Find, toasts, notices, infobars, the crashed page | `OverlayViews.swift`, `NoticePopup.swift` and the views beside them |
| Peek's controls | `PeekViews.swift` |
| The page's split drop zone and dragged card | `SplitViews.swift` |
| The tab switcher | `TabSwitcher.swift` |
| The Site Control Center, the downloads list, the icon picker | their popovers |
| Dialogs, Settings, About | their windows |

- **Alternative: AppKit containers with SwiftUI content,** as Arc is built and as phase 1 leaves the list. The owner chose AppKit throughout: one way to handle the mouse, drags and animation, and no bridges between the two.

### D15. Phases, one pull request each, the root last

| Phase | Moves to AppKit | Groups |
|---|---|---|
| 1 | The list's container, with the new behavior | 2 to 7 |
| 2 | Foundations and the comparison tooling (D16, D23) | 8 |
| 3 | The list's rows (D17) | 9 |
| 4 | The Space header, the pager and the New Space form (D18) | 10 |
| 5 | The favorites (D19) | 11 |
| 6 | The top row, the URL field, the extensions, the incognito badge (D20) | 12 |
| 7 | The footer and the update banner (D21) | 13 |
| 8 | The sidebar's root, and the cleanup (D22) | 14 |

Until phase 8 the root is still `SidebarView`, and each AppKit section sits in it through an `NSViewRepresentable` that reports its size, as `TabListTable` does from phase 1. Each phase deletes the SwiftUI it replaces, so nothing is kept twice. Phase 3 needs 2. Phase 5 needs 3: it removes the poll that closes the favorites' drop zone, and only a drag that starts in AppKit, as the rows' do from phase 3, reports its end. Phases 4, 6 and 7 depend on neither and may go in any order after 2. Phase 8 needs them all.

- **Alternative: the root first,** with each SwiftUI section in a hosting view under an AppKit root. The state the sections share through `SidebarView` (the sidebar's hover, the favorites' drop zone, the heights, the controls' frames) would have to be lifted out before any section is converted, and hosting views would be sized by Auto Layout, which is where SwiftUI in AppKit is least predictable.
- **Alternative: one pull request.** About 5,000 lines of views with no point at which it could ship or be compared.

### D16. Foundations, for the window

New files go in `native/ClairUI/` beside the others, with no new folder, and none is named for the sidebar:

- **Observation.** A view reads the model in one `update()` and is called again when what it read changes, with `withObservationTracking` re-armed after each change, as `BrowserRootView.observeModel` does. A helper holds the re-arming, coalesces changes into one update per run loop turn, and stops when the view leaves its window.
- **Colors.** `SidebarFill`, `PinFill` and `IconColor` gain `NSColor` forms that resolve for a view's `effectiveAppearance`, with the same values; views redraw in `viewDidChangeEffectiveAppearance`. The SwiftUI forms stay while SwiftUI views use them.
- **Metrics.** The constants the views share (`TabRow.pitch`, `TabRow.pillHeight`, the insets, `FolderRow.indent`, `SpaceHeaderView.height`…) move to one namespace that both the SwiftUI views that remain and the AppKit ones read.
- **Hover.** A tracking-area helper that reports the pointer entering and leaving, and drops the hover when the view moves from under a resting pointer or its window stops being key. The icon buttons keep theirs without key, as the SwiftUI ones did.
- **Buttons.** `IconButtonView`, an `NSControl` with `IconButton`'s sizes, chrome, glyph weights, hover and pressed states and dimming while the window isn't key; a menu button form for `IconMenu`.
- **Text.** Labels are `NSTextField`s that truncate at the tail, in the system font at the sizes the SwiftUI views use, with a cell that draws from the frame's edge.
- **Menus.** `RowClickCatcher.CatcherView.menu(_:target:)` becomes a builder any view can call from `menu(for:)`, and `RowClickCatcher.Item` its item type, under a name that isn't a row's. The catcher itself stays for the SwiftUI views that use it.
- **Tooltips.** `TooltipCenter` gains an entry for an `NSView`, with the text, the shortcut and the delay `.tooltip` takes.
- **Accessibility.** Each view sets the identifier, label, role and selected state its SwiftUI form has. The identifiers are the 55 or so the sidebar's files set today (`clair.tabRow`, `clair.spaceHeader`, `clair.urlField`…); D23's comparison lists them.
- **SwiftUI wrappers.** An AppKit control that a SwiftUI view still uses gets an `NSViewRepresentable` under the SwiftUI view's old name, so its call sites don't change. Each wrapper says which SwiftUI parent keeps it alive, and goes when that parent is rewritten.

The Xcode project lists no source file by name, so a new file needs no project edit; task 8.1 confirmed it with the first file.

*As built (tasks 8.1 to 8.4):* `ViewObservation`, `Fills`, `Metrics`, `HoverTracker`, `TextLabel`, `MenuBuilder` and `IconButtonView`, one file each. What they found:

- **A view's `visibleRect` reaches beyond a view that doesn't clip,** and a tracking area with `inVisibleRect` with it, so `HoverTracker` tracks the view's bounds within it. Its handlers need the Objective-C names `mouseEntered:` and `mouseExited:`.
- **`HoverTracker` keeps no reference to its view's window** (found in phase 5). It listens to every window's key changes and picks its view's. While a window is being freed, its views can still update (the Space header's hover ending hides its More button), and a weak reference to that window then aborts Clair.
- **`withAlphaComponent` on a system color keeps it as it is in the appearance current at the call,** so the fills resolve it in the provider of a dynamic color. `Color.primary.opacity(x)` is the label color with its own alpha times `x`. `IconColor` only ever gave `NSColor`s and needed no new form.
- **A label draws as SwiftUI's `Text`, with no offset:** pixel for pixel in the fonts and weights the sidebar uses, truncated or not, in Light and Dark Mode, but for an emoji, which sits a fraction of a pixel away.
- **A symbol's `size` is rounded up to whole points,** so `IconButtonView` centers it by its alignment rectangle's width. AppKit smooths a symbol's edges a little differently from SwiftUI, however it's drawn: by at most 34 of 255 on a few pixels of some glyphs.
- **A disabled SwiftUI plain button is drawn at half opacity, on top of its gray, and a pressed one at 0.75 with its background;** the hover stays during a press that leaves the button.
- **A wrapped button's label that isn't a symbol** (the reload crossfade, the downloads ring, the speaker, an extension's icon) is hosted in the button until its phase. `IconMenu`'s SwiftUI items open as an `NSHostingMenu`. A hosted label rounds to whole pixels for itself, so it can sit half a point off where its button starts on a half point: the speaker, in some rows (until phase 3), and the reload glyph in a split's pane headers (until phase 6). A pressed row's × keeps its size until phase 3, since SwiftUI's `scaleEffect` doesn't scale an AppKit view.
- **An AppKit view takes a click but doesn't keep it from the gestures of the SwiftUI views around it:** a folder's − also toggled the folder. A wrapped button has an empty tap gesture, which wins over its row's.
- **SwiftUI sets an `NSControl`'s `isEnabled` from its environment,** after `updateNSView` too, so a wrapper says it with `.disabled` and reads `context.environment.isEnabled`.
- **A button acts on the first click in a window that isn't key** (`acceptsFirstMouse`), as a SwiftUI button does.
- **The menu builder's item type is `MenuBuilder.Entry`,** since `SplitLogic` has a `MenuEntry`.

### D17. The rows become cells, and the table takes the mouse

Each kind of row is an `NSTableCellView` subclass: a Today tab, a pinned tab, a folder, a Today split and a pinned split, and the boundary row with the divider and "New Tab". Each draws what its SwiftUI row draws: the favicon or its spinner, the speaker growing and fading in over 0.25 s, the title or the rename field, the Peek badge, the close or − button on hover, the active pill with its shadow, lighter while the window isn't key.

With no hosting view in the way, the table handles the mouse itself, and phase 1's bridges go:

- **Drags:** the table's `mouseDragged` starts the session that the press monitor starts from phase 1 (D5).
- **The press:** the table's `mouseDown` selects and sets the pressed row, in place of the event monitor (D8, D12). `TabListPress`' observable goes.
- **Clicks:** the double-click to rename, the middle click and the context menu are the table's (`mouseUp`, `otherMouseUp`, `menu(for:)`). `RowClickCatcher` leaves the rows.
- **The split preview and the band** are a cell's state and a view of the table's. `TabListDropState` goes.

`TabListChange`, `TabListDropPlace` and the press function are unchanged: they were written without SwiftUI.

A drag that starts in AppKit reports its end (`draggingSession(_:endedAt:operation:)`). Once the tiles' drags do too, in phase 5, the 100 ms poll of the mouse button that closes the favorites drop zone goes, which is why phase 5 follows this one (D15).

*As built (group 9):* `TabListCell` with its subclasses `TabCell`, `PinCell`, `FolderCell`, `SplitCell` and `BoundaryCell`. `TabList` works out a `TabListTable.Row` for each row, with the `TabListContent` its cell shows, so every value the rows read is read in its body. `TabListPress` is now a namespace for the press function. What it found:

- **The table is its rows' hit view,** but for a row's buttons and its rename field, so a press, its release and its drag reach the table even when the row's view goes meanwhile. The whole row is the table's for the other buttons and a Control-click, as `RowClickCatcher` had it.
- **The table calls `doubleClick(at:)` itself on the second release,** not through `doubleAction`: its own `mouseDown` replaces the table's.
- **Only "New Tab" takes the click that brings the window forward,** as the SwiftUI button did; a row's own buttons do too.
- **A plain `NSView` says it's disabled** to accessibility, and reads its role out as "unknown": `ElementView` says neither.
- **A symbol that's drawn again can come out a pixel narrower,** and its tint filled the whole box in the lifted row's image. `SymbolView` draws it for the screen's pixels, on its own.
- **An editable field is placed by its alignment rectangle,** which is what SwiftUI sized.
- **A hover can't begin while a button is down** (`HoverTracker`): rows that update during a drag took the pointer passing over them for a hover.
- **`NSTableView` has no `draggingEnded(_:)`,** so calling its form from an override crashed Clair on Esc during a drag, from phase 1 on.
- **An open menu is the table's child** in the accessibility tree, where it was the row's, and the group around each row, its hosting view, is gone.
- **The speaker's spring** is `SpringProgress`, laid out a frame at a time, since it moves the title as it grows.

### D18. The Space header, the pager and the New Space form

- **The pager** holds the page of the Space shown and, during a slide, the one sliding out, and moves both with the spring `SpacePager.slide` has (0.08 s, critically damped), from `model.spaceSlide`. The outgoing page takes no events and is hidden from accessibility, as now.
- **A page** is the header over the table. The table's `TabListTable` wrapper goes: the page owns the table directly.
- **The header** draws the icon, the name, the chevron that slides the name aside on hover, and the More button; edits the name in place; opens its menu; and is a dragging destination that shows the band (D7), in place of `PinningDropDelegate`.
- **The New Space form** takes the pager's place while it shows, with its name field, icon field, profile pop-up, illustration and buttons. The icon picker it opens stays SwiftUI in its popover.

*As built (group 10):* `SpacePagerView`, `SpacePageView` (`SpacePager.swift`), `SpaceHeaderView` and `NewSpaceFormView`, shown in the SwiftUI sidebar by the `SpacePager` wrapper until phase 8. `TabList` is no longer a view: it works out a `TabListTable`, which the page hands to the table's coordinator. `ProfilePopupButton` is the form's pop-up, and Manage Spaces shows it through the `ProfilePopup` wrapper. What it found:

- **The slide is a Core Animation spring** with SwiftUI's response and no bounce, added to each page's position, so both pages sit where they end and the pointer meets the new Space's rows at once. A timer, not the animation, ends it: a window out of sight may never run the animation to its end.
- **The header keeps its hover in a window that isn't key,** as SwiftUI's did, and so does the icon buttons' hover. Its top 32 pt takes the press and never moves the window; the 4.5 pt below it does, as the rest of the sidebar's empty room.
- **The chevron turns in a layer of its own,** about the middle of its 12 × 32 pt box, as SwiftUI turns an image; a turn from one matrix to the other would shrink it on the way, so it's animated frame by frame. It turns only when the collapse changes in the Space shown, which is when SwiftUI's `withAnimation` ran.
- **SwiftUI's "Done" is a text button,** not an `NSButton`: the text's own size, the secondary grey, the label colour while pressed.
- **A disabled SwiftUI button draws the accent colour grey:** about 49% white at 31% opacity, under the button's half opacity, in Light and Dark Mode.
- **The dashed squares are SwiftUI's continuous rounded rectangles,** whose dashes start where SwiftUI's do; `NSBezierPath`'s start elsewhere.
- **An emoji sits on the system font's line,** which is shorter than the emoji font's: drawn on its own line, it came out a point lower.
- **Text fields' carets fade as they blink,** so `sidebar-state.sh` keeps the test copy's caret on, in its own preferences.
- **Constraints anywhere in the window turn on Auto Layout for all of it.** Then a view whose frame moves twice in one layout pass asks for another pass, and AppKit throws once there are more passes than views. A pinned tab's row did that while Back to Pinned URL was hovered, and crashed Clair as soon as the header's icon field, which used constraints, was always in the window. The row now places its title once, and the icon field lays itself out by hand.
- **Esc cancels the form from any of its controls,** as SwiftUI's exit command did: the icon button and the profile pop-up pass it on.

### D19. The favorites

One AppKit view that places its tiles as `FavoritesLayout` does. Tiles, split tiles, the "Drag to add Favorites" box and the drop zone are AppKit views.

That view is the drag source and destination: tiles make room for a dragged item, a row dragged in shows as the tile it would become, and the drop zone opens when a drag goes above the Space header, with D13's overshoot. `FavoritesDropArea`, `FavoritesDropView`, `FavoritesDropTrigger` and `DraggedTile`'s SwiftUI rendering go; the tile image is drawn by the tile view itself.

*As built (group 11):* `FavoritesView` (the section and the drags), `FavoriteTileView` (a favorite's or a favorited split's tile) and `FavoritesBoxView` (the box and the zone). Until phase 8, `SidebarView` shows the view through the `Favorites` wrapper: in its stack for the grid and the box, and over the sidebar's top while no favorites show, since a drag anywhere above the Space header opens the zone. What it found:

- **The zone and the room are the window's state.** Whether the zone is open and the slot a drag would take are `BrowserWindowModel`'s, so SwiftUI's stack and the AppKit view change in the same update.
- **The poll is gone.** The table and the favorites post `SidebarDragItem.dragEnded` when their drags end, dropped or not, and every window's favorites close the zone. A drop on the zone keeps it open until the new favorite arrives (or a second passes), so the Space header doesn't jump up and back down.
- **The tiles make room a frame at a time,** with `.snappy(duration: 0.15)`'s spring (`SpringProgress`, which now takes a length), since a slot opening can change every tile's width.
- **SwiftUI rounds each view where it was laid out,** before any rounding of the views around it, to the window's nearest pixel, half a pixel going down or to the trailing side. A tile laid out at 154⅔ pt is drawn from 154.5, but its globe goes where 154⅔ puts it. `FavoritesView` gives each tile its unrounded frame for that (`FavoriteTileView.layoutFrame`).
- **The tile a drag shows over the favorites** was an `ImageRenderer` image. Its shadow is a Core Graphics shadow with a 1 px offset and a 6.5 px blur, and its size is whole pixels, as that image's was. `ImageRenderer` draws a symbol a little differently from SwiftUI's views, so the globe in it differs slightly.
- **The tile's Peek badge** is a row's, scaled to 0.75 as `scaleEffect` scaled it.
- **SwiftUI reports an image's inked box as its frame,** as the box's star shows.
- **The edges of shapes** (the shown tile's ring, the box's border and its star's circle) are smoothed a little differently by SwiftUI than by Core Graphics, on their edge pixels only.
- **A tile takes the click that brings its window forward,** as SwiftUI's did, unlike the list's rows.
- **In a narrow sidebar the box's message has room for two lines,** and SwiftUI cut it there with "…": `CentredText` does the same when given a height.
- **An open menu is the tile's child** in the accessibility tree, where it was its click catcher's.
- **Main kept the first drag's tile image** for every later drag of the same slot size, so a second row could show the first one's icon. The view draws it again for each drag.

- **Alternative: an `NSCollectionView`,** as this decision first planned. The grid lays itself out again whenever a slot opens: four tiles and a dragged one become two rows of three, so every tile moves and changes width. A collection view's drop gap assumes the other items keep their size, it starts drags of its own, its items are view controllers, and it expects to sit in a scroll view. A plain view does this with less code.

### D20. The top row, the URL field and the extensions

The sidebar toggle, back and forward with their history menus, reload with its hover, the URL field with its buttons that fade in while the pointer is over the sidebar, the pinned extensions' row, and the incognito badge.

`URLField`, `IconButton`, `SplitButton` and `ToolbarExtensionButton` are also the page toolbar's. Each is one AppKit view; `PageToolbar` and `SiteControlCenter`, still SwiftUI, show them through wrappers (D16). Their sizes in the toolbar are checked in D23's comparison too, with the toolbar on.

The top row's empty space stays the window's title bar: `TitleBarAreaView` is already AppKit and becomes the row's background directly.

*As built (group 12):* `SidebarTopView` stacks `TopRowView` (a `TitleBarAreaView`), `URLFieldView`, `PinnedExtensionsView` and `IncognitoBadgeView`. Until phase 8, `SidebarView` shows it through the `SidebarTop` wrapper, which also passes the controls' frames on to `AnchorFramesKey`. The controls the toolbar shares are `HistoryButtonView` (back and forward), `ReloadButtonView`, `SplitButtonView` and `ExtensionButtonView`; the toolbar shows them through `IconButton`'s `.historyMenu`, `ReloadButton`, `SplitButton` and `ToolbarExtensionButton`. `HistoryButtonCatcher` and `MenuAnchor` are gone. What it found:

- **The toolbar never showed the URL field.** It draws its own host, so `URLField` needed no wrapper; the two share only the list of permission indicators (`URLFieldView.indicatorSymbols`).
- **SwiftUI lines an image's alignment rectangle up with its frame.** Most symbols' rectangles start at the image's edge, but the not-secure lock's starts half a point in, so it's drawn half a point further out than `SymbolView.place` would put it.
- **The extension icons match SwiftUI only when a layer scales them.** Drawn in `draw(_:)`, even with high interpolation, a 32 px icon scaled to 36 px came out up to 36 of 255 different on its edges; as a layer's contents it's the same, pixel for pixel.
- **A view taken out of its window, even for a moment, loses the press it tracks.** The extension row re-added its tiles in order on every update, and the window becoming key on the press that clicked a tile is an update, so that first click did nothing. The row now moves its tiles only when their order changes.
- **The field keeps the buttons' trailing room whenever the tab has any indicator,** also a blocked permission, which it doesn't draw, as SwiftUI's did; the text ends 7 pt earlier then.
- **SwiftUI's capsules have continuous corners,** like its rounded rectangles: the badges' fills are drawn that way.
- **A view that starts hidden needs its hover tracked again when it's shown:** the not-secure lock showed no tooltip until it did, in `viewDidUnhide`, as the icon buttons do.
- **AppKit lists a popover in the accessibility tree under the view it hangs from,** if that view is an element, and otherwise at the end of the nearest one around it. The Site Control Center hangs from a view after the field's buttons that's an element while it shows, so it's listed where SwiftUI listed it.
- **An open menu is its button's child in the accessibility tree:** the history menus, the split button's and an extension's, where SwiftUI's catchers listed them elsewhere.
- **`docs/native-window.md` names none of these views:** since #343 the page no longer lists each feature's files, so the phase left it as it is.
- **The reload glyph in a split's pane headers** is now a `SymbolView` in the button, as every other glyph is, not a hosted SwiftUI view that rounds to whole pixels on its own. In every window size tried, the panes' headers started on whole points, where both drew it in the same place.

### D21. The footer and the update banner

- **The footer:** the downloads button with its progress ring and dot, anchoring the downloads list's popover (the list stays SwiftUI in it); the Space switcher with its items, hover and reorder drag; and the plus button with its menu.
- **The update banner:** the pill, the waiting card and the complete card, with their slide of 15 pt and fade, opening upward over the list.
- **The line** above the footer or the banner while the list scrolls.

*As built (group 13):* `SidebarFooterView` holds `DownloadsButtonView`, `SpaceSwitcherView` (`SpaceSwitcher.swift`) and the plus button, an `IconMenuButtonView`; `UpdateBannerView` holds the waiting card and the complete card. Until phase 8, `SidebarView` shows them through the `SidebarFooter` and `UpdateBannerSlot` wrappers. `SidebarFooter` passes the downloads button's frame on to `AnchorFramesKey`, and `UpdateBannerSlot` keeps the slot's slide and fade, which is the root's (D22). The downloads list stays SwiftUI, in an `NSPopover` that hangs from a view at the button's place, as the Site Control Center does from the URL field. `SpaceReorderDrag`, still SwiftUI, moved to Manage Spaces, its only user. What it found:

- **SwiftUI's stack puts the switcher in the middle** of the room between the two buttons, with at least 2 pt on each side. Its items are 36 pt wide and overlap by 2 pt. When they don't fit, they narrow, all by the same amount, down to 14 pt. Past that, the strip runs on and pushes the plus button out past the sidebar's edge. `SpaceSwitcherLayoutTests` holds the widths measured on `main`. With nine Spaces in a 228 pt sidebar, SwiftUI put the second item half a point to the left of where the nearest pixel would be; every other item, and every other count, lands on the nearest pixel.
- **The cards grow above the banner's slot,** so the banner's view is taller than its slot. Only the cards take clicks; the room above them is the list's, and the slot's bottom moves the window.
- **SwiftUI read the waiting card's title as one text the size of the whole card,** and the complete card's title at its unrounded place. Each card has an element for its title that says the same.
- **A symbol is drawn upside down in a flipped view** unless the drawing flips it back, as the downloads glyph does.
- **An emoji in the switcher sits on the system font's line** with no extra raise, unlike the New Space form's cards, which sit half a point higher. The dot and the emoji go to the pixel nearest where they'd be in the item's unrounded frame, not its rounded one.
- **SwiftUI's `minimumScaleFactor` tries smaller font sizes 1% at a time,** down to 85%, and keeps the first that fits: in a 180 pt sidebar the pill's title is at 85%, though 86% nearly fits. A smaller size isn't a scaled drawing, since letters sit further apart at small sizes, so each size is measured. The shrunk title still sits about 0.2 pt left of `main`'s.
- **SwiftUI can lay a view out before it has a width.** A label given a negative size then crashed Clair, so the cards' text skips a room that's empty.
- **SwiftUI hides views at zero opacity from VoiceOver:** the downloads and plus buttons are hidden while the New Space form shows.
- **The update banner's states are checked against a real update:** `sidebar-state.sh --update waiting` makes a copy of the app that trusts the test-only key, and the page server offers it a test copy of Clair with a newer version through `CLAIR_TEST_FEED_URL`.

### D22. The root

`SidebarViewController`'s view replaces `NSHostingView<SidebarView>` in `BrowserWindowController`. It stacks the sections with the paddings `SidebarView` has, and takes over what `SidebarView` holds between them:

- **The sidebar's hover,** which shows the URL field's buttons and Clear, from one tracking area.
- **The window drag** from its empty areas, in place of `WindowDragGesture`.
- **The favorites' drop zone:** the root is the dragging destination above the Space header that opens it.
- **The controls' frames** for popovers and bubbles: each control reports its own frame, in place of `AnchorFramesKey`, and `BrowserWindowController.controlFramesChanged` gets the same dictionary.
- **The banner's slot** animating in and out.

Then `SidebarView.swift`'s SwiftUI, the wrappers no SwiftUI view uses, `RowClickCatcher` if nothing uses it, and the SwiftUI forms of the colors that nothing reads are deleted.

*As built (group 14):* `SidebarViewController` (`SidebarViewController.swift`) and its view, `SidebarRootView`. The window builds the controller before it can be the sections' actions, so `start(actions:)` builds the sections afterwards. `SidebarView.swift` is gone: `SidebarActions`, `TabList`, `RowClickCatcher` and `DownloadsList` each have a file of their own, `ExtensionIcon` moved to the Site Control Center, and `AnchorFramesKey` to the page toolbar, its only user. The `SidebarTop`, `Favorites`, `SpacePager`, `SidebarFooter` and `UpdateBannerSlot` wrappers are gone. What it found:

- **The favorites' view is the drop zone's opener,** as in phase 5, rather than the root: while the profile has no favorites, the root lays it over the sidebar's top, down to the Space header, above the top section, so that drags reach it there. AppKit sends a drag to the view under the pointer, so the root itself would have to pass it on.
- **The slot slides as SwiftUI's stack animated it:** the list gives the slot its 32 pt, and takes it back, along SwiftUI's ease-in curve over 0.12 s (`EasedProgress`), while the banner's view moves 15 pt and fades with the same progress, keeping its last banner as it slides out. Each time the slot comes back it holds a new banner view, as SwiftUI made one, so no card fades from the last one. As it slides out, the banner draws under the list, as SwiftUI drew a view it was removing, so the rows that take its room back show over the fading card.
- **SwiftUI's hover lasts in a window that isn't key,** so the root's does too.
- **A press that no section takes goes up to the root,** through the sections' own empty room, and moves the window, also on the click that brings the window forward.
- **VoiceOver and XCUITest find what's under a point with `hitTest(_:)`,** then take the nearest accessibility element around the view it gives. SwiftUI's hosting view used to answer for everything inside it, so two problems only showed once it was gone, and the runtime suite couldn't click rows, the URL field or the footer's buttons. The tab list and the URL field take the clicks for all they hold, so they now do that only while AppKit finds a view for a press (`pressBeingHandled(at:)`); for any other question, the row's or the field's own views answer. And `IconButtonView`, a control without a cell, answered no accessibility hit test at all, so it now answers with itself.
- **A press on back, once a page loaded, could move the window.** In a title bar, the window server drags the window itself from the parts AppKit marks as draggable. An enabled control without a cell, as `IconButtonView` is, blocks that and a disabled one doesn't, but AppKit works the area out again only when a view in the window is hidden or shown. So back, disabled when the window opened and enabled once a page loaded, still let a press drag the window, often enough to fail `compare.sh` twice. SwiftUI's hosting view had kept the area current. The button now hides and shows its content whenever it's enabled or disabled, which has AppKit work the area out again.
- **The controls' frames** are the top section's and the footer's, each converted to the root's coordinates whenever either section lays out or the root moves them.
- **No file of the sidebar imports SwiftUI** but for the toolbar's wrappers (`IconButton`, `ReloadButton`, `SplitButton`, `ToolbarExtensionButton`, `TitleBarArea`) and the shared `Fills` and `Tooltip`. The downloads list and the Site Control Center make their own hosting controllers. The dashed squares, the favorites' box border, the selected tile's ring and the dragged tile drew SwiftUI's continuous rounded rectangle; `CGPath.continuousRoundedRect` draws the same path, element for element, also where the corners are too big for the box.

### D23. Proving nothing moved

Phases 2 to 8 change nothing a person can see, so each is checked against `main` by machine:

- **`tests/probe/sidebar-state.sh`** puts a test copy in a fixed state: Today tabs, pinned tabs, an open and a closed folder, a Today split and a pinned split, two favorites, a second Space, a playing tab and a renamed tab.
- **`tests/probe/compare.sh`** launches `main`'s build and the branch's, each in that state, captures the sidebar in a list of states (at rest, a row hovered, a row pressed, the window not key, a folder closed, the pinned section collapsed, a rename open, the toolbar on, Dark Mode), and reports for each pair the pixels that differ (`measure diff`, a new subcommand) and the accessibility identifiers, labels and selected states that differ (`probe.sh send tree`).
- **The bar:** no pixel differs by more than the capture's noise, and no identifier, label or selected state differs. A difference that's kept is listed in the pull request with its reason.

Animations are compared by recording (`record.sh`), as in phase 1.

*As built (task 8.5):* `compare.sh` runs in Light Mode, Dark Mode and with a narrow sidebar, and also compares the elements' frames, types and values. Two captures of `main` differ by at most 2 of 255 in any pixel, which is the noise it allows. It found that a rename in place leaves `main`'s sidebar without hover until Clair is activated again, so the state is restored by a second launch and the rename is captured last. The tone plays to no device, since a real one makes macOS ask about the microphone for each build.

## Risks / Trade-offs

- **Volume:** about 5,000 lines of tuned views are rewritten, and any of them can come out a pixel or a state wrong → D23's comparison runs for every phase, and each phase is small enough to review and to revert.
- **Text sits differently in `NSTextField` than in SwiftUI's `Text`,** by a fraction of a point → Phase 2 settles it on one label, and the label helper carries the offset once.
- **Two forms of a color, a metric or a control drift apart while both exist** → One namespace holds the values (D16), and each phase deletes the SwiftUI it replaces.
- **The runtime suite reads the accessibility tree** → D23 compares the identifiers, labels and selected states, and each phase runs the suite's classes that drive its views locally.
- **Phase 1's bridges are written and then removed in phase 3** (the press monitor, two observables) → They're small, the spike already wrote them, and the logic beside them is kept.
- **The page toolbar's layout shifts when its controls become wrapped AppKit views** → The wrappers report the SwiftUI controls' sizes, and D23's states include the toolbar.
- **The window's later rewrite wants different pieces than the sidebar needed** → D16's pieces are the ones every part needs, and nothing sidebar-shaped goes in them.

- **The synthetic drags in `FoldersTests` and `NativeWindowTests` fail against the new drop code** → The probe drags rows by hand first.
- **Reordering gets harder, with a split zone in the middle of every tab's row** → The zones are Arc's, and the line or the preview always shows which the drop will be.
- **A split made by accident, by a drop meant as a reorder** → Separate Tabs undoes it, and the preview is the warning.
- **Selecting on the press changes what a drag does:** dragging a row now shows its page. → It's Arc's behavior, and the runtime suite's row drags and clicks are checked in tasks 3.6 and 5.3.
- **The press monitor sees every left click in the app** → It acts only on presses inside the table's visible rows, in its own window, and passes every event on. Task 5.1's unit tests cover what it ignores.
- **Hover sticks on a row that slides from under the pointer** → Rows that moved are told to drop their hover when the animation ends.
- **Many tabs** → Cells are reused, as the `List`'s are. The probe checks scrolling with 200 tabs.
- **A rename field open while rows slide** → The field's row isn't reloaded. The probe checks it keeps focus.
- **Clair's frames were about 50 ms apart in the spike's recording,** so its curve is known only roughly → Task 2.3 records again and tunes the two lengths against Arc's table.
