# Tasks

## 1. When the list shows, and what it lists

- [ ] 1.1 Add `PinsLogic.folderListRows(_:)` (design D3): every pin and split of a folder, in order, whether its page is open or not. Verify with `ClairUI` unit tests in CI: a folder of unopened tabs, one with an open tab, one with a split, and an empty one.
- [ ] 1.2 Add `Metrics.FolderList` (delay 300 ms, grace 100 ms, fade 0.07 s, gap 4 pt, width 228 pt, padding 5 pt, margin 8 pt) and the placement function of D4, pure: from the sidebar's edge, the row's frame, the list's height and the window's frame to the list's frame. Verify with unit tests in CI: level with the row, moved up near the window's bottom, capped at the window's height, and kept on the screen.
- [ ] 1.3 Add `FolderListController` (D2, D5) without its panel, behind a protocol for showing and hiding: the rest, the grace, another folder's row, the folder opening, emptying or being deleted, a mouse down, a pressed button when the rest ends, and a rename. Verify with unit tests in CI, with a test clock, for each scenario of "When the folder's list shows and goes" in `specs/tab-folders/spec.md` but the fade.
- [ ] 1.4 Have `FolderCell.hoverChanged()` report its hover, its folder and its row's frame to the controller, as not hovered while it's renamed. Verify with a unit test in CI using `HoverTracker.pointerIsOverForTests`: the controller hears the hover of a closed folder's row and its end, and nothing for a row being renamed.

## 2. The panel

- [ ] 2.1 Add `FolderListPanel` (D1) and its content view (D3, D8): the surface, the scroll view and the stack of rows, its `intrinsicContentSize` from its rows, and the identifier `clair.folderList`. Verify with unit tests in CI: `expectSoundLayout(of:sizes:)` with one row and with more rows than fit, and the panel never key or main.
- [ ] 2.2 Show `PinCell` and `SplitCell` in the stack, each with the content the sidebar gives it at depth 0, and lift into `Content` anything a cell took from its table (D3). Verify with unit tests in CI: the active pin's row is highlighted, an open pin's row shows its open state, a split's row shows its chips; and an observation test that changes the folder's tabs in the model and finds the list's rows changed after a layout pass with nothing telling it.
- [ ] 2.3 Take clicks (D3): a click on a row calls `openPin` or `SplitRows.open` and closes the list, a right click does nothing, and the rows' own buttons work as in the sidebar: × calls `removePin` and − `closeKeepingPin`, without selecting the tab or closing the list. Verify with unit tests in CI with a recording `WindowActions`, and that the list loses the removed row and goes with the last one.
- [ ] 2.4 Join the panel to the controller: place it by 1.2 on show and when the window moves or resizes, add and remove it as a child window, fade it (D7), take the parent window's appearance, and set `BrowserWindowModel.isFolderListShown`, counted in `isSidebarPopoverOpen` (D6). Verify with unit tests in CI: `isSidebarPopoverOpen` follows the list, and no fade with Reduce Motion; and with the runtime test in 3.1.
- [ ] 2.5 Check by hand with `tests/probe/` against `specs/` and `dia-reference/`, moving the real pointer with `build/probe/bin/mouse` and recording at 60 fps: the rest and the fades' lengths; the pointer crossing from the row into the list, slowly and fast; leaving for the page; down a column of closed folders; a click on an unopened tab, an open one and a split; the folder's click, − and menu; a drag held over the row; a folder at the bottom of a short window and one with more tabs than fit; the sidebar revealed beside the window; full screen; an incognito window (no folders, so no list). Verify that each matches the spec, and record in `design.md` anything that differs from it or from Dia.
- [ ] 2.6 Tune the surface (D8) in Light and Dark Mode: corner radius, shadow, padding and border, beside Dia's screenshots and Clair's Site Control Center. Add the state `folder-list` to `tests/probe/compare.sh`'s `[sidebar]` group (a closed folder with tabs, hovered and rested). Verify with `tests/probe/compare.sh --group sidebar`, whose pixel report goes in the pull request, and `tests/probe/resize-walk.sh`.
- [ ] 2.7 Update `docs/native-window.md` ("Where things are", and "AppKit and SwiftUI" for the panel's frame being set by hand) and `tests/probe/README.md` (the probe's `hover` hangs while Dia's list shows; use `mouse move`). Verify that every file and decision they name exists.

## 3. Integration

- [ ] 3.1 Add runtime tests to `tests/runtime/` (`FoldersTests.swift`): hovering a closed folder shows `clair.folderList` with all of its tabs; a click on an unopened one shows its page, closes the list and leaves the folder closed with the tab under it; an open folder shows none. Verify that they pass in `quality.yml` on the branch, and compare the three groups' durations.
- [ ] 3.2 Add a Changie fragment (New): hovering a closed folder lists its tabs beside the sidebar. Verify that it's in the PR.
- [ ] 3.3 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks its last checks verified, syncs the delta specs and archives the change with its `dia-reference/`.
