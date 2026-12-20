# Tasks

## 1. The selection's rules

- [x] 1.1 Check D5's assumption in the test copy (`tests/probe/launch-clair.sh`): from a scratch build, run three existing moves in one turn (two Today tabs and a pinned tab to the end of Today) and record the list at 60 fps. Verify that the list changes once, to the planned order, and note the result in `design.md`; if it doesn't, stop and change D5 with the author.
- [x] 1.2 Add `TabSelection` and `TabSelectionLogic` (D1): toggle, extend with the anchor and the last range, clear, and the derived selection. Verify with unit tests for each scenario of "Adding rows with Cmd+click", "The active tab's row is selected", "Selecting a range with Shift+click" and "The selection belongs to a window" in `specs/tab-selection/spec.md`.
- [x] 1.3 Give `TabListPress.effect` Command, Shift and the selected row (D2). Verify with unit tests for each row of D2's table, for "New Tab", a row's button and a rename field with each modifier, and for "What can be selected".
- [x] 1.4 Add `mouse click|rightclick … [cmd|shift|alt|ctrl]` and `mouse where` to `tests/probe/tools/mouse.swift`, with their note in `tests/probe/README.md`. Verify that `tools/build.sh` compiles it and that `mouse click 1 2 bogus` exits 2 with the usage.

## 2. Selecting in the list

- [x] 2.1 Add `BrowserWindowModel.selection` and have `TabListTable` apply the press (D2): toggle and extend on the press, the deferred release, the empty space. Verify with unit tests on the coordinator for each scenario of "A press on a selected row" and the pressing scenarios of "Ending the selection".
- [x] 2.2 End the selection when the active tab or the Space changes (D3). Verify with unit tests of the `ModelEffect` for both, and that a menu opening doesn't end it.
- [x] 2.3 Draw a selected row (D8) in every kind of row's cell. Verify with an observation test per cell kind that changes the selection and finds the fill after a layout pass, and `expectSoundLayout` unchanged for the cells.
- [ ] 2.4 Compare the fill with Arc's in Light and Dark Mode (`arc-reference/selection.jpg`), and add the state `sidebar-selection` to `tests/probe/compare.sh`. Verify with `compare.sh --states sidebar-selection`, whose pixel report goes in the pull request, and record the fill chosen in `design.md`.
- [x] 2.5 Update `specs/sidebar/spec.md`'s press in the code's comments and `docs/native-window.md` ("Where things are": the selection, its logic). Verify that every file and decision it names exists.

## 3. Dragging the selection

- [x] 3.1 Add `SidebarDragItem.rows` and its payload (D4), left out of the page's drop zones. Verify with unit tests: the payload's round trip, a bad payload refused, a row inside a selected folder left out, and the page's zones reporting no operation.
- [x] 3.2 Add `SelectionDrop.plan` (D5) and `TabListDropPlace`'s `.several` and folder rules. Verify with unit tests for each scenario of "Dropping a selection between rows", "A selection makes no split" and "A selection with a folder".
- [x] 3.3 Run the plan from `drop(_:on:)`, and take the selection on the Space header and the favorites. Verify with unit tests with a recording `WindowActions` for each scenario of "Dropping a selection on the Space header or the favorites", and that the selection ends after the drop.
- [x] 3.4 Draw the dragged pill with its second edge and count, beside `arc-reference/drag-between-today-tabs.jpg`. Verify with a unit test that the image of three rows differs from one row's and holds the count, and by eye in the test copy in Light and Dark Mode.
- [ ] 3.5 Add runtime tests to `tests/runtime/`: three Today tabs dropped between two others land in the list's order; two Today tabs dropped in the pinned section are pinned in order; a selection with a folder dropped below the divider moves nothing. Verify that they pass in `quality.yml` on the branch, and compare the three groups' durations.

## 4. The menu

- [x] 4.1 Add `PinsLogic.selectionMenu` and its strings, synced into the catalog with English's plural forms (D6). Verify with unit tests for each scenario of "The menu of selected tabs", "The menu of a selection with a folder" and "Selections in incognito and guest windows", and with `scripts/check-localization.sh`.
- [x] 4.2 Add `SelectionMenus.items` and open it from `TabListTable.menu(for:)`. Verify with unit tests with a recording `WindowActions` for each scenario of "Which menu a right click opens", "Commands act on every selected row" and "New Folder with N Items".
- [ ] 4.3 Add runtime tests: New Folder with 2 Items makes the folder with both tabs in order and its name field; Close Tabs closes the Today tabs and keeps a pinned tab's pin. Verify that they pass in `quality.yml` on the branch.

## 5. Cmd+W

- [x] 5.1 Add `-[ClairWindow closeSelection]` to `native/ClairHost.h` and call it from `IDC_CLOSE_TAB` in `clair_browser_window.mm` (D7). Verify that the branch's engine builds (`gh workflow run engine.yml -f ref=<branch>`) and its log shows the overlay compiled.
- [ ] 5.2 Implement `closeSelection` in `ClairUI`, shared with Close Tabs. Verify with unit tests for each scenario of "Closing a selection", and a runtime test that Cmd+W with two rows selected closes both and with none selected closes the active tab alone.

## 6. Integration

- [x] 6.1 Check by hand with `tests/probe/` against `specs/` and `arc-reference/`, with real Cmd+clicks and Shift+clicks: each scenario of selecting, the press held on a selected row, a drag of several rows over each kind of place, the page and the favorites, and both menus. Verify that each matches the spec, and record in `design.md` anything that differs.
- [x] 6.2 Run `tests/probe/resize-walk.sh --states` for the sidebar's states with rows selected, at 500 × 300 and a 164 pt sidebar. Verify that it reports no layout fault.
- [x] 6.3 Add a Changie fragment (New): Cmd+click and Shift+click select several tabs in the sidebar, to drag, close or group them together. Verify that it's in the pull request.
- [ ] 6.4 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit, with the engine for the branch's key published.

## Workflow follow-up

- Before the implementation pull request opens, tick the tasks, sync the delta specs and archive the change with its `arc-reference/`, all in that pull request.
- Delete the Space "probe" from the author's Arc once nothing more is compared against it.
