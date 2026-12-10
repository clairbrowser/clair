# Tasks

This change touches the engine and `native/ClairHost.h`, so the engine key changes and it needs an engine build. The engine work (groups 1 and 2) is pushed and built before the `ClairUI` work, because every push to a PR whose engine isn't published restarts the patch check.

- **"CI"** is the merge gate in `ci.yml`: `ClairUI`'s build and unit tests, the script tests and `openspec validate --all --strict`.
- **"Engine build"** is `gh workflow run engine.yml -f ref=<branch>` passing and publishing `chromium-engine-<key>`.
- **"By hand"** means a test copy from `tests/probe/launch-clair.sh --first-run` (task 1.1), driven with the probe.
- **D-numbers** are `design.md`'s decisions.

## 1. Tooling

- [x] 1.1 Add `--first-run` to `tests/probe/launch-clair.sh`, passing `--force-first-run` in place of `--no-first-run`, and describe it in `tests/probe/README.md`. Verify that the script's test covers the option's arguments and CI's script tests pass.

## 2. Engine: the state, the hold and the contract

- [x] 2.1 Read every caller of `GetBrowserWindowCreationStatusForProfile`, `StartupBrowserCreator`'s three `--no-startup-window` checks, and `AppController`'s reopen and its opening of links from other apps in the runner's Chromium source, and record in `design.md` (D2 to D4) where each hook goes and which callers need the request stopped earlier. Verify that D2 to D4 name the hooked functions and list each caller with how a refusal reaches it.
- [x] 2.2 Add `+showOnboarding` to `ClairUIEntryPoint` and `-finishOnboarding` to `ClairHost` in `native/ClairHost.h`, with the comments the header's other calls have, and stub both in `ClairUI` so it builds. Verify that `ClairUI` builds in CI.
- [x] 2.3 Add `clair_onboarding.{h,mm}` to `engine/overlay/chrome/browser/clair/` (D1, D2): the Local State preference, registered through `clair::RegisterLocalStatePrefs`; setting it on a first run; `OnboardingHoldsWindows()`; calling `+showOnboarding` once the startup profile is ready, or opening the window and clearing the preference for a `ClairUI` without the method; and `finishOnboarding`, which clears it and runs the held startup launch. Verify by the engine build compiling it, and by task 2.7's runtime tests.
- [x] 2.4 Add `engine/patches/clair/onboarding.patch`, listed in `engine/patches/series`, with the hooks 2.1 recorded: the startup hold, the creation refusal and the Dock reopen (D2, D3). Each hunk only calls the overlay. Verify that the patch check applies the series with no fuzz, and that each hunk meets `chromium-engine`'s "The onboarding hook".
- [x] 2.5 Keep an import's Today tabs in Local State when no window group is open and onboarding is unfinished, write them when the first window group opens, check each as `WriteTodayIn` does before keeping or counting it, count the kept ones as imported, skip one already kept, remove one from the list once it's written or found already in its Space, after the member's restored tabs are in place, keep and retry a profile's tabs whose member can't be made, and drop one whose profile or Space is gone (D5). Verify by task 5.3's runtime test.
- [x] 2.6 Describe the hook, the preference and the two contract calls in `docs/native-window.md` and, for the patch, in `docs/building.md`'s list of Clair's patches if it has one. Verify that the docs name files that exist.
- [x] 2.7 Push the branch and start the engine build. Verify that it passes and `chromium-engine-<key>` is published in `clairbrowser/engine`.

## 3. The import's steps, shared

- [x] 3.1 Add `ImportStepContent` and build `ImportDialog.page(for:)` from it; move the step views out of `private` (D6). Verify in CI: the existing `ImportFlowTests` and `ClairDialogTests` pass unchanged, and a new unit test finds each step's page equal in title, message, buttons and width to what `page(for:)` gave before.
- [x] 3.2 Verify by hand that the import dialog from the Clair menu looks and behaves as on `main`, with `tests/probe/compare.sh` for the dialog's states if a group covers them, or screenshots of each step before and after otherwise.

## 4. The onboarding window

- [x] 4.1 Add `OnboardingModel` with its three screens and their transitions (D7). Verify with unit tests in CI: Next; Skip on each import step; no transition from a screen to an earlier one; a completed and a failed import leading to Continue; Get Started calling `finishOnboarding` exactly once.
- [x] 4.2 Add `WelcomeWords` and the "Welcome" catalog key with its translator comment (D9), and sync the catalog. Verify with unit tests in CI against a fixture bundle: the round from an English, a French and an unshipped starting language; a language without the word left out; no translations giving one word. Verify that `scripts/check-localization.sh` passes.
- [ ] 4.3 Add `WelcomeWordView` and the welcome screen: the app icon, the cycling word, Next (D9). Verify by hand with `--language fr`: the first word is French's once its translation exists, else "Welcome"; with Reduce Motion the word stays; VoiceOver reads it once and announces no change. The French first word was checked by hand; the author skipped the Reduce Motion and VoiceOver checks, so the task stays open: those two rest on `WelcomeWordView` reading `accessibilityReduceMotion` and giving the word one constant accessibility label, untested.
- [x] 4.4 Add the import screen, drawing `ImportStepContent` with Skip and Continue, and attaching the access and Safari file panels to the onboarding window (D6). Verify with a unit test in CI that each step before the import runs has Skip, Back only where the dialog has it, and the dialog's default button; that the progress has no button; and that the summary's one button is Continue, with no Skip and no Done. By hand: each step matches the import dialog's content at the same width.
- [x] 4.5 Add the location bar screen with `LocationBarPicker`, its title and message, and Get Started as its only button. Verify with a unit test in CI that choosing writes `ToolbarPreference`. By hand: the drawings are sharp at the screen's size in Light and Dark Mode.
- [x] 4.6 Add `OnboardingWindowController` and wire `+showOnboarding` and Get Started to it in `NativeLayer` (D2, D7): the window's style, size and place, its accessibility identifiers, and bringing it forward when shown again. Verify by hand that the window has no title bar buttons, doesn't resize, and Cmd+W leaves it open.
- [x] 4.7 Disable the menu items D8 lists while onboarding shows, Chromium's by command tag, and have `UpdateController` refuse a silent relaunch. Verify with unit tests in CI: each of Clair's items validates as disabled with onboarding showing and as before without, and the update controller reports a silent relaunch unsafe.
- [x] 4.8 Describe onboarding, its files and how to run it by hand in `docs/native-window.md`, and add a Changie fragment (`changie new`). Verify that the doc names files that exist and the fragment is under `.changes/unreleased/`.

## 5. Runtime suite

Tasks 5.1 to 5.3 ran on hosted runners (`quality.yml` on the branch, run 48438840962) instead of locally. The suite's reset deletes the current user's Clair data and kills every process named `Autoupdate` or `Updater`, which on the author's Mac includes other apps' updaters.

- [x] 5.1 Update `AppTests.testLaunchWithoutTheFirstRunPage` to finish onboarding through its buttons before its checks. Verify by running it locally against the engine from 2.7, and it passes.
- [x] 5.2 Add `OnboardingTests`, launching with `--force-first-run` (D10): onboarding shows and no browser window does; Cmd+N and reopening the app open nothing; quitting on the import screen and relaunching without `--force-first-run` shows onboarding again; Get Started with Sidebar chosen opens a window with no toolbar, and a relaunch shows no onboarding; a link sent during onboarding opens nothing and leaves onboarding showing (D4). Verify by running the class locally, and it passes.
- [x] 5.3 Add to `OnboardingTests` an import from the Arc fixture in onboarding: the summary counts its Today tabs, Get Started shows them in their Spaces, and quitting before Get Started then skipping the import still shows them. Verify by running it locally, and it passes.

## 6. Integration

- [x] 6.1 Before queueing, fetch `main` and check whether it changed an engine input since the branch was cut; if so, merge `main` and build that engine first. Verify that the PR's engine check passes for the merged key.
- [x] 6.2 Push, then run CI and `gh workflow run quality.yml --ref <branch>` on the last push. Verify that both pass, compare the three runtime jobs' durations, and move `OnboardingTests` between groups in `.github/scripts/quality/runtime-test-group.sh` if they differ by more than 5 minutes.
- [ ] 6.3 Check the whole flow by hand: a new data folder through to the first window with Toolbar and with Sidebar; an import from Arc and from Safari's file; Skip; quitting on each screen; Light and Dark Mode; Reduce Motion; VoiceOver; a French system. Verify that each matches `specs/onboarding/spec.md`, and put screenshots of the three screens in the pull request. Everything but Reduce Motion and VoiceOver was checked by hand; the author skipped those two, and the screenshots were taken but not added to the pull request, so the task stays open.

## 7. Translations

These follow the implementation PR's merge: Crowdin takes translations only for strings whose English it already has.

- [x] 7.1 Translate "Welcome" and onboarding's other new strings into the 12 shipped languages (`export_languages` in `crowdin.yml`), each in the wording its language's existing translations in the catalog use for the same terms (Skip, Back, Continue, location bar, toolbar, sidebar, Settings). Verify that every new key has a translation in each of the 12 languages, with no placeholder or English left in place.
- [x] 7.2 Once the merge's English strings are in the Crowdin project, upload the translations as `docs/native-window.md`'s "Translations made outside Crowdin" says: in a clean worktree of `main`, put them in `native/ClairUI/Localizable.xcstrings`, run `crowdin upload translations -l <Crowdin id> --import-eq-suggestions` for each language (with `--dryrun` first), then `git restore` the catalog. Verify in Crowdin that each new string shows the uploaded translation in all 12 languages, and that `git status` shows the catalog clean.
- [x] 7.3 Verify that the next `l10n_crowdin` pull request brings the translations into the catalog, and after it merges, by hand with `--first-run`: the welcome round shows 13 words, starting with the system language's. If the pull request leaves them out because they are unapproved, ask the author before approving them in Crowdin. #421 brought all 84 translations, unapproved, and its catalog is the one `main` has after the merge. A build packaged with that catalog, launched with `tests/probe/launch-clair.sh --first-run --language fr`, showed Next as "Suivant" and the word cycling ("Welkom", then "Witaj"); reading the built app's `.lproj` bundles as `WelcomeWords` does gave a round of 13 words starting with French's.

## Workflow follow-up

- After the implementation PR merges and group 7 is done, one docs-only PR ticks the remaining tasks, syncs the delta specs and archives the change.
