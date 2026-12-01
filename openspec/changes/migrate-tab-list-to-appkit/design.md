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
- Replace only the `List`, behind `TabList`'s existing row model.
- Animate folders and the pinned section with AppKit's own row animations.
- Take drops in the table, with Arc's places, line, band and split preview.
- Select tabs and shrink rows on the press, from one place that sees the mouse.
- Remove the workarounds above.

**Non-Goals:**
- Changing a row's look at rest or its menu.
- Animating any other change to the list.
- A tree data source, or anything for nested folders.
- Any change to `ClairHost.h` or the engine.

## Decisions

### D1. Only the list moves, behind `TabList`

`TabList` stays a SwiftUI view that works out its rows as now. Its `List` becomes `TabListTable`, an `NSViewRepresentable` around an `NSScrollView` and an `NSTableView` with one column. `updateNSView` hands the coordinator the new rows; the coordinator is the table's data source and delegate.

Each cell is an `NSHostingView` of the row's existing SwiftUI view, built by the function `TabList.row(_:)` is today, with no sizing options of its own. The table reuses cells, so each root view takes `.id(item.id)`: a reused cell would otherwise carry one row's `@State` (hover, the speaker) to another.

Row heights come from the row model: `TabRow.pitch`, plus `TodayDivider.height` for the boundary row while the divider shows. No row sizes itself.

The table has the plain style, no selection, refuses first responder, and has no intercell spacing, grid or header. It spans the sidebar's width, as Arc's, and the rows' 8 pt inset is padding in each cell, so a band can reach both edges (D7). The active row's pill stays the row's own.

*As built (task 1.2):* the spike's table showed every row as the `List` does.

- **Alternative: AppKit rows.** Every row would be rebuilt (the speaker's animation, the Peek badge, split chips, the rename field, tooltips, both appearances) for no gain in the animation.
- **Alternative: the whole sidebar in AppKit.** Only the list animates rows in and out. The rest works in SwiftUI.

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
- **At once**, for everything else: `reloadData`, as the `List` changes now.

The change is read from the two states, so nothing has to remember a click until the engine's update arrives.

It's also at once with Reduce Motion, when the table isn't in a window, when the Space changed, and for the page sliding out (`SpacePager`).

Rows that stay get their hosting view's root view set again, which SwiftUI diffs.

`SpaceHeaderView.collapseAnimation` still animates the chevron. The rows follow the table's timing.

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

### D5. Rows start drags; the table takes drops

A hosting view takes the mouse-down, so the table's own drag source (`pasteboardWriterForRow`) never runs. The rows keep SwiftUI's: `.onDrag` with `SidebarDragItem.itemProvider()`, in place of the `List`'s `.itemProvider`, and a preview that is the row drawn as a pill with a shadow, at the row's width (`drag-row-lifted.jpg`). The row stays where it is until the drop. The pasteboard type is unchanged (`polish-sidebar-drops` D1), so `FavoritesDropArea`, the Space header and the split drop keep working.

The double-click, hover, the buttons and `RowClickCatcher` are the rows' own and don't change. The click that selects a tab moves to the table (D12).

*As built (task 1.2):* `.onDrag` in a hosting cell starts the drag, the table's `validateDrop` and `acceptDrop` read the item and move the row, and a click, a double-click, the row's menu, its buttons and hover work as before. The favorites and the Space header still take the drag.

- **Not needed:** a pan gesture recognizer on the table that calls `beginDraggingSession(with:event:source:)`, or the table taking the clicks itself (`hitTest`) and being the drag source.

### D6. Drops and their places

The table registers for `SidebarDragItem.type` and reads the item from the drag pasteboard, as `FavoritesDropView` does. The row being moved, which `listDrop` needs as `movingPinnedRow` or `movingTodayRow`, is found by the item's ID.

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

Not observed in Arc: a pinned tab or favorite dropped on a row, and a tab dropped on a tab inside a folder. Task 4.1 probes them before the pairs are built.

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

## Risks / Trade-offs

- **The synthetic drags in `FoldersTests` and `NativeWindowTests` fail against the new drop code** → The quality checks run on the branch, and the probe drags rows by hand first.
- **Reordering gets harder, with a split zone in the middle of every tab's row** → The zones are Arc's, and the line or the preview always shows which the drop will be.
- **A split made by accident, by a drop meant as a reorder** → Separate Tabs undoes it, and the preview is the warning.
- **Selecting on the press changes what a drag does:** dragging a row now shows its page. → It's Arc's behavior, and the runtime suite's row drags and clicks are checked in tasks 3.6 and 5.3.
- **The press monitor sees every left click in the app** → It acts only on presses inside the table's visible rows, in its own window, and passes every event on. Task 5.1's unit tests cover what it ignores.
- **Hover sticks on a row that slides from under the pointer** → Rows that moved are told to drop their hover when the animation ends.
- **Many tabs** → Cells are reused, as the `List`'s are. The probe checks scrolling with 200 tabs.
- **A rename field open while rows slide** → The field's row isn't reloaded. The probe checks it keeps focus.
- **Clair's frames were about 50 ms apart in the spike's recording,** so its curve is known only roughly → Task 2.3 records again and tunes the two lengths against Arc's table.
