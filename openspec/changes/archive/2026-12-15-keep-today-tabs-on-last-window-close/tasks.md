# Tasks

No C++, Objective-C++, patch or test file is changed before the author has reviewed this change.

## 1. Confirm the findings on a built engine

- [x] 1.1 Add `last-window-reopen.patch` with only the `session_service.cc` line (design D5), list it in `engine/patches/series`, push the branch and start `gh workflow run engine.yml -f ref=<branch>`; done when the engine for the branch's key is published — built by engine.yml run 49416943986; `chromium-engine-4946083d78b7f54c` is published. The patch holds every hunk, not only `session_service.cc`
- [x] 1.2 With `tests/probe/launch-clair.sh`, close the last window and press Cmd+T: confirm in the probe that the window opens and the kept Today tabs come back (finding 1(b)), and note in `design.md` whether they arrive in held browsers or in the open one before D6 is written — with the probe: one window opened on Cmd+T's new tab page, with both kept Today tabs listed in Home; they arrive in held browsers that join the window (D6), recorded in `design.md`
- [x] 1.3 Close the last window, quit, relaunch with two profiles' tabs: confirm that only the last used profile's tabs are back until the other's Space is shown (finding 1(c)), and correct `design.md` if not — with the probe, after a quit with no window open: both profiles' Today tabs came back in one window on Work, through D6's `clair.reopen_profiles`; recorded in `design.md`

## 2. The Space last shown across a close (design D1)

- [x] 2.1 Add `ClairBrowserWindow::IsClosingForGood()` and skip `SetLastSpace` and `ShownSpaceChanged` under it in `SetShownSpace`, `WindowDidBecomeKey` and `ClairWindowGroup::SwapTo`; verified by 2.4
- [x] 2.2 Return early from `OnActiveTabChanged` when `is_attempting_to_close_browser() && old_closed`; verified by 2.4
- [x] 2.3 Add `SyncShownSpace()`, posted from `ClairWindowGroup::CloseCancelled`, and from `Close()` when a warning stopped the close; verified by 2.5
- [x] 2.4 Add `SpacesTests.testClosingTheWindowKeepsTheSpaceLastShown`: three Spaces whose tabs have unload listeners, the window on the middle one; close it, quit, relaunch, and expect that Space; it also records the Space names the sidebar showed while closing and expects one
- [x] 2.5 Add to `ProfilesTests.testStayingOnAPageStopsTheWindowsClose`: a page that asks in another Space shows there while it asks, and after Stay a new window opens on that Space; after Leave and a reopen, the window is on the Space it was closed on

## 3. Asking every page before closing (design D2)

- [x] 3.1 Split `CloseByUser`'s no-target path for regular groups into the ask phase (`RunBeforeUnloadForShutdown` per member, hidden first, `ShowMember` for one that asks) and the close phase (`CloseNext()`), with `ResetBeforeUnloadForShutdown()` on the members that agreed when one refuses; verified by 3.2
- [x] 3.2 Extend `ProfilesTests.testStayingOnAPageStopsTheWindowsClose`: with a counter page in the hidden profile and a page that asks in the shown one, Stay leaves the counter's value unchanged and both profiles' tabs listed; Leave then closes the window
- [x] 3.3 Run `PeekTests.testThePeekComesBackSurvivesACancelledCloseAndMovesWithItsTab` and `TabCloseTests.testStayingOnTheSpacesLastTab` unchanged against the branch's engine and confirm they pass — passed in the quality checks on the branch (run 49470947072); 6.4 updated the Peek test, so it ran as updated

## 4. Marking the close and dropping pins (design D3, D4)

- [x] 4.1 Add `kUnloadSessionKey` (`clair_unload`) to `clair_space_session.h`, write it from `ClairSpaceTabs` when a group's close is committed and "0" when it is taken back, and add it to `SpaceSessionData`; verified by 4.5
- [x] 4.2 Register `clair.reopen_profiles` in `ClairSpaceStore::RegisterLocalStatePrefs`, with `SetReopenProfiles`, `TakeReopenProfile` and `reopen_profiles()`; write it at commit and clear it on a cancel; verified by reading `Local State` in 4.5
- [x] 4.3 Rename `DropNewTabPages` to `DropTabsNotRestored` in the overlay and in `space-session.patch`, drop tabs tagged `clair_unload`, and keep the selection rule for a dropped selected tab; verified by 4.5
- [x] 4.4 Make `ReadSpaceExtraData` ignore `clair_split_name` for a restored tab that ends in no split; verified by 6.4
- [x] 4.5 Add `RestoreTests.testQuittingWithNoWindowUnloadsPins`: an open pinned tab, an open favorite and two Today tabs; close the last window, quit, relaunch; expect the Today tabs open, the pin and favorite listed and not open, no new tab page; then quit with the window open and expect an opened pin open again after the relaunch

## 5. Reopening (design D5, D6)

- [x] 5.1 Add `clair::ReopenLastWindow(Profile*)` to `clair_window_hooks` and call it in `app_controller_mac.mm` before `CreateBrowser()` for `IDC_NEW_WINDOW` and in `applicationShouldHandleReopen` (`last-window-reopen.patch`); verified by 5.6
- [x] 5.2 Make `ShouldRestoreToExistingBrowser()` false for a regular native window (`space-session.patch`); verified by 5.7
- [x] 5.3 In `ClairWindowGroup`: set `RestoreGroup()` in `Join` for the first regular window session restore didn't create, and move the join-the-group branch of `ArrangeRestoredWindows` above the restoring-windows branch; verified by 5.7 and by `RestoreTests`' existing restoring-on tests passing unchanged
- [x] 5.4 After an arrangement, `EnsureMember` each profile in `clair.reopen_profiles` the group has no member for, and take an id out when its restore finishes; verified by 5.8
- [x] 5.5 Build the branch's engine (`gh workflow run engine.yml -f ref=<branch>`) once groups 2 to 5's engine changes are in; done when it is published — `chromium-engine-4946083d78b7f54c`, published by engine.yml run 49416943986
- [x] 5.6 Add `RestoreTests.testReopeningTheLastWindow`: close the last window on a Today tab, then, in turn, click the Dock icon and press Cmd+N; expect one window, the Space and tab it showed, its Today tabs in order, no new tab page and the command bar closed; and, closed on an open pinned tab, the Space's last active Today tab, or a new tab page with the command bar when there is none
- [x] 5.7 Extend `LinkRulesTests.testLinksFromOtherApps` and `ProfilesTests.testASettingsLinkWithNoWindowOpen`: after the link opens its window, the kept Today tabs are listed in their Space, the link's page is still active and one window is open; and repeat the link case with restoring windows on
- [x] 5.8 Extend `ProfilesTests.testSharedTabsAndClosingWindowsAcrossProfiles`: after the last window closes and reopens, both profiles' Today tabs are listed without their Spaces having been shown, and the same after a quit with no window open and a relaunch
- [x] 5.9 By hand with the probe: crash Clair with tabs open, relaunch, and use the crash bubble's Restore if it shows; confirm the tabs come back in one window (design, Risks) — with the probe: after `kill -9` and a relaunch, no crash bubble showed (tabs always come back) and both tabs came back in one window

## 6. Restore Last Closed Tab, Peeks and splits (design D7)

- [x] 6.1 Add `clair::AddReopenExtraData` and call it from `BrowserLiveTabContext::GetExtraDataForWindow()` (`last-window-reopen.patch`); drop the window entry in `TabRestoreServiceHelper::BrowserClosing` when it is set (`peek-session.patch`); verified by 6.3
- [x] 6.2 Call `ReopenLastWindow` from `TabRestorer::RestoreByID` for the most recent entry, and enable `IDC_RESTORE_TAB` in `AppController` when `clair.reopen_profiles` isn't empty; verified by 6.3
- [x] 6.3 Add `RestoreTests.testRestoreLastClosedTabAfterTheLastWindowCloses`: close a tab, close the last window, press Cmd+Shift+T twice; expect the window with its Today tabs once and without the closed tab, then the closed tab; and with no tab closed before, Cmd+Shift+T alone reopens the window
- [x] 6.4 Update `SplitViewTests.testASplitComesBack` and `testPinnedSplits` and `PeekTests.testThePeekComesBackSurvivesACancelledCloseAndMovesWithItsTab` as design D8 lists: one split row after the reopen, a Today-with-favorite split back as the Today tab alone, a pinned split listed and not open, the Peek's parent listed once without its Peek
- [x] 6.5 Update `TabCloseTests.testClosingTheEmptiedSpacesNewTabPage` and `ProfilesTests.testSettingASpacesProfileAndEmptyingIt` to reopen the window and expect the emptied Space on one new tab page and the other Space's tabs listed

## 7. Documentation and integration

- [x] 7.1 Update the headers of `space-session.patch` and `peek-session.patch` and write `last-window-reopen.patch`'s, each naming its hunks and this design's decisions; verified by reading them against the patches
- [x] 7.2 Describe the last-window close and the reopen in `docs/native-window.md` where it describes window groups and session restore; verified by its text matching design D2 to D7
- [x] 7.3 Add a Changie fragment (`changie new`) for the kept Today tabs and the Space last shown; verified by the merge gate's Changie check
- [x] 7.4 Correct `design.md` wherever the implementation differed, and list those differences for the pull request
- [x] 7.5 Run `openspec validate --all --strict`, `shellcheck -S warning` on any script touched, and `scripts/engine/engine-key.sh`, and confirm the engine for that key is published before pushing documentation — `openspec validate --all --strict` passes, no script changed, and `chromium-engine-4946083d78b7f54c` (the committed branch's key) is published

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and move the change to `openspec/changes/archive/` in the same pull request.
- Recommend a CodeRabbit review: the change touches session restore, the unload flow and three patches.
- After the merge, read the quality run's three job durations, since `RestoreTests` and `ProfilesTests` grow.
