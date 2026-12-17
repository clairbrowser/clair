# Tasks

## 1. Check the unknowns

- [x] 1.1 On a signed build, delete the "Clair Safe Storage" item from Clair's own process with `SecItemDelete` and confirm macOS shows no prompt. Recorded in design.md's risks: no prompt, checked with a stand-in signed as Clair and a throwaway item. It also found that the delete fails, without a prompt, when Clair has moved since it made the item, which D4's second step covers.
- [x] 1.2 Read `DeleteAllShortcutsForProfile` and what it calls, and find out where it can run and what it matches. Recorded in design.md (F1, F2): it can run after `BrowserProcess` is gone, but it misses apps made for all profiles and compares data folders by string prefix, so D5 no longer uses it.
- [x] 1.3 Check the downgrade helpers' visibility and blocking, the launch's sweep, the download count, and every way a quit is cancelled. Recorded in design.md (F3 to F7): D2 cancels off-the-record downloads itself, skips `-terminate:` and disarms in `SetTryingToQuit(false)`, and D3's fallback excludes its own target.

## 2. The engine

- [x] 2.1 Add `-deleteAllDataAndQuit` to `native/ClairHost.h`, with a comment on what it deletes and when it's dropped, and to `FakeHost`. Verify that `ClairUI` and `ClairHostObjCxxTests` build.
- [x] 2.2 Add `clair_data_reset.{h,mm}`: the request, the quit and both ways of disarming (D2), in D1's order the rename and the detached delete with its fallback (D3), the preferences (D4), web apps (D5) and the keychain item (D4), and the resolved comparison for another data folder (D6). Verify by review against the spec's scenarios and D1's order; the runtime tests in 4 exercise it.
- [ ] 2.3 Start `rm` with standard output and error on `/dev/null` and in a process group of its own, and add the launch's sweep of `~/Library/Caches/Clair*.CHROME_DELETE`, only with the default data folder (D3, D6). Verify with 4.2, 4.3 and 4.4. *Written, and it compiles; it waits for a run of the quality checks on this branch.*
- [x] 2.4 Add `engine/patches/clair/data-reset.patch` with its header, calling `clair::DeleteDataIfRequested()` after `ShutdownPostThreadsStop` and `clair::DropDataReset()` from `SetTryingToQuit(false)`, and compiling the new files, and list it in `engine/patches/series`. Verify that the patch applies to the source on the runner's shared volume without writing there.
- [x] 2.5 Build the branch's engine (`gh workflow run engine.yml -f ref=<branch>`). Verify that `chromium-engine-<key>` is published for the branch's key.

## 3. The interface

- [x] 3.1 Add the destructive role that needs a click to `ClairDialogButton`, with the first focus on Cancel (D7). Verify with new `ClairDialog` unit tests for Return, a click, the key cap and focus, and that the existing dialog tests pass.
- [x] 3.2 Add `DataResetDialog` and the Advanced page's card (D7). On "Delete and Quit", end the dialog and close the Settings window, then call the host (D2). Verify with unit tests for the wording, Cancel, the click calling the host once with the window already closed, and the dialog not stacking.
- [x] 3.3 Sync the string catalog with the new strings and their comments. Verify with `scripts/check-localization.sh`.
- [x] 3.4 Check the card and the dialog by eye in light and dark and with `--double-strings`, on a copy started with `tests/probe/launch-clair.sh`. Verify that nothing clips, and that after a reset there the author's own preferences are unchanged.

## 4. Runtime tests

- [x] 4.1 Add an option to `Harness.swift`'s `launchArguments()` and `start()` that leaves out `--no-first-run`, without adding `--force-first-run` (D8). Verify that the runtime tests build and that every existing launch passes the same arguments as before.
- [ ] 4.2 Add `DataResetTests` with the full reset of D8, with `defaultDataDirectory: true`, so with the real keychain, and one copy of the app throughout. Write `First Run` before the first launch, then set up two profiles, a changed setting, "Warn before quitting" on, a `beforeunload` page and slow downloads in a normal and an incognito window, and check that the keychain item exists. Reset, wait for Clair's process to end, and check that the data folder, caches, preferences and keychain item are gone, then poll with `Harness.wait(for:until:)` until no `Clair*.CHROME_DELETE` is left. Relaunch with 4.1's option and `searchSuggestions: true`, and check that onboarding shows. Verify that it passes in the quality checks. *Written, and it compiles; it waits for a run of the quality checks on this branch.*
- [ ] 4.3 Add the test with `--user-data-dir`, which closes every browser window before the reset (F10), checks that Clair quits and the copy's folder is gone, and finds the default data folder, the preferences, the keychain item, a leftover in `~/Library/Caches` and a web app made from the default folder untouched. Verify that it passes in the quality checks. *Written, and it compiles; it waits for a run of the quality checks on this branch.*
- [ ] 4.4 Add the test that a launch deletes leftover `Clair.CHROME_DELETE` folders beside the default data folder and in the caches. Open a page that loads, so the sweep isn't held back, and poll for over 3 minutes, its fixed cap (F4). Verify that it passes in the quality checks. *Written, and it compiles; it waits for a run of the quality checks on this branch.*
- [ ] 4.5 Compare the three runtime jobs' durations with the new class in group 3. Verify that the longest and shortest differ by 5 minutes or less, or tell the author which classes to move.

## 5. Docs and release note

- [x] 5.1 Add "Resetting Clair" to `docs/native-window.md`: the method, the hook, the order of the wipe and the other data folder's rule. Verify that its links resolve.
- [x] 5.2 Add a Changie fragment, kind New. Verify that `.changes/unreleased/` holds it.

## 6. Whole-feature check

- [ ] 6.1 On a signed build with a throwaway macOS user, reset Clair with an update waiting. Verify that the update installs, macOS shows no keychain prompt, and the next launch runs the new version and shows onboarding.
- [ ] 6.2 Run `openspec validate --all --strict`. Verify that it passes.

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request.
