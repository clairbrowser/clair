# Tasks

This change is `ClairUI` only: the engine key doesn't change, so no engine build is needed. "CI" is the merge gate in `ci.yml`. D-numbers are `design.md`'s decisions, and `arc-reference/README.md` has Arc's measurements and the spike's results. Hand checks use `tests/probe/` with Clair's test copy (`tests/probe/launch-clair.sh`), `build/probe/bin/drag` for drags (with `shots:` for the feedback at each place) and `tests/probe/record.sh` for 60 fps recordings.

**The change lands in eight phases, one pull request each** (D15). Phase 1 is groups 2 to 7 and carries every change of behavior. Phases 2 to 8 are groups 8 to 14, one group each, and change nothing seen: each is proven against `main` with `tests/probe/compare.sh` (D23). Every phase ends with the same closing task. Phase 3 needs phase 2, and phase 5 needs phase 3; phases 4, 6 and 7 may go in any order after phase 2.

**One session implements one phase, then stops.** Take the earliest phase that has open tasks besides its closing one, unless the owner names another, and do only its groups. (A merged phase's closing task stays open until the next pull request ticks it, so it alone doesn't make a phase unfinished.) Branch from an up-to-date `main`, finish the phase's closing task, open its pull request, report, and stop. Don't start another phase in the same session, not even while checks run: it starts in a new session, from `main`.

Before starting, check that every phase this one needs has merged into `main`: phase 3 needs 1 and 2, phases 4, 6 and 7 need 2, phase 5 needs 3, and phase 8 needs them all. If one hasn't, stop and say so rather than building on its branch.

Group 1 is done, and `design.md`'s "As built" notes and `arc-reference/README.md` carry everything the spike showed. Its code is a commit on the branch `spike/tab-list-table` on the owner's Mac (`TabListTable` at the end of `SidebarView.swift`), not pushed: optional reading where it's at hand, and the real code is written from the design, not from it.

## 1. Arc measurements and the spike

- [x] 1.1 Record Arc at 60 fps: a folder opening and closing; a press and release on a Today tab's row, a pinned tab's row, a folder's row and "New Tab"; a dragged tab swept down a closed folder's row, an open folder's, a pinned tab's, a Today tab's and a split's, and held over the Space header; a tab dropped on a Today tab and on a pinned tab; and a drag up past the favorites drop zone. Verified: `arc-reference/README.md` lists each measurement with its kept frames.
- [x] 1.2 Spike D1, D4 and D5 on a scratch branch: `TabList`'s rows in an `NSTableView` with hosting cells. Verified by hand: `.onDrag` in a cell starts a drag and the table's `validateDrop` reads the item; a click, a double-click to rename, the close and − buttons and the right-click menu work; the table's empty area moves the window.
- [x] 1.3 In the spike, open and close a folder with the table's `.slideDown` and `.slideUp` and record it at 60 fps. Verified: the length and curve match Arc's within two frames.
- [x] 1.4 In the spike, read a press on a row. Verified by hand: one event monitor on the table shrinks the pressed row and leaves the click, the double-click, the drag and the row's buttons working.
- [x] 1.5 Settle what 1.1 left open. Verified: `design.md` has no open question, and `specs/` say what was measured and decided (the folder's zones and band, the split preview and its side, the press's size and rows, selecting on the press, titles kept while a folder closes, the favorites overshoot).

## 2. The table

- [x] 2.1 Add `TabListChange` (D3): the removals, insertions and moves between two lists of rows by ID, and whether they slide. Verify with `ClairUI` unit tests in CI: a folder opening and closing, a closed folder that keeps an open tab, the section collapsing around a selected tab, a tab added in the same update as a toggle, a Space change, and Reduce Motion.
- [x] 2.2 Add `TabListTable` (D1, D2) and use it in `TabList` in place of the `List`: the scroll view and table across the sidebar's width, hosting cells with `.id` and the 8 pt inset, the heights from the row model, no selection, the small scroller, and `clair.tabList`. Verify that `ClairUI` builds and its tests pass in CI, and by hand that probe screenshots of the list on `main` and on the branch show every row at the same place, in Light and Dark Mode.
- [x] 2.3 Apply updates through `TabListChange` (D3): the slide for a folder and for the pinned section, at once for everything else, for a Space change and for the page sliding out. Remove `PinnedSectionReveal` and the transaction that goes with it. Verify by recording Clair at 60 fps against `arc-reference/README.md`'s table, tuning the two lengths, also with a list that scrolls and with Reduce Motion.
- [x] 2.4 Make the list fill the room down to the footer (D4): the empty area moves the window and opens the sidebar's own menu, and the coordinator reports the overflow for the line above the footer. Remove `TabList.revealHeight`, `room`, `listHeight`, `spaceBelow`, `tabListHeight`, `TableMenuInstaller` and `ScrollerControlSize`, and their cases in `SidebarLogicTests`. Verify with unit tests in CI for the overflow, and by hand that dragging below the last tab moves the window, a right-click there opens the header's menu, and the line shows only while the list scrolls.
- [x] 2.5 Add a runtime test to `FoldersTests`: close and open a folder and check the rows listed once the animation ends, and that `clair.tabRow`, `clair.pinRow`, `clair.folderRow` and `clair.tabList` are found. Verify that it passes locally with `tests/runtime/run.sh`.
- [x] 2.6 Update `docs/native-window.md`: the tab list as an AppKit table with SwiftUI rows, `TabListChange`, and the new files in its table of sources. Verify that every file and decision it names exists.

## 3. Drags and drops

- [x] 3.1 Make the table the drag source (D5), started from the press monitor, with the row lifted as a pill. Verify by hand against `ship-plain-ungoogled-build`'s `drag-row-lifted.jpg`, and that a row still morphs over the favorites, shows the header's band and splits over the page.
- [x] 3.2 Add `TabListDropPlace` (D6): the place for the row under the pointer, how far down it the pointer is, and the dragged item, without the split yet. Verify with unit tests in CI for every cell of D6's table but the split's: a closed folder's quarters and middle, an open folder's halves, any other row's halves, a folder dragged over a folder, no row, and a row moved within the list.
- [x] 3.3 Take drops in the table with `TabListDropPlace` (D6), and remove `FolderDropArea` and `FolderDropView`. Verify by hand with a `shots:` sweep down a closed folder's row, an open folder's and a pinned tab's, that each drop lands where `arc-reference/README.md`'s table says, and that a drop below the last row is the last Today tab.
- [x] 3.4 Draw the insertion line (D6): the accent line with its ring, indented in a folder, and none for a drop on a closed folder. Verify by hand against `drop-open-folder.jpg` and `drop-closed-folder.jpg`, in Light and Dark Mode.
- [x] 3.5 Draw the accent band (D7) over a closed folder's row and over the Space header, in place of their hover pills. Verify by hand against `drop-closed-folder.jpg` and `header-band.jpg`: its width, height and color, in Light and Dark Mode.
- [x] 3.6 Update `FoldersTests`' drags onto an open folder's row to aim at its lower half, and run `FoldersTests` and `NativeWindowTests`' row drags locally with `tests/runtime/run.sh`. Verify that they pass against the table's drops.

## 4. Splitting by dropping on a row

- [x] 4.1 Probe Arc for what D9 lists as not observed, while Arc still runs (it stops on 2026-12-22): a pinned tab and a favorite dropped on a Today tab's row, a pinned tab on a pinned tab, and a tab on a tab inside a folder. Add them to `arc-reference/README.md`. Verify that D9's pairs and the `split-view` delta agree with what it shows, or say why Clair differs.
- [x] 4.2 Add the split to `TabListDropPlace` and `SidebarDropTarget.split(onto:side:)`, handled in `drop(_:on:)` with `split(tab:with:side:)`, opening a closed pin's page first (D9). Verify with `ClairUI` unit tests in CI against `FakeHost`: every pair D9 lists, accepted and refused, the side for each half of the sidebar, and the focused pane after the drop.
- [x] 4.3 Show the split preview on the target's row (D9) from `TabListDropState`, with no line or band. Verify by hand against `drop-on-tab.jpg` and `drop-side.jpg` with a `shots:` sweep down and across a row, in Light and Dark Mode.
- [x] 4.4 Add a runtime test to `SplitViewTests`: a Today tab dropped on the middle of another's row, in the trailing half, makes a split's row with both chips, the dropped tab trailing; and one dropped on its top edge reorders. Verify that it passes locally with `tests/runtime/run.sh`.

## 5. The press

- [x] 5.1 Add the press monitor and `TabListPress` (D8), and the plain function that says, for a row's kind and where in it the press is, whether the row shrinks and what it selects. Verify with unit tests in CI: a Today tab, a pinned tab, a split's two chips, "New Tab", a folder, the speaker's area while it shows and while it doesn't, the trailing button's area, Control held, and a press outside the table.
- [x] 5.2 Draw the pressed size (D8) on the rows it names. Verify by recording Clair at 60 fps against `arc-reference/README.md`: about 1 pt narrower each side while held, back on release and as a drag starts, and none for a folder's row or a press on a row's button.
- [x] 5.3 Select on the press (D12): the monitor calls the tab rows' activation, and those rows lose their `onTapGesture`. Verify by hand that a held press on a Today tab and on a closed pinned tab shows its page before release, that a folder and "New Tab" act only on release, that a double-click still renames, and that a drag selects the row it moves; and that the runtime suite's `PinsTests`, `SpacesTests` and `RestoreTests`, which click rows, pass locally.

## 6. The favorites drop zone

- [x] 6.1 Check where the pointer is in Clair when the drop zone opens, with a `shots:` sweep up past the Space header in a profile with no favorites and the box dismissed. Then extend the zone's `FavoritesDropArea` 10 pt above its box (D13). Verify by hand against `favorites-overshoot.jpg`: the zone is targeted and the drag is its tile as the zone opens and up to 10 pt above it, and not 14 pt above it; and with a unit test in CI for the area's frame, if `FavoritesLayout` holds it.

## 7. Phase 1: checks and its pull request

- [x] 7.1 Compare Clair with the screenshots D10 lists, captured the same way. Verify that each matches, or that the difference is recorded in `arc-reference/README.md` with its reason.
- [x] 7.2 Check the risks by hand: scrolling with 200 tabs, a rename field open while a folder slides, hover after rows slide from under the pointer, and a Space slide with a folder open. Verify that each behaves as on `main` or better.
- [x] 7.3 Add the Changie fragment with `changie new`. Verify that `.changes/unreleased/` has it.
- [x] 7.4 Push once, with every note in that push. Verify that CI passes. This is the session's last task: another phase starts in a new session.

## 8. Phase 2: foundations and the comparison tooling

- [x] 8.1 Add the observation helper (D16) as a new file in `native/ClairUI/` and confirm it builds with no project edit. Verify with unit tests in CI: an update runs when a value it read changes, several changes in one turn give one update, and none runs once the view has left its window.
- [x] 8.2 Add the `NSColor` forms of `SidebarFill`, `PinFill` and `IconColor`, and the shared metrics namespace the SwiftUI views now read (D16). Verify with unit tests in CI that each `NSColor` equals its SwiftUI form in Light and Dark Mode, and that `ClairUI` builds with the views reading the namespace.
- [x] 8.3 Add the hover helper, the label helper, the menu builder (from `RowClickCatcher.CatcherView.menu`) and `TooltipCenter`'s entry for an `NSView` (D16). Verify with unit tests in CI for the menu builder's items of every kind, and by hand, in a scratch view shown in the test copy, that hover drops when the window stops being key, a label truncates as SwiftUI's does, and the tooltip shows after its delay.
- [x] 8.4 Add `IconButtonView` and its menu form (D16), and make `IconButton` and `IconMenu` wrappers around them. Verify by hand that every icon button in the sidebar and the page toolbar looks and behaves as on `main`: at rest, hovered, pressed, disabled, and dimmed while the window isn't key, in Light and Dark Mode.
- [x] 8.5 Add `tests/probe/sidebar-state.sh`, `measure diff` and `tests/probe/compare.sh` (D23), described in `tests/probe/README.md`. Verify that `compare.sh` run on `main` against `main` reports no difference in any state, and run against a branch with one row moved 1 pt reports that state.
- [x] 8.6 Close the phase: run `compare.sh` against `main`, then push once. Verify that `compare.sh` reports no difference (or each is listed in the pull request with its reason), and that CI passes. This is the session's last task: another phase starts in a new session.

## 9. Phase 3: the list's rows

- [x] 9.1 Write the Today tab's cell (D17): favicon and spinner, the speaker's grow and fade, the title, the rename field, the Peek badge, the close button on hover, the active pill, its tooltip and its accessibility. Verify with `compare.sh` for the list's states, and by recording the speaker appearing against `main`'s.
- [x] 9.2 Write the pinned tab's cell, with its icon, the − button, "Back to pinned URL" and the folder indent. Verify with `compare.sh`, including a pinned tab in a folder and one whose page is closed.
- [x] 9.3 Write the folder's cell, with `FolderIcon`'s three drawings, the name and its rename field, and the − button. Verify with `compare.sh` for an open folder, a closed one and a closed one with an open tab.
- [x] 9.4 Write the split's cells, Today and pinned, with their chips, divider and close buttons. Verify with `compare.sh` for a split shown, not shown and hovered.
- [x] 9.5 Write the boundary cell: the divider with Clear, and "New Tab" with its highlight while the command bar is open for a new tab. Verify with `compare.sh` with the sidebar hovered and not.
- [x] 9.6 Make the table the drag source and take the mouse (D17): the pill as the dragging image, `mouseDown` for the press and the selection, the double-click, the middle click and `menu(for:)`. Remove the event monitor, `TabListPress`' observable, `TabListDropState` and the rows' `RowClickCatcher`s, and delete the SwiftUI rows. Verify by hand every check of tasks 3.1, 4.3, 5.2 and 5.3 again, and that `FoldersTests`, `SplitViewTests`, `PinsTests` and `NativeWindowTests` pass locally.
- [x] 9.7 Update `docs/native-window.md` for the cells and the table's mouse handling. Verify that every file it names exists.
- [x] 9.8 Close the phase, as 8.6.

## 10. Phase 4: the Space header, the pager and the New Space form

- [x] 10.1 Write the Space header (D18): the icon, the name, the chevron's slide on hover, the More button and its menu, the name's edit in place, a click that collapses, and the dragging destination with the band. Verify with `compare.sh` at rest, hovered, collapsed and editing, and by recording the chevron's slide against `main`'s.
- [x] 10.2 Write the page and the pager (D18), the page owning the table without `TabListTable`'s wrapper, and the slide between Spaces. Verify by recording a switch to the next Space and back against `main`'s, and that `SpacesTests` passes locally.
- [x] 10.3 Write the New Space form (D18). Verify with `compare.sh` with the form open, empty and filled, and that the tests that create a Space pass locally.
- [x] 10.4 Delete `SpaceHeaderView`'s, `SpacePager`'s, `SpacePage`'s and `NewSpaceFormView`'s SwiftUI and `PinningDropDelegate`, and update `docs/native-window.md`. Verify that `ClairUI` builds with none of them referenced.
- [x] 10.5 Close the phase, as 8.6.

## 11. Phase 5: the favorites

- [x] 11.1 Write the tiles, the split tile, the "Drag to add Favorites" box and the drop zone as AppKit views, in a view laid out as `FavoritesLayout` (D19). Verify with `compare.sh` with one, two, five and nine favorites, a selected one, one with a Peek badge, the box, and none.
- [x] 11.2 Make the favorites' view the drag source and destination (D19): tiles making room, a row shown as its tile, a tile dragged out to the list and the header, the zone opening above the header with its overshoot, and the zone closing when the drag ends. Remove `FavoritesDropArea`, `FavoritesDropView`, `FavoritesDropTrigger`, `DraggedTile` and, with phase 3 merged so that every sidebar drag starts in AppKit, the poll of the mouse button. Verify by hand that the zone closes when a row's drag and a tile's drag end anywhere, dropped or cancelled, and against `show-favorites-drop-zone`'s `arc-reference/` and this change's `favorites-overshoot.jpg`, and that the favorites' runtime tests pass locally.
- [x] 11.3 Delete `FavoritesGrid`'s, `FavoriteTile`'s and `FavoritesHintBox`'s SwiftUI, and update `docs/native-window.md`. Verify that `ClairUI` builds with none of them referenced.
- [x] 11.4 Close the phase, as 8.6.

## 12. Phase 6: the top row, the URL field and the extensions

- [x] 12.1 Write the top row (D20): the sidebar toggle, back and forward with their history menus, reload and stop with its hover, over `TitleBarAreaView`. Verify with `compare.sh` with back and forward enabled and not, while loading, and with a split shown.
- [x] 12.2 Write the URL field (D20): the host, the placeholder, the not-secure mark, its buttons fading in with the sidebar's hover, its menus, and the click that opens the command bar; and share the permission indicators with `PageToolbar`, which draws its own host and never showed `URLField` (D20, as built). Verify with `compare.sh` with the toolbar off and on, hovered and not, on a page, a new tab and an insecure page.
- [x] 12.3 Write the pinned extensions' row and the extension button, with badges and menus, and the incognito badge; make `ToolbarExtensionButton` and `SplitButton` wrappers for `PageToolbar`. Verify with `compare.sh` with pinned extensions in the sidebar and in the toolbar, and in an incognito window.
- [x] 12.4 Delete the SwiftUI these replace, and update `docs/native-window.md`. Verify that `ClairUI` builds with none of it referenced, and that the toolbar's runtime tests pass locally.
- [x] 12.5 Close the phase, as 8.6.

## 13. Phase 7: the footer and the update banner

- [x] 13.1 Write the footer (D21): the downloads button with its progress ring and dot, anchoring the list's popover; the Space switcher with its reorder drag; and the plus button with its menu. Verify with `compare.sh` with one Space and three, a download running and one unseen, and by hand that Spaces reorder by dragging.
- [x] 13.2 Write the update banner's pill and its two cards with their animations, and the line above the footer or the banner while the list scrolls (D21). Verify with `compare.sh` for each banner state with `CLAIR_TEST_FEED_URL`, and by recording the pill showing and the complete card closing against `main`'s.
- [x] 13.3 Delete the SwiftUI these replace, and update `docs/native-window.md` and `docs/updates.md` where they describe them. Verify that `ClairUI` builds with none of it referenced; that neither page names a deleted view or says the footer or the banner is SwiftUI (since #343, `docs/native-window.md` lists no feature's files); and that the update tests pass: `UpdateMenuTests` and `IdleInstallTests` need dmgbuild, so they run in the merge queue's quality checks.
- [x] 13.4 Close the phase, as 8.6.

## 14. Phase 8: the sidebar's root

- [x] 14.1 Add `SidebarViewController` (D22) and use its view in `BrowserWindowController` in place of `NSHostingView<SidebarView>`: the sections stacked with `SidebarView`'s paddings, the sidebar's hover, the window drag from empty areas, the drop zone's trigger above the header, and the banner's slot. Verify with `compare.sh` in every state, in a regular, an incognito and a guest window, and by hand that every empty area moves the window.
- [x] 14.2 Report the controls' frames from the views themselves (D22), in place of `AnchorFramesKey`. Verify with unit tests in CI for the dictionary `controlFramesChanged` gets, and by hand that the Site Control Center, the downloads list and an extension's popup open where they do on `main`, with the sidebar docked and revealed.
- [x] 14.3 Delete `SidebarView.swift`'s SwiftUI, the wrappers no SwiftUI view uses, `RowClickCatcher` if nothing uses it, and the colors' SwiftUI forms nothing reads. Verify that `ClairUI` builds, and with `grep -l 'import SwiftUI'` that no file of the sidebar's view tree imports SwiftUI but for a wrapper D16 allows (since #343, `docs/native-window.md` lists no feature's files, so the files are the ones the sidebar's views are in).
- [x] 14.4 Update `docs/native-window.md` and `CLAUDE.md`'s description of the interface: the sidebar is AppKit, what in the window is still SwiftUI (D14's table), and where the shared pieces are. Verify that neither says any part of the sidebar is SwiftUI, that each part of the window they call SwiftUI is in D14's table, and that every type or file they name exists (since #343, `docs/native-window.md` lists no feature's files).
- [x] 14.5 Close the phase, as 8.6, running the whole runtime suite locally first.

## Workflow follow-up

- Each phase's pull request ticks its own tasks but its closing one, which the next pull request ticks once the checks have passed.
- After phase 8 merges, one docs-only PR ticks 14.5, syncs the delta specs and archives the change. The delta specs describe phase 1's behavior, which is in `main` from phase 1 on: sync them then if the specs are needed sooner.
- Delete the recordings and screenshots in `build/probe/` once the change is archived, keeping those in `arc-reference/`, and delete the local branch `spike/tab-list-table`.
