# Tasks

Group 1 changes the engine key, so build the engine first and push docs afterwards, as `CLAUDE.md` describes. "CI" is the merge gate in `ci.yml`. "By hand" means launching a test build of the branch with `tests/probe/launch-clair.sh`. `quality.yml` runs on the branch before merging (`gh workflow run quality.yml --ref <branch>`), since the change adds a row to a Settings page the runtime suite drives. D-numbers are `design.md`'s decisions.

Suggested order: 1 and 2 in parallel (2 needs no engine), then 3 and 4.

Read `design.md` in full before starting. Verify every Chromium call it names against the engine workspace's source before using it, and update the design if one differs.

## 1. Engine

- [x] 1.1 Add `engine/patches/clair/close-skipping-unload.patch` to `series`: `TabCloseTypes::CLOSE_SKIP_UNLOAD_LISTENERS` in `tab_enums.h`, honoured at `TabStripModel::CloseTabs`' four unload-listener checks (D5). Add `ClairBrowserWindow::CloseTabAutomatically`, through `CloseTab`'s holder and split handling. Verify with the runtime tests in 3.2: "A page that would ask" closes without a dialog, and "Restoring" brings it back.
- [x] 1.2 Move `LastActive` out of `clair_browser_window.mm`'s anonymous namespace into `ClairBrowserWindow::LastActiveTime`, and factor `IndicatorsOf`'s capture checks into `clair::IsPlayingOrCapturing` with `IsCurrentlyAudible()` (D3). Verify that the engine compiles and the existing Peek and split runtime tests still pass in 3.2's `quality.yml` run.
- [x] 1.3 Add `kLastUsedSessionKey` (`clair_last_used`) to `clair_space_session.{h,mm}`, write it through `AddTabExtraData` when a page is hidden or falls silent and from the sweep, and carry it in `SessionTags` and `ReadSpaceExtraData`, which `space-session.patch` already calls for the rebuild and `CreateRestoredTab` (D3). Verify with the runtime test in 3.2 for "Time while quit" and a tab shown for longer than the setting, then hidden and Clair relaunched, that stays.
- [x] 1.4 Add `clair_tab_auto_close.{h,mm}` (D1, D2, D4, D7): read `ClairCloseUnpinnedTabsAfterHours` with the default of 72, the five-minute timer, the sweep after `RegisterOnSessionRestoredCallback`, the split, Peek, pin, folder, favorite and private-window rules, and `CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS`. Add it to `native-window-hook.patch`'s source list and create it in `clair_native_layer.mm`'s start-up. Verify with the runtime tests in 3.2, one per scenario of `tab-auto-close`.
- [x] 1.5 Build the engine with `gh workflow run engine.yml -f ref=<branch>`. Verify that `chromium-engine-<key>` is published and CI's engine check passes.
- [x] 1.6 Add an "Automatically closing tabs" section to `docs/native-window.md`: the preference key, idle time and `clair_last_used`, the sweep and its timing, the skip-unload close and the test variable, and add the new files to "Where each piece lives". Verify that every file, key and decision it names exists.

## 2. Settings row

- [x] 2.1 Add `TabAutoClosePreference` (key, the five choices and their titles, default `72`, unknown values read as `72`) beside the other preferences in `SettingsWindow.swift` (D2). Verify with new cases in `SettingsTests` in CI: the titles and order, the default, and an unknown stored value showing "3 days".
- [x] 2.2 Give `GeneralSettingsView` a second `Section` with the "Automatically close unpinned tabs" menu picker and `clair.autoCloseTabsPicker` (D6). Check it by hand in light and dark mode against the Advanced page's card spacing. Verify that the card, label, menu items and spacing match `settings-window`'s "Automatically close unpinned tabs row" and the window keeps its width.

## 3. Runtime tests

- [x] 3.1 Pass `CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS` through `Harness.start`'s launch environment, off by default, add `Harness.setAutoCloseHours`, and add a Settings check to `TabAutoCloseTests` (`testTheSettingsRow`): the General page's second card, the five choices, "3 days" by default, and a choice kept across a relaunch. Verify with a `quality.yml` run on the branch.
- [x] 3.2 Add `TabAutoCloseTests.swift` with the hour set to 1 second: an idle Today tab closing, a recent one staying, a background tab, a recent Peek, another Space and profile, Off, pinned tabs, favorites and folder tabs staying, the shown tab, a tab playing sound from `tests/runtime/pages/`, a split with one recent page and both idle, a page with a `beforeunload` handler, Restore Last Closed Tab, shortening the setting, an incognito tab, and the relaunch cases from 1.3 and `browser-window`'s "Tabs idle past the chosen time". Add the class to the shortest group of `quality.yml`'s matrix. Verify with a `quality.yml` run on the branch, and compare the three groups' durations as `CLAUDE.md` asks.

## 4. Release notes and integration

- [x] 4.1 Add a Changie fragment (`changie new`): Settings › General can close unpinned tabs automatically after 12 hours, 24 hours, 3 days (the default) or 7 days. Verify that it's in the PR.
- [x] 4.2 Run the merge gate, and start `quality.yml` on the branch with the last push. Verify that CI and the quality checks pass.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks its last checks verified, syncs the delta specs and archives the change.
