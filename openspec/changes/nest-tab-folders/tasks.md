# Tasks

## 1. The engine

- [ ] 1.1 Give a `Folder` a container and load, save and index nested folders (design D1), with missing outer folders, loops and folders past the limit going to the top level. Verify with a runtime test in `FoldersTests.swift` (beside `testFolderRecords`) that seeds `clair.pins` with each case and one store without nesting: the sidebar lists them as specified, and the store without nesting is saved unchanged.
- [ ] 1.2 Add `ClairMaxFolderDepth` and the contract's changes to `ClairHost.h` (D2, D3), with `CreateFolder` and `Move` taking a container and refusing what D2 lists. Verify that the engine and `ClairHostObjCxxTests.mm` compile, and with runtime tests in 3.5 for an eighth folder and a folder into itself.
- [ ] 1.3 Add `PinsUnder` and `FoldersUnder`, and use them in `AllPinsIn`, `MoveFolder`, `DeleteFolder` and the nested snapshots (D4). Verify with the runtime tests in 3.5 for Delete and Move to Space on a folder that holds a folder.
- [ ] 1.4 Make `Removal`, `RemoveFolder`, `Restore`, `DuplicateFolder` and `TurnFolderIntoSpace` take the whole tree (D2, D4). Verify with the runtime tests in 3.5 for each, with a split and a closed folder inside, and Restore after the outer folder is gone.
- [ ] 1.5 List nested rows in `RowPins` (D4), and check that Ctrl+Shift+PageUp and PageDown step over a nested folder. Verify with runtime tests for the scenarios of "Tab commands and folders" in `specs/spaces/spec.md`.
- [ ] 1.6 Keep the listed pins in the store, add `ClairPin.isListed`, true also while a tab plays or records, leave unlisted pins out of `RowPins`, and have `closeTabsInFolder:` close the listed tabs only (D10). Verify with runtime tests in `FoldersTests.swift` for each scenario of "What a closed folder lists", "A closed folder keeps a playing or recording tab listed" (with Chromium's fake camera, `--use-fake-device-for-media-stream`, as `tests/probe/sidebar-state.sh` uses it) and "Close This Folder", opening a folder that lists the shown tab, and one with two windows showing two tabs of the folder.
- [ ] 1.7 Recurse in the importer's `WritePinned`, merging by name in each container (D9). Verify with the runtime test in 4.2.
- [ ] 1.8 Push the branch and build its engine with `engine.yml`. Verify that the prerelease for the branch's key is published in `clairbrowser/engine`.

## 2. Rows

- [ ] 2.1 Carry nested folders in `SpacesModel`, `FakeHost` and `FakeBrowser`: finding a folder at any depth, and counting every folder of a Space for its deletion message. Verify with unit tests in `SpacesTests`.
- [ ] 2.2 List nested rows in `PinsLogic.pinnedRows`, with each row's depth, the folder it's listed in and the one that holds it (D5). Verify with unit tests in `FoldersTests`, on the same cases as 1.5: open in open, closed in open, open in closed with listed and unlisted tabs, a split, seven deep, and a collapsed section.
- [ ] 2.3 Indent rows by depth, use that indent for presses, the lifted row and the insertion line, and let a hovered row's button move the icon where there's no room for both (D5). Verify with unit tests in `TabListCellTests`: `expectSoundLayout(of:sizes:)` for a folder's, a pin's and a split's row seven deep at 164 and 500 pt, the icon whole at 164 pt, hovered or not, and a press on the icon selecting the tab while one on the button doesn't.
- [ ] 2.4 Slide nested rows with the outer folder (D7). Verify with unit tests of `TabListChange` in `TabListTests`: closing and opening an outer folder with an open and a closed folder in it, with and without a listed tab.
- [ ] 2.5 Show "•••" and Close This Folder only while a closed folder lists a tab (D10). Verify with unit tests in `TabListCellTests` and `FoldersTests`: open with open pages, closed with a listed tab, and closed with an open one it doesn't list.
- [ ] 2.6 Choose a pinned tab's and a pinned split's button by the selection (D11), and correct the comments that give the old rule, the string catalog's included. Verify with unit tests in `PinsTests`, `TabListCellTests.aPinnedTab` and `NamedSplitTests`: selected, open but not selected, and closed, for a tab and a split, and × on an open one removing it while the window keeps its tab; and with `scripts/check-localization.sh`.
- [ ] 2.7 Update `docs/native-window.md` where it describes the tab list's rows, for depth and the indent. Verify that every type it names exists.

## 3. Commands and drags

- [ ] 3.1 Add New Nested Folder… to the folder menu, disabled at the limit, and start the rename once its row is listed (D8). Sync the string catalog. Verify with unit tests in `FoldersTests` for the menu's order, the disabled item and a closed outer folder, and with `scripts/check-localization.sh`.
- [ ] 3.2 Work out drops at any depth in `PinsLogic.listDrop` (D6). Verify with unit tests in `FoldersTests` for each row of D6's table, for a tab and for a folder, and for a folder dropped among its own rows.
- [ ] 3.3 Give a folder's row a middle only while it lists nothing, closed or open and empty, and halves otherwise; let a folder into that middle when it fits, and make the middle no place at all, with no band, line or drop, where it doesn't (D6), in `TabListDropPlace`, `TabList` and `BrowserWindowController+Pins`. Verify with unit tests in `TabListTests` at depths 6 and 7, with folders that hold none and one, over the row's middle and both its edges, and with a tab over the four kinds of folder row.
- [ ] 3.4 Ask before deleting a folder only when a tab is in it at some depth. Verify with unit tests in `FoldersTests`: a nested tab asks, nested empty folders don't.
- [ ] 3.5 Add runtime tests to `FoldersTests.swift`: make a folder with New Nested Folder…, nest to the limit, drag a tab into and out of a nested folder and a folder into a folder, and run Close This Folder, Duplicate, Move to Space, Turn into Space, Delete and Restore on a folder that holds one, then relaunch. Verify that they pass in `quality.yml` on the branch, and compare the three groups' durations.
- [ ] 3.6 Change `PinsTests.testPinLifecycle` in the runtime suite to D11: − on the selected pin keeps its row, × on an open pin that isn't selected removes it and closes its page, and Restore Last Closed Tab brings it back. Verify that it passes in `quality.yml` on the branch.
- [ ] 3.7 Check by hand with `tests/probe/` against `specs/` and `arc-reference/`. Add the states `nested-folders` and `nested-folders-closed` to `compare.sh`'s `[sidebar]` group. Verify with `compare.sh --states` for both, whose pixel report goes in the pull request, and `resize-walk.sh --states` for the sidebar's states.

## 4. Import

- [ ] 4.1 Keep nested folders in `ImportShape.pinned`, down to the limit (D9), and correct its comment and `ImportItem`'s. Verify with unit tests in `ImportPlanTests`: nested, folder-only, seven deep and eight deep trees.
- [ ] 4.2 Extend the Arc and Dia fixtures to nested folders seven deep. Verify with `ImportSourceTests`, and a runtime test in `ImportTests.swift` that imports them twice and finds the same folders once, then once more beside a folder named "Parent / Child".

## 5. Integration

- [ ] 5.1 Add a Changie fragment (New): folders can hold folders, up to 7 deep, and an import from Arc or Dia keeps them; a closed folder lists only the tabs shown since it closed, as in Arc; folders imported before stay as they are. Delete #456's unreleased fragment, `Changed-20261215-141738.yaml`, whose rule D11 takes back; if a release has shipped it by then, add a Changed fragment instead. Verify that both are in the pull request.
- [ ] 5.2 Rewrite the Purpose of `openspec/specs/tab-folders/spec.md`, which says a folder holds pinned tabs only. Verify by reading it against the synced requirements.
- [ ] 5.3 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit.

## Workflow follow-up

- Before the implementation pull request opens, sync the delta specs and archive the change with its `arc-reference/`, in that pull request.
