# Tasks

## 1. Check the unknowns

- [ ] 1.1 On a signed build, delete the "Clair Safe Storage" item from Clair's own process with `SecItemDelete` and confirm macOS shows no prompt. Record the result in design.md's risks; if it prompts, ask the author before going on.
- [ ] 1.2 Read `DeleteAllShortcutsForProfile` and what it calls, and confirm it can run after `BrowserProcess` is gone (design D5). Record in design.md which place it runs in.
- [ ] 1.3 Confirm that the overlay may depend on `chrome/browser/downgrade`'s helpers (GN visibility), and that nothing can stop the quit after `-deleteAllDataAndQuit` returns with `IsTryingToQuit()` true (D2). Record what was found in design.md.

## 2. The engine

- [ ] 2.1 Add `-deleteAllDataAndQuit` to `native/ClairHost.h`, with a comment on what it deletes and when it's dropped, and to `FakeHost`. Verify that `ClairUI` and `ClairHostObjCxxTests` build.
- [ ] 2.2 Add `clair_data_reset.{h,mm}`: the request and the quit (D2), the rename and the detached delete with its fallback (D3), the preferences and the keychain item (D4), web apps (D5), and the rule for another data folder (D6). Verify by review against the spec's scenarios; the runtime tests in 4 exercise it.
- [ ] 2.3 Add the launch's sweep of `Clair*.CHROME_DELETE` in `~/Library/Caches` (D3). Verify with 4.3.
- [ ] 2.4 Add `engine/patches/clair/data-reset.patch` with its header, calling `clair::DeleteDataIfRequested()` after `ShutdownPostThreadsStop` and compiling the new files, and list it in `engine/patches/series`. Verify that the patch applies to the source on the runner's shared volume without writing there.
- [ ] 2.5 Build the branch's engine (`gh workflow run engine.yml -f ref=<branch>`). Verify that `chromium-engine-<key>` is published for the branch's key.

## 3. The interface

- [ ] 3.1 Add the destructive role that needs a click to `ClairDialogButton`, with the first focus on Cancel (D7). Verify with new `ClairDialog` unit tests for Return, a click, the key cap and focus, and that the existing dialog tests pass.
- [ ] 3.2 Add `DataResetDialog` and the Advanced page's card (D7). Verify with unit tests for the wording, Cancel, the click calling the host once, and the dialog not stacking.
- [ ] 3.3 Sync the string catalog with the new strings and their comments. Verify with `scripts/check-localization.sh`.
- [ ] 3.4 Check the card and the dialog by eye in light and dark and with `--double-strings`, on a copy started with `tests/probe/launch-clair.sh`. Verify that nothing clips, and that after a reset there the author's own preferences are unchanged.

## 4. Runtime tests

- [ ] 4.1 Add `DataResetTests` with the full reset of D8: two profiles, a changed setting, "Warn before quitting" on, a `beforeunload` page and a slow download; then the folders, preferences and keychain item gone, and onboarding on the next launch. Verify that it passes in the quality checks.
- [ ] 4.2 Add the test with `--user-data-dir`, which finds the default data folder, the preferences and the keychain item untouched. Verify that it passes in the quality checks.
- [ ] 4.3 Add the test that a launch deletes leftover `Clair.CHROME_DELETE` folders beside the data folder and in the caches. Verify that it passes in the quality checks.
- [ ] 4.4 Compare the three runtime jobs' durations with the new class in group 3. Verify that the longest and shortest differ by 5 minutes or less, or tell the author which classes to move.

## 5. Docs and release note

- [ ] 5.1 Add "Resetting Clair" to `docs/native-window.md`: the method, the hook, the order of the wipe and the other data folder's rule. Verify that its links resolve.
- [ ] 5.2 Add a Changie fragment, kind Added. Verify that `.changes/unreleased/` holds it.

## 6. Whole-feature check

- [ ] 6.1 On a signed build with a throwaway macOS user, reset Clair with an update waiting. Verify that the update installs, macOS shows no keychain prompt, and the next launch runs the new version and shows onboarding.
- [ ] 6.2 Run `openspec validate --all --strict`. Verify that it passes.

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request.
