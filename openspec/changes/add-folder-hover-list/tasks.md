# Tasks

## 1. The list, and when it shows

- [x] 1.1 Add `FolderPopoverList` (D3): the rows of a folder, their order, their buttons and the filter. Verify with unit tests in CI for each scenario of "The popover's tabs" and "Searching a folder" in `specs/tab-folders/spec.md`.
- [x] 1.2 Add `Metrics.FolderPopover` and the place and size of D5, pure. Verify with unit tests in CI: one tab, six and fourteen; centred, near the window's top and bottom, in a window shorter than the popover, and kept on the screen.
- [x] 1.3 Add `FolderPopoverController` (D2, D6) without its panel, behind a protocol for showing and hiding. Verify with unit tests in CI, with a test clock, for each scenario of "When the popover shows" and "When the popover goes" but the page's field.
- [x] 1.4 Have `FolderCell` report its hover, its folder and its row's frame, as not hovered while it's renamed. Verify with a unit test in CI using `HoverTracker.pointerIsOverForTests`.

## 2. The panel

- [x] 2.1 Add `FolderPopoverPanel` and its content (D1, D3, D8): the field, the table, the row's view and the text for no match, synced into the string catalog. Verify with unit tests in CI: `expectSoundLayout(of:sizes:)` with one row, with more than fit and with none; an observation test that changes the folder's tabs and finds the rows changed after a layout pass; and `scripts/check-localization.sh`.
- [x] 2.2 Take the keys and clicks (D3): the highlight with Up, Down and the pointer, Return and a click that choose, Esc, the row's button (D4) and its Copy Link. Verify with unit tests in CI with a recording `WindowActions`, for each scenario of "Choosing a tab in the popover" and "Buttons on the popover's rows".
- [ ] 2.3 Join the panel to the controller: show it as a key child window with the window still drawn as key, give the keyboard back as it goes, fade it (not with Reduce Motion), take the parent's appearance, and set `isFolderPopoverShown` (D1, D7). Verify with unit tests in CI that `isSidebarPopoverOpen` and `isWindowKey` hold while it shows, and with the runtime tests in 3.1.
- [x] 2.4 Check by hand with `tests/probe/` against `specs/` and `arc-reference/`, with real pointer moves and recordings at 60 fps: the rest, the grace and the fade; the crossing from the row; down a column of closed folders; the window's look as the panel takes the keyboard; typing in a page before and after; a split's pages; the sidebar revealed beside the window; and full screen. Verify that each matches the spec, and record in `design.md` anything that differs.
- [x] 2.5 Tune the surface beside Arc's screenshots and Clair's Site Control Center, in Light and Dark Mode. Add the states `folder-popover` and `folder-popover-search` to `tests/probe/compare.sh`'s `[sidebar]` group. Verify with `compare.sh --states` for both, whose pixel report goes in the pull request, and `resize-walk.sh --states` for the sidebar's states. *As built:* the states are `panel-folder-popover` and `panel-folder-popover-search`, since `compare.sh` captures a child panel's own window only for a state named `panel-…`; a state the base can't capture is reported as new.
- [x] 2.6 Update `docs/native-window.md` ("Where things are", the panel's frame set by hand, and the key child window). Verify that every file and decision it names exists.

## 3. Integration

- [ ] 3.1 Add runtime tests to `FoldersTests.swift`: hovering a closed folder shows `clair.folderPopover` with its tabs; typing and Return show a tab, with the folder still closed and listing it; − and × on a row act without closing the popover; Esc gives the keyboard back to a page's field; an open folder shows none. Verify that they pass in `quality.yml` on the branch, and compare the three groups' durations.
- [x] 3.2 Add a Changie fragment (New): resting the pointer on a closed folder shows its tabs, with a field to search them. Verify that it's in the pull request.
- [ ] 3.3 Run `scripts/check-localization.sh`, `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit.

## Workflow follow-up

- Before the implementation pull request opens, tick the tasks, sync the delta specs and archive the change with its `arc-reference/` and `dia-reference/`, all in that pull request.
