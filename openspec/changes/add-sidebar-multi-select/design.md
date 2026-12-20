# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what Arc does.

- **The list** is `TabListTable`, an `NSTableView` whose own selection is off (`shouldSelectRow` is false). The highlighted row is the engine's active tab, which `TabList` reads from `BrowserWindowModel`.
- **A press** is worked out by `TabListPress.effect`, pure: whether the row shrinks, selects on the press and can be dragged. It knows Control only. The table's coordinator makes the tab active on the press and starts the drag after 4 pt.
- **A drag** carries one `SidebarDragItem` (`tab:`, `pin:` or `folder:`) as a string of the sidebar's own pasteboard type. `TabListDropPlace.place` gives the place, `TabList` turns it into a `SidebarDropTarget`, and `BrowserWindowController.drop(_:on:)` makes one `ClairHost` call. The favorites, the Space header and the page's drop zones read the same item.
- **The menus** are lists of `PinsLogic.MenuItem`, pure, turned into `MenuBuilder` entries whose closures hold one ID.
- **Every `ClairHost` call names one tab, pin or folder.** The engine tells its observers of a change before the call returns (`clair_space_tabs.mm`), and the table reads the model in a layout pass.
- **Cmd+W** is Chromium's `IDC_CLOSE_TAB`, handled in the engine (`clair_browser_window.mm`); `ClairUI` never sees the key.

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.
- No second notion of "selected" in the engine: Chromium's tab strip selection stays the active tab alone.

**Non-Goals:**
- Arc's order for a drop among Today tabs, which reverses the list's.
- Arc's exact pill for a dragged selection. It's drawn from Clair's lifted row, with the count's place and size tuned beside `arc-reference/drag-between-today-tabs.jpg` in task 3.4.
- Batch calls in `ClairHost.h` for moves, unless task 1.1 finds they're needed (D5).

## Decisions

### D1. The selection is the window's state, in ClairUI

`BrowserWindowModel.selection`, a `TabSelection`: the picked rows, as `SidebarDragItem`s in the order they were picked, and the anchor. The selection the rest of the code reads is derived, `TabSelectionLogic.selected(picked:activeRow:listed:)`: the picked rows that are listed, with the active tab's row, in the list's order. A split's row is named by its first tab or pin, as a drag names it.

- **Rows that go** (a closed tab, a closed folder, a collapsed section) drop out in the derivation, so nothing has to be told. The stored set is trimmed to the listed rows whenever it's written.
- **The rules are pure:** `toggle(_:)`, `extend(to:listed:)` with the anchor and the last range, and `clear()`. They take the listed rows' IDs in order, so the unit tests need no window.
- **Alternative: Chromium's `TabStripModel` selection.** It is by index over open tabs of one strip, so it can't hold a pinned tab without a page or a folder, and Chromium acts on it in ways Clair doesn't want (its own drag, Close Other Tabs). Rejected.
- **Alternative: `NSTableView`'s selection.** The table would draw and move it by its own rules, among them selecting on the press of a row that's then dragged, and the active tab's row isn't its to select. Rejected.

### D2. The press

`TabListPress.effect` takes `command`, `shift` and whether the row is selected with others, and `Effect` gains what the press does to the selection:

| Press | On the press | On release without a drag |
|---|---|---|
| With Command, on a selectable row | toggles the row | nothing |
| With Shift, on a selectable row | extends to the row | nothing |
| Plain, on a row selected with others | nothing; the row can be dragged | ends the selection, then the row's click |
| Plain, on another row | ends the selection, then as today | as today |

- **No shrink** for a press with Command or Shift. A plain press on a selected row shrinks as any press does.
- **"New Tab" and a row's buttons** are as today, whatever is held. Control still opens the menu.
- **The table's empty space** ends the selection on the press, before the window drag that a press there starts.
- **A rename field** takes its own clicks, as today.
- **Command on the active tab's row** does nothing, whatever else is selected. Arc hands the active tab to the one other selected row, and does nothing with more; the author chose the one rule.

### D3. When the selection ends

- **By the user's press or command:** in the handlers of D2, D5 and D6.
- **By another active tab or Space:** a `ModelEffect` on `activeTabID` and `shownSpaceID` clears it. A deferred press's own activation runs after its clear, so it doesn't matter which comes first.
- **Not by a menu opening or closing,** and not by the window losing the keyboard.

### D4. What a drag carries

`SidebarDragItem` gains `.rows([SidebarDragItem])`, written to the same pasteboard type as `rows:` and the items' payloads, comma-separated, in the list's order. Every reader already goes through `SidebarDragItem(_:)`:

- **The list** takes it (D5).
- **The favorites and the Space header** take it unless it holds a folder.
- **The page's drop zones** (`SplitViews`) don't take it: they report no operation, so the pill stays and nothing opens.
- **A selected row inside a selected folder** is left out of the payload when the drag starts.
- **The image** is the lifted pill of the active tab's row, or the pressed row's when the active tab isn't selected, over a second pill's edge, with the count in a red badge. It's drawn in `liftedImage`.
- **Alternative: one pasteboard item per row,** as AppKit's multiple-item drags have. The readers would each need to gather them, and AppKit would animate the items apart. Rejected.

### D5. A drop is a plan of the existing calls

`SelectionDrop.plan(rows:target:state:)`, pure, turns the dragged rows and a `SidebarDropTarget` into the calls one row's drop makes (`pin`, `movePin`, `unpin`, `move(tab:to:)`, `favorite`, `moveFolder`), each with the index it needs once the ones before it have run. `BrowserWindowController` runs them in one turn.

- **Order:** the rows are placed in the list's order, the first at the target's index and each next one after it. A row that sits before the target in the same list lowers the index by one as it leaves, which the plan accounts for.
- **What the user sees:** the table lays out once, after the turn: one change from the first state to the last, animated as one.
- **Checked (task 1.1, 2026-12-20):** a scratch build ran `unpin(_:to:)` and two `move(tab:to:)` in one turn, on a pinned tab "A" and Today tabs "E", "D", "C", "B", each to the end of Today. The engine placed each call on the result of the one before, the list ended as planned ("C", "B", "A", "E", "D"), the table logged one change, 12 ms after the calls, and a 60 fps recording shows the first order in one frame and the last in the next, with none in between.
- **The model lags the calls.** In that turn `SpacesModel` listed the tabs as they were before the first call, after each of the three. So a plan is worked out whole from the state before its first call, as the pure function has to anyway, and nothing in a turn reads the model to place the next row.
- **A selection with a folder:** `TabListDropPlace.place` gets the tallest selected folder's height and whether any row is a tab, and answers `.nowhere` outside the pinned section, in a selected folder, and where the depth would pass `ClairMaxFolderDepth`.
- **No split:** `TabListDropPlace.Dragged` gains `.several`, which `splits(_:onto:)` never accepts.
- **Alternative: batch calls in `ClairHost.h`** (`moveItems:…`). The engine would place the rows in one step, but the contract and the overlay would grow a second copy of each move, for a result the plan already gives. Kept in reserve: task 1.1 runs a three-row plan by hand in the test copy, and if the list shows a state in between, or the engine reorders within a turn, this decision changes to the batch calls before any other task starts.

### D6. The menu

`PinsLogic.selectionMenu(_:)`, pure, takes what the selection holds (how many rows, whether all are Today or all pinned, whether a folder is among them and how tall, whether any page is open, which enables Mute as a single row's menu does, and whether all open ones are muted, whether the window shows pins, whether there's another Space) and returns the items of `specs/`. `SelectionMenus.items` gives each its closure over the rows.

- **Each command runs per row, in the list's order,** through the same `WindowActions` as a single row's, in one turn. New Folder with N Items creates the folder as `newFolder()` does and then runs the plan of D5 into it.
- **Copy Links** joins the URLs with a newline: `PinsLogic.allPins` already walks a folder.
- **The text:** Copy Links, Pin Tabs, Unpin Tabs and Close Tabs are new lookups; "New Folder with %lld Items" is one lookup with English's plural forms in the catalog.
- **Which menu:** `TabListTable.menu(for:)` asks whether the row under the event is selected with others.

### D7. Cmd+W asks the window first

`ClairWindow` gains `- (BOOL)closeSelection`, which `ClairUI` implements: with more than one row selected, it closes each selected tab as Close Tabs does and returns YES. `clair_browser_window.mm` calls it at the top of `IDC_CLOSE_TAB`, after a Peek's own Cmd+W, and goes on as today on NO.

- **This changes `ClairHost.h` and the overlay,** so the engine key: the branch builds its engine before the pull request opens.
- **Alternative: catch Cmd+W in ClairUI,** as a key equivalent of the window or by retargeting File > Close Tab. Chromium dispatches the key itself, before AppKit's menus, so ClairUI would have to get ahead of Chromium's handling for one key. Rejected for the one-line call.

### D8. The rows' look

`TabListCell` gets `isSelected`, read with the rest of the row's state in its layout pass, and draws the hover's fill for it. The active tab's row ignores it. The cells of folders, splits and named splits do the same.

## Risks / Trade-offs

- [A plan's indexes are wrong for some mix of sections and folders] → The plan is pure and tested for each pair of source and target, with rows before and after the target; task 1.1 checks the engine against it first.
- [The list draws between two calls of a plan] → Task 1.1. If it does, D5 moves to batch calls.
- [A deferred press feels slower than today's press] → It applies only to a row already selected with others; every other press is as it was.
- [The selection outlives what the user sees, after a change from another window] → It's derived from the listed rows each time (D1).
- [Restore Last Closed Tab after Close Tabs brings back one tab per use] → As in Chromium for several closed tabs. Not changed here.

## Open Questions

- Whether a selected row's fill should be the hover's exactly or a shade of its own, once seen beside the active tab's row in Dark Mode (task 2.4).
- The dragged pill's badge: its size and offset, tuned by eye (task 3.4).
