# Tasks

Paths are under `engine/overlay/chrome/browser/clair/` unless they start with another folder. Runtime tests need the branch's engine (task 5.1): each is verified in `quality.yml` on the branch, and by hand with `scripts/run-local.sh` where the task says so.

## 1. The tab chosen after a close

- [x] 1.1 Add `ClairBrowserWindow::NextAfterClose(row)` (design D1) and make `ShowNextRow` call it and `ChooseRow`. Add to `SpacesTests.testTheTabShownAfterAClose` or `PinsTests`: the last Today tab with an open pinned tab and an unopened one (the open one shows, the other stays closed); the Space's last tab with an open favorite; a favorite closed with another open and no row; the last open favorite (one new tab page). Verify that each passes, and that the existing close tests in `SpacesTests`, `PinsTests` and `SharedTabsTests.testTheTabShownAfterACloseAcrossWindows` still do.
- [x] 1.2 Add `IsCleanNewTabPage(tab)` (D2): the visible URL is always required to be the new tab page, the committed URL is the new tab page or empty, no back or forward entry, no pin. Rewrite `IsEmptiedSpacePage` on it and on `NextAfterClose(row) == nullptr` (D3). Add runtime tests: closing a clean new tab page with no open favorite closes the window while another Space has tabs; with an open favorite, the favorite shows and the window stays; a pinned tab on `chrome://newtab`, a Today tab that went back to its new tab page, and a new tab page closed while `example.com` loads from it each leave one fresh new tab page and an open window. Verify that each passes.
- [x] 1.3 Add a runtime test with `tests/runtime/pages/beforeunload.html` as the Space's last tab: Cmd+W, then Stay, leaves the tab active and one tab in the list. Verify that it passes, and that `ProfilesTests.testStayingOnAPageStopsTheWindowsClose` still does.
- [x] 1.4 Add a runtime assertion that the new tab page opened after the Space's last tab closes is first in the Today list and the only one, and that a link's tab still lists after its opener (`NativeWindowTests.testSelectingClosingNewTabsAndReordering` covers Cmd+T). Verify that both pass.

## 2. A close by a page or an extension

- [x] 2.1 Move `CloseTab`'s work before the tab goes (the shown split's pane, the page that asks, the next row, the emptied Space) into `PrepareClose(tab, then)` (D7), with `CloseTab` calling it. Verify that no behavior changes: the suites of 1.1, `SplitViewTests` and `PeekTests` pass.
- [x] 2.2 Add `clair::WillCloseContents(BrowserWindowInterface*, content::WebContents*)` to `window/clair_window_hooks.{h,mm}` with D7's guards, calling `PrepareClose(tab, nullptr)`, which opens a new tab page and never calls `KeepEmptiedSpace`. Add `engine/patches/clair/page-close-next-tab.patch` (one include and one call in `UnloadController::CloseContents`, inside `if (CanCloseContents(contents))`, before `chrome::CloseWebContents`) and list it in `engine/patches/series`. Verify that the patch check passes on the branch, and re-read `chrome::CloseWebContents` in the pinned Chromium to confirm it still looks the tab up by its contents after the hook returns.
- [x] 2.3 Add a page `tests/runtime/pages/close-self.html` whose button calls `window.close()`, and runtime tests: with T above U in "Work" and tabs in "Home", T closing itself shows U and the window stays on "Work"; T as the Space's last tab leaves one new tab page in "Work" and "Home" untouched; with an open favorite and no other row, the favorite shows. Verify that each passes.
- [x] 2.4 Add a test extension under `tests/runtime/extensions/` that removes the active tab with `chrome.tabs.remove`, and runtime tests: removing the emptied Space's clean new tab page while another Space has tabs leaves the window open on the same Space with one new tab page; removing a `beforeunload.html` tab, then Stay, leaves it active with no new tab page, and Leave shows the next row with at most one new tab page opened. Verify that each passes.
- [x] 2.5 Add a runtime test to `SplitViewTests`: a pane of the shown split that calls `window.close()` leaves the other pane showing by itself in the same Space. Verify that it passes, and that a Peek closing itself (`PeekTests`) still returns to its parent.

## 3. Launch and restore

- [x] 3.1 Add `TabToShowAtLaunch(space)` (D4), leaving `TabToShowIn` and `ShowSpace` as they are. Add a runtime test: with "Work" emptied to its new tab page, switching to "Home" and back shows that same page, and "Work" lists one tab. Verify that it passes.
- [x] 3.2 Rewrite `ShowSpaceAtLaunch` (D5): the tab to show first, then the launch's clean new tab page closed with `CLOSE_NONE` when one is active in this strip, and only without a tab the kept or opened new tab page. Add to `RestoreTests`, restoring off: a relaunch with tabs in one Space and in two Spaces shows a restored tab with no new tab page in any list; an empty last Space with an open favorite shows the favorite, with no new tab page and the command bar closed. Verify that they pass and that `testLaunchesShowOneNewTabPageOrTheirPage`, `testRelaunchWithRestoringOff` and `testRelaunchShowsTheSpacesLastActiveTab` still do.
- [x] 3.3 Rewrite `ShowRestoredSpace` (D5). Add to `RestoreTests`, restoring on: a window quit on a new tab page in a Space that lists "Docs" comes back on "Docs" with no new tab page; one whose Space has no other tab and no open favorite comes back on one new tab page with the command bar open; one whose Space is empty but has an open favorite comes back on the favorite. Verify that they pass and that the four `testRestoringOn…` tests still do.
- [x] 3.4 Remove `kNewTabWasSelectedKey`, `SetRestoredNewTabWasSelected`, `TakeRestoredNewTabWasSelected` and the tag's field, and have `DropNewTabPages` select the kept tab with the latest `last_active_time` when the selected one is dropped (D6). Verify with `grep -rn "NewTabWasSelected\|new_tab_was_selected" engine/ tests/` finding nothing, and with 3.3's tests.
- [ ] 3.5 Add a runtime test for D9: two profiles, restoring off, the start-up profile's Spaces empty and the last Space the other profile's with tabs; after the relaunch the window shows a restored tab, and switching to the start-up profile's Space shows one new tab page, not two. Verify that it passes; if the hidden member's page turns out not to be reused, stop and tell the author before changing D9.
  - D9's reuse holds: Home lists one new tab page. The test first failed earlier, on a case the design hadn't covered: Work's tabs restore after the window has shown. The author chose to fix it here (D10, task 3.6). Waits for 3.6's run of the test.
- [ ] 3.6 Implement D10: `ShowSpaceAtLaunch` remembers its clean new tab page, `ShowTabRestoredAfterLaunch()` shows `TabToShowAtLaunch` in its place after a later profile's restore unless the user moved on, `-[ClairWindow commandBarIsTouched]` in `ClairHost.h` and `ClairUI`, and `OpenCommandBarWhenShown` opens the bar only on the tab it was asked for. Verify the `CommandBarTests` unit tests and `RestoreTests.testRelaunchOntoAnotherProfilesSpace`, which also checks that the command bar is closed and Work lists no new tab page.

## 4. Clair's own closes

- [x] 4.1 Have `CloseTabsAutomatically` skip a row for which `IsActiveRow` holds (D8). Verify that `TabAutoCloseTests` pass, and that `SpacesTests.testDeletingASpaceClosesItsTabsAndPins` still does with `CloseTabsOfDeletedSpace` unchanged.

## 5. Integration

- [x] 5.1 Push the branch and build its engine with `gh workflow run engine.yml -f ref=<branch>`. Verify that the run publishes `chromium-engine-<key>` for the branch's key, and that `scripts/run-local.sh` launches against it.
- [ ] 5.2 Check by hand with `tests/probe/` and `scripts/run-local.sh` every line of the proposal's "What Changes": the close cases with pinned tabs and favorites, Cmd+W on the emptied Space's page, the relaunches with restoring off and on, and `window.close()`. Verify that each matches the delta specs, and record in `design.md` anything that differs.
  - *Waiting for the author:* the probe's first run asks for macOS permissions on the author's screen. Every line is covered by the runtime tests, which pass.
- [x] 5.3 Add a Changie fragment (Fixed): closing a Space's last tab or launching shows an open favorite or a restored tab before a new tab page, and a tab closed by its page keeps the window on its Space. Verify that it's in the PR.
- [ ] 5.4 Before queueing, fetch `main` and check whether it changed an engine input since the branch was cut; if so, merge it and rebuild the engine. Run `openspec validate --all --strict` and the merge gate. Verify that CI passes on the last commit, and compare the three runtime groups' durations in `quality.yml`.

## Workflow follow-up

- Before the implementation PR opens, tick the tasks, sync the delta specs into `openspec/specs/` and archive the change, all in that PR.
- Recommend a CodeRabbit review for the PR: it changes the close path and adds a Chromium patch.
