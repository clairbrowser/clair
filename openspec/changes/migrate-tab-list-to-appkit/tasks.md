# Tasks

This change is `ClairUI` only: the engine key doesn't change, so no engine build is needed. "CI" is the merge gate in `ci.yml`. D-numbers are `design.md`'s decisions, and `arc-reference/README.md` has Arc's measurements and the spike's results. Hand checks use `tests/probe/` with Clair's test copy (`tests/probe/launch-clair.sh`), `build/probe/bin/drag` for drags (with `shots:` for the feedback at each place) and `tests/probe/record.sh` for 60 fps recordings. `quality.yml` runs on the branch before merging, since the change alters views the runtime suite drives.

Group 1 is done, and `design.md`'s "As built" notes and `arc-reference/README.md` carry everything the spike showed. Its code is a commit on the branch `spike/tab-list-table` on the owner's Mac (`TabListTable` at the end of `SidebarView.swift`), not pushed: optional reading where it's at hand, and the real code is written from the design, not from it. Groups 2 to 6 follow in order.

## 1. Arc measurements and the spike

- [x] 1.1 Record Arc at 60 fps: a folder opening and closing; a press and release on a Today tab's row, a pinned tab's row, a folder's row and "New Tab"; a dragged tab swept down a closed folder's row, an open folder's, a pinned tab's, a Today tab's and a split's, and held over the Space header; a tab dropped on a Today tab and on a pinned tab; and a drag up past the favorites drop zone. Verified: `arc-reference/README.md` lists each measurement with its kept frames.
- [x] 1.2 Spike D1, D4 and D5 on a scratch branch: `TabList`'s rows in an `NSTableView` with hosting cells. Verified by hand: `.onDrag` in a cell starts a drag and the table's `validateDrop` reads the item; a click, a double-click to rename, the close and − buttons and the right-click menu work; the table's empty area moves the window.
- [x] 1.3 In the spike, open and close a folder with the table's `.slideDown` and `.slideUp` and record it at 60 fps. Verified: the length and curve match Arc's within two frames.
- [x] 1.4 In the spike, read a press on a row. Verified by hand: one event monitor on the table shrinks the pressed row and leaves the click, the double-click, the drag and the row's buttons working.
- [x] 1.5 Settle what 1.1 left open. Verified: `design.md` has no open question, and `specs/` say what was measured and decided (the folder's zones and band, the split preview and its side, the press's size and rows, selecting on the press, titles kept while a folder closes, the favorites overshoot).

## 2. The table

- [ ] 2.1 Add `TabListChange` (D3): the removals, insertions and moves between two lists of rows by ID, and whether they slide. Verify with `ClairUI` unit tests in CI: a folder opening and closing, a closed folder that keeps an open tab, the section collapsing around a selected tab, a tab added in the same update as a toggle, a Space change, and Reduce Motion.
- [ ] 2.2 Add `TabListTable` (D1, D2) and use it in `TabList` in place of the `List`: the scroll view and table across the sidebar's width, hosting cells with `.id` and the 8 pt inset, the heights from the row model, no selection, the small scroller, and `clair.tabList`. Verify that `ClairUI` builds and its tests pass in CI, and by hand that probe screenshots of the list on `main` and on the branch show every row at the same place, in Light and Dark Mode.
- [ ] 2.3 Apply updates through `TabListChange` (D3): the slide for a folder and for the pinned section, at once for everything else, for a Space change and for the page sliding out. Remove `PinnedSectionReveal` and the transaction that goes with it. Verify by recording Clair at 60 fps against `arc-reference/README.md`'s table, tuning the two lengths, also with a list that scrolls and with Reduce Motion.
- [ ] 2.4 Make the list fill the room down to the footer (D4): the empty area moves the window and opens the sidebar's own menu, and the coordinator reports the overflow for the line above the footer. Remove `TabList.revealHeight`, `room`, `listHeight`, `spaceBelow`, `tabListHeight`, `TableMenuInstaller` and `ScrollerControlSize`, and their cases in `SidebarLogicTests`. Verify with unit tests in CI for the overflow, and by hand that dragging below the last tab moves the window, a right-click there opens the header's menu, and the line shows only while the list scrolls.
- [ ] 2.5 Add a runtime test to `FoldersTests`: close and open a folder and check the rows listed once the animation ends, and that `clair.tabRow`, `clair.pinRow`, `clair.folderRow` and `clair.tabList` are found. Verify that it passes locally with `tests/runtime/run.sh`.
- [ ] 2.6 Update `docs/native-window.md`: the tab list as an AppKit table with SwiftUI rows, `TabListChange`, and the new files in its table of sources. Verify that every file and decision it names exists.

## 3. Drags and drops

- [ ] 3.1 Make the rows the drag source with `.onDrag` (D5), with the pill as the preview. Verify by hand against `ship-plain-ungoogled-build`'s `drag-row-lifted.jpg`, and that a row still morphs over the favorites, shows the header's band and splits over the page.
- [ ] 3.2 Add `TabListDropPlace` (D6): the place for the row under the pointer, how far down it the pointer is, and the dragged item, without the split yet. Verify with unit tests in CI for every cell of D6's table but the split's: a closed folder's quarters and middle, an open folder's halves, any other row's halves, a folder dragged over a folder, no row, and a row moved within the list.
- [ ] 3.3 Take drops in the table with `TabListDropPlace` (D6), and remove `FolderDropArea` and `FolderDropView`. Verify by hand with a `shots:` sweep down a closed folder's row, an open folder's and a pinned tab's, that each drop lands where `arc-reference/README.md`'s table says, and that a drop below the last row is the last Today tab.
- [ ] 3.4 Draw the insertion line (D6): the accent line with its ring, indented in a folder, and none for a drop on a closed folder. Verify by hand against `drop-open-folder.jpg` and `drop-closed-folder.jpg`, in Light and Dark Mode.
- [ ] 3.5 Draw the accent band (D7) over a closed folder's row and over the Space header, in place of their hover pills. Verify by hand against `drop-closed-folder.jpg` and `header-band.jpg`: its width, height and color, in Light and Dark Mode.
- [ ] 3.6 Update `FoldersTests`' drags onto an open folder's row to aim at its lower half, and run `FoldersTests` and `NativeWindowTests`' row drags locally with `tests/runtime/run.sh`. Verify that they pass against the table's drops.

## 4. Splitting by dropping on a row

- [ ] 4.1 Probe Arc for what D9 lists as not observed, while Arc still runs (it stops on 2026-12-22): a pinned tab and a favorite dropped on a Today tab's row, a pinned tab on a pinned tab, and a tab on a tab inside a folder. Add them to `arc-reference/README.md`. Verify that D9's pairs and the `split-view` delta agree with what it shows, or say why Clair differs.
- [ ] 4.2 Add the split to `TabListDropPlace` and `SidebarDropTarget.split(onto:side:)`, handled in `drop(_:on:)` with `split(tab:with:side:)`, opening a closed pin's page first (D9). Verify with `ClairUI` unit tests in CI against `FakeHost`: every pair D9 lists, accepted and refused, the side for each half of the sidebar, and the focused pane after the drop.
- [ ] 4.3 Show the split preview on the target's row (D9) from `TabListDropState`, with no line or band. Verify by hand against `drop-on-tab.jpg` and `drop-side.jpg` with a `shots:` sweep down and across a row, in Light and Dark Mode.
- [ ] 4.4 Add a runtime test to `SplitViewTests`: a Today tab dropped on the middle of another's row, in the trailing half, makes a split's row with both chips, the dropped tab trailing; and one dropped on its top edge reorders. Verify that it passes locally with `tests/runtime/run.sh`.

## 5. The press

- [ ] 5.1 Add the press monitor and `TabListPress` (D8), and the plain function that says, for a row's kind and where in it the press is, whether the row shrinks and what it selects. Verify with unit tests in CI: a Today tab, a pinned tab, a split's two chips, "New Tab", a folder, the speaker's area while it shows and while it doesn't, the trailing button's area, Control held, and a press outside the table.
- [ ] 5.2 Draw the pressed size (D8) on the rows it names. Verify by recording Clair at 60 fps against `arc-reference/README.md`: about 1 pt narrower each side while held, back on release and as a drag starts, and none for a folder's row or a press on a row's button.
- [ ] 5.3 Select on the press (D12): the monitor calls the tab rows' activation, and those rows lose their `onTapGesture`. Verify by hand that a held press on a Today tab and on a closed pinned tab shows its page before release, that a folder and "New Tab" act only on release, that a double-click still renames, and that a drag selects the row it moves; and that the runtime suite's `PinsTests`, `SpacesTests` and `RestoreTests`, which click rows, pass locally.

## 6. The favorites drop zone

- [ ] 6.1 Check where the pointer is in Clair when the drop zone opens, with a `shots:` sweep up past the Space header in a profile with no favorites and the box dismissed. Then extend the zone's `FavoritesDropArea` 10 pt above its box (D13). Verify by hand against `favorites-overshoot.jpg`: the zone is targeted and the drag is its tile as the zone opens and up to 10 pt above it, and not 14 pt above it; and with a unit test in CI for the area's frame, if `FavoritesLayout` holds it.

## 7. Checks before merging

- [ ] 7.1 Compare Clair with the screenshots D10 lists, captured the same way. Verify that each matches, or that the difference is recorded in `arc-reference/README.md` with its reason.
- [ ] 7.2 Check the risks by hand: scrolling with 200 tabs, a rename field open while a folder slides, hover after rows slide from under the pointer, and a Space slide with a folder open. Verify that each behaves as on `main` or better.
- [ ] 7.3 Add the Changie fragment with `changie new`. Verify that `.changes/unreleased/` has it.
- [ ] 7.4 Push once, with every note in that push, and start `gh workflow run quality.yml --ref <branch>` with CI. Verify that CI and the three quality jobs pass, and compare the jobs' durations as `CLAUDE.md` asks.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks 7.4, syncs the delta specs and archives the change.
- Delete the recordings and screenshots in `build/probe/` once the change is archived, keeping those in `arc-reference/`, and delete the local branch `spike/tab-list-table`.
