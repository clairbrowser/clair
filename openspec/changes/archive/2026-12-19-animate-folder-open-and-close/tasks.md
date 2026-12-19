# Tasks

## 1. The rows' slide

- [x] 1.1 Add the slide's plan to `TabListChange` (D1): each row's displacement and, for a row that comes or goes, the row whose lower edge hides it. Verify with unit tests in `TabListTests`: one block under a folder, a folder in a folder, a listed tab first, last and in the middle of the rows that go, the pinned section collapsing around its active row, thirty rows whose distances grow while the duration stays, and no plan for `.fade` and `.atOnce`.
- [x] 1.2 Open with the plan (D2): insert the rows at once, then translate every visible row and mask the rows that come, ended by a timer; replace `fadeIn`'s sum with the plan where they overlap. Verify with a unit test in a window that, just after a folder opens, each new row's layer has a mask and a translation by the plan's distance, and that neither is left once the slide's time has passed (waiting on the condition, not a fixed time).
- [x] 1.3 Close with the plan (D3): draw the visible rows that go, remove them at once, and slide their pictures in a masked overlay while the rows that stay slide up. Verify with a unit test in a window that the overlay holds one picture per visible row that went, that the table has the new rows at once, and that the overlay is gone once the slide's time has passed.
- [x] 1.4 End a running slide when another change arrives (D5), and keep Reduce Motion, a list out of a window and a Space's page sliding out at once. Verify with unit tests that a second toggle mid-slide leaves no mask, overlay or animation from the first, and that with Reduce Motion none is added.
- [x] 1.5 Update "The tab list" in `docs/native-window.md`: how a folder's and the pinned section's slide is made, and the mask and overlay as layers set by hand. Verify that every type and function it names exists.

## 2. The icon

- [x] 2.1 Draw `FolderIconView` with shape layers (D4): a filled back and front whose closed and open paths match element for element, and the dots, coloured from the accent colour in `updateLayer()` and again when the system's colours change. Verify with unit tests that both pairs of paths have the same elements in the same order and that the colours differ between Light and Dark Mode and follow the tint given; with the cell's layout test; by eye beside the author's frames and `add-tab-folders`'s `folder-closed-selected.jpg`, in Light and Dark Mode; and with `tests/probe/compare.sh --states` for the states that show an open folder, a closed one and one with "•••", whose pixel report (the icons alone differ) goes in the pull request.
- [x] 2.2 Animate it (D4): `setState(_:animated:)`, and `FolderCell` passing `animated` only for the same row whose folder just opened or closed, in a window, without Reduce Motion. Verify with unit tests: a toggle on the same row adds the path animations and the dots' fade; a reused cell shown another folder, a change between closed and "•••", and Reduce Motion add none; and an observation test that changes the folder's open state and finds the icon's paths changed after a layout pass.

## 3. Integration

- [x] 3.1 Record Clair at 60 fps with `tests/probe/record.sh` on `sidebar-state.sh`, in Light and Dark Mode: "Docs" opening and closing, a folder with many tabs, a folder in a folder (`--nested-folders`), a closed folder that lists a tab, the pinned section collapsing and expanding, and a folder at the end of a list that scrolls (`--many-tabs`). Verify against `arc-reference/` that the rows come from under the folder's row as one block with nothing drawn over it, that titles show while closing, that the icon moves in step, and, by tracking a row with `build/probe/bin/measure track`, that Clair's slide is within a frame of Arc's; tune `openingDuration`, `closingDuration` and the timing only if it isn't (D6), and record in `design.md` anything that differs.
- [x] 3.2 Run `tests/probe/resize-walk.sh --states` with the sidebar states that show folders. Verify that it reports no layout fault.
- [x] 3.3 Add a Changie fragment (Changed): a folder's tabs slide out from under it as it opens and back as it closes, and its icon, now filled and tinted with the accent colour, opens and closes with them. Verify that it's in the pull request.
- [x] 3.4 Run `xcodebuild … test` for `TabListTests`, `TabListCellTests` and `FoldersTests`, `scripts/check-localization.sh` and `openspec validate --all --strict`. Verify that each passes, and that the merge gate and the runtime suite's folder tests pass on the last commit. *The local checks pass; the merge gate and the runtime suite run on the pull request and in the merge queue.*

## Workflow follow-up

- Before the implementation pull request opens, tick the tasks, sync the delta spec into `openspec/specs/tab-folders/spec.md` and archive the change with its `arc-reference/README.md`, all in that pull request. The reference frames stay out of the repository.
