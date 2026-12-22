# Clair

Clair is a macOS web browser in the style of Arc, built on ungoogled-chromium. It targets Apple Silicon only, with macOS 15.6 as the minimum. Its interface is native: a Swift framework, `ClairUI`, that Chromium loads at start-up, with WebUI only for Chromium's internal pages. Only the main browser window, with its child panels and popovers, has to be written in AppKit; anything else, new or old (dialogs, Settings, About, onboarding, another window), may be SwiftUI. "AppKit and SwiftUI" in `docs/native-window.md` describes the pieces the browser window shares and the traps.

Patch Chromium whenever a change needs it. A patch to an existing Chromium file can conflict on a version bump and then has to be fixed, but that cost is expected and acceptable. Don't work around Chromium to avoid a patch: no duplicating its logic, contorting `ClairUI` or overlay code, or settling for weaker behavior. Prefer the patch whenever it gets the behavior we want with less or cleaner code. Keep each patch small and focused, so it is easy to rebase. New source files go in `engine/overlay/`, and the native interface in `ClairUI`. Clair's own patches are in `engine/patches/clair/`, listed in `engine/patches/series`; keep the original headers of patches copied from other projects. Every file in `engine/`, except the build steps' tests (`engine/steps/*.test.sh`), is an engine input, so changing one changes the engine key. `README.md` lists what each folder holds. Releasing is described in `docs/releasing.md`, how Clair updates itself in `docs/updates.md`, and the architecture decisions in `docs/adrs/`.

## Planning: OpenSpec

The work is planned as OpenSpec changes in `openspec/changes/<name>/`, each with `proposal.md`, `design.md`, `specs/` and `tasks.md`. Change 1, `ship-plain-ungoogled-build`, is archived in `openspec/changes/archive/2026-11-05-ship-plain-ungoogled-build/`: its `proposal.md` holds the product decisions, the roadmap and the MVP feature list, and its `arc-reference/` the Arc behavior references. Its capability specs are in `openspec/specs/`. A change that copies Dia keeps its probed screenshots and measurements in its own `dia-reference/`, indexed by a README, and they move with it when it's archived.

OpenSpec's CLI and its `openspec-*` skills are installed on each machine, not in the repository (see "Development tools" in `docs/building.md`).

When work needs a change, following OpenSpec's own guidance:

- **A change is required for:** new features or behavior; breaking changes (the `ClairHost.h` contract, data formats, identifiers); architecture changes or new patterns; performance work that changes behavior; security changes; anything that takes several steps or touches several systems, such as `ClairUI` and the engine.
- **No change is needed for:** bug fixes that restore specified behavior; typos, formatting and comments; non-breaking dependency updates; configuration and environment changes; tests for existing behavior; documentation fixes. Such work may still correct a spec directly where it was wrong.

- A change is proposed, implemented and archived in one pull request, unless the author says otherwise for that change: its artifacts, the code, the ticked tasks, the delta specs synced into `openspec/specs/`, and the change moved to `openspec/changes/archive/`. Open the pull request once the work is complete. CodeRabbit reviews it on demand, and only once. Title it for what the implementation does (`feat(native): …`).
- Read the change's proposal, design and specs before implementing anything: they say what the code must do, archived or not. Where the code disagrees with them, fix the code. Changing what they specify needs the author's agreement first; an implementation detail in `design.md` that turned out different is corrected as the work goes and mentioned in the pull request.
- Mark a task `- [x]` once its work is done and its local checks pass. Don't wait for CI or the merge queue to tick one: the pull request can't merge until they pass. A task that can only be verified after the merge stays unticked, with a note of what it waits for.

## Building: engine and app

Never fetch Chromium or build it by hand on the development machine; only `engine.yml` builds it. The build is split in two, and `docs/building.md` describes all of it.

- **Engine:** the patched Chromium. `engine.yml` builds it only on the self-hosted Mac (`docs/runner.md`), when it's started by hand, and publishes the prerelease `chromium-engine-<key>` to `clairbrowser/engine`; this repository's releases and tags are app releases only. To read an engine, pass `--repo clairbrowser/engine` to `gh release`. The key is `scripts/engine/engine-key.sh`'s hash of the engine's inputs: the ungoogled pin, `build.sh`, everything in `engine/` except the build steps' tests, `native/ClairHost.h` and the compiled-in branding.
- **Building a branch's engine:** push the branch, then `gh workflow run engine.yml -f ref=<branch>`, and read the log. That runs `main`'s `engine.yml` against the branch; when the branch changes `engine.yml` itself, add `--ref <branch>`. The Mac keeps its workspace, so a patch fix rebuilds incrementally. Start a branch's engine build whenever its work needs one, without asking the author first, except on `engine-update` (see below).
- **App:** `ClairUI`, packaging, signing and Sparkle. It builds in minutes against the prebuilt engine for the current key.
- **Merge gate** (`ci.yml`, required): which jobs run follows from the event and the changed paths alone, as the table at the top of `ci.yml` says. A pull request runs only Linux jobs (`Lint`: `shellcheck -S warning`, `actionlint`, `openspec validate --all --strict`, the Changie, appcast and project format checks; the engine check; the Linux script tests when a script changed), and never builds on a Mac. Its merge group runs them again, with each macOS job whose area changed: `ClairUI`'s build, unit tests and localization check (`native`), the script tests (`mac_scripts`), and the builds of the runtime suite (`runtime_build`) and the probe (`probe_build`). `.github/scripts/merge-gate/changed-areas.sh` is the path map; a change to documentation, `openspec/`, `.changes/`, `.sparkle/`, `crowdin.yml` or `version.txt` runs no macOS job. A draft PR runs the same jobs as any other. A PR that changes what the patch check applies also runs it (about 20 minutes on a hosted Mac) unless its key's engine is published, and its engine check fails until it is. No hosted workflow compiles Chromium. No job may decide what to skip from an earlier run or a file tree: only from the event and the changed paths. Never add a macOS job or matrix entry: the organization runs at most 5 hosted macOS jobs at once.
- **Local checks.** Run only the tests that cover the change: `xcodebuild … test -only-testing:ClairUITests/<Suite>` for each suite whose code changed or that tests the views it touches. A pull request's own run builds and tests nothing on a Mac, so these are the only checks before the merge queue; a failure there removes the PR from the queue. The merge group runs all of `ClairUI`'s unit tests, so don't run the full suite locally unless the author asks. Run `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh --states … --modes …` with only the states and modes the change touches.
- **Quality checks** (`quality.yml`): package the app from the engine and run the runtime suite in `tests/runtime/`. They gate releases, not merges. They run every night at 07:00 UTC on `main`'s latest commit, in each release, and when the author starts them by hand; no pull request, merge group or push runs them, and an agent never starts them ("Testing policy"). A failed night re-runs its failed jobs once (`retry-quality.yml`), then opens a `quality-failure` issue that links the commits merged since the last pass; fix it from there. No release ships with quality checks failing or unfinished: the release runs the suite on its own commit and stops if it fails. The suite runs as three groups of test classes, one job each, listed in `.github/scripts/quality/runtime-test-group.sh`. Whenever you read a run's results, read the three jobs' durations, their slowest tests and any test that passed on its retry. If the longest job and the shortest differ by more than 5 minutes, tell the author which tests in the longest job's classes "Runtime tests" says to merge, move to a unit test or remove; suggest moving classes between groups only when there are none, since that shortens no job's work.
- **Engine update PR:** a bot keeps one draft PR open from the branch `engine-update` that moves the ungoogled pin, marks it ready once its patch check passes, and lists in a comment the patches that don't apply. Fix them by pushing to `engine-update`: each push re-runs the patch check. Never force-push or rebase that branch, and don't start its engine build for the author; once the author has, the bot stops moving its pin. See "Updating the engine" in `docs/building.md`.
- **The self-hosted Mac** never runs pull request jobs, especially not fork PRs. Release secrets live in the `release` environment, and engine builds and quality checks never see them. Never run `.github/scripts/runner/prepare-runner.sh` on it: it deletes Xcode versions and simulators.
- Every macOS job and the self-hosted Mac use Xcode 27.
- Read job logs with `gh run view --job <id> --log`, or with `gh api --allow-escape-sequences repos/clairbrowser/clair/actions/jobs/<id>/logs`. Fix what they show, then push.

To run the current `ClairUI` against the published engine for the checkout, use `scripts/run-local.sh` (see `docs/building.md`). It launches Clair with a throwaway profile and the mock keychain. The runtime suite (`tests/runtime/run.sh`) may also run locally, but it deletes the current user's Clair data, keychain item and preferences; hosted runners remain the default. The author prefers few external packages on the development machine: ask before adding one.

## Comparing with Arc or Dia, and driving the UI

To compare Clair with Arc or Dia, or check a UI change by hand, use the probe tooling in `tests/probe/` (see its `README.md`): an XCUITest probe that drives any of them (Arc ignores synthetic mouse events), a test copy of Clair with a throwaway profile and the mock keychain, a page server with deliberately slow responses, 60 fps screen recordings, and pixel measurements. Improve the tooling there rather than rebuilding it in a scratchpad.

- Start Clair with `tests/probe/launch-clair.sh`, never another copy: XCUITest attaches to whatever Launch Services knows, and can launch the runner's build with the author's real profile and keychain.
- The first probe run and the first debugger attach each show a macOS permission prompt on the author's screen, and the probe needs automation mode once. Ask the author rather than waiting on a hung run, and never kill an attached `lldb`: that kills the app.
- Write every probe loop and multi-step helper as a script file, never inline (see "Scripts").
- Don't commit the screenshots or recordings.

## Text in ClairUI

"Localization" in `docs/native-window.md` has these rules in full.

- **Lookups.** Every piece of text `ClairUI` shows is a lookup in its string catalog, `native/ClairUI/Localizable.xcstrings`, with the English as the key, ClairUI's bundle and a comment for translators: `String(localized: "Close Tab", bundle: #bundle, comment: "…")`, or `Text("…", bundle: #bundle, comment: "…")`.
- **Counts and names.** A sentence with a count or a name is one lookup with the value interpolated, never joined from pieces, and English's plural forms go in the catalog.
- **Text that isn't Clair's.** Text from the user, a website, an extension or Chromium is shown as it comes, through `Text(verbatim:)` or a plain `String`. A literal with words in it there, or in an AppKit label, button, alert, title, tooltip or placeholder, is Clair's wording and needs a lookup.
- **Chromium's menus.** Find Chromium's menu items by their command tags, never by their titles, which are in Chromium's language.
- **Checks to run.** Sync the catalog after changing a string. `scripts/check-localization.sh`, in the merge gate, checks the bundle, plain literals, that the catalog is synced, the translators' comments and the catalog's languages. It can't see a sentence joined from pieces or a menu item found by its title.
- **Translations.** They are made in Crowdin and arrive through the `l10n_crowdin` pull request that `.github/workflows/crowdin.yml` keeps. Never write them into the catalog by hand, and import translations made elsewhere into Crowdin first ("Translations made outside Crowdin").
- **Languages.** A language ships only once it's listed in `crowdin.yml` and in `"supported"`, following "Shipping a language".

## Layout and observation in the browser window

The window is idiomatic AppKit (`adopt-idiomatic-appkit-window`, [ADR 005](docs/adrs/005-how-the-browser-window-is-laid-out-and-kept-up-to-date.md)); code in the browser window follows its rules, and "AppKit and SwiftUI" in `docs/native-window.md` has them in full, with the traps and the frames that are still set by hand.

- **Containers and anchors.** Lay out with `NSStackView` and `NSGridView`, and write constraints with layout anchors only for what a container can't say (an overlap, a centre, a ratio), made once and turned on with `NSLayoutConstraint.activate`. Add a view with `addSubview(constrained:)`. Don't set frames by hand, but for the engine's views, layers or drawing in a view's own bounds, and animation transforms.
- **Sizes and priorities.** A view's size is its `intrinsicContentSize`, never a size function or `fittingSize`. Text (`NSTextField.label`) truncates first; controls (`IconButton`, `NSImageView.symbol`) resist at `.control`, above a stack view's edge insets. No required constraint may fail at 500 × 300 or at a 164 pt sidebar.
- **Reading the model.** Read `@Observable` state in `layout()`, `updateConstraints()`, `updateLayer()` or `draw(_:)`, or a view controller's `viewWillLayout()` or `updateViewConstraints()`; AppKit runs them again when what they read changes. Read narrowly. Popovers, focus, animations, split view collapses and calls to the engine go in a `ModelEffect`, never in a layout pass; a view has no observation code of its own.
- **Checks to run.** For each view you add or convert: a unit test with `expectSoundLayout(of:sizes:)` at its smallest and largest sizes, and an observation test that changes the model and finds the view updated after a layout pass with nothing telling it; then `tests/probe/resize-walk.sh --states` with the window's states it touches, and `tests/probe/compare.sh --states` with the states that show it (`--list` gives each state's group) and `--modes` with the modes that change it. The runtime suite fails on any layout fault Clair logs.

## Testing policy

These rules hold for every test, at any layer. The three sections after this one have the details for unit tests, runtime tests and their upkeep.

- **Don't add a test for:** a cosmetic change (a colour, a spacing, an icon, copy), which `tests/probe/` compares locally; a plain pass-through, or what AppKit or Foundation do by themselves; documentation, OpenSpec, Changie or Sparkle files; or, in `tests/runtime/`, the cases a unit test's arguments already walk.
- **Use the cheapest layer that proves it,** in this order:
  1. a unit test in `ClairUITests` that isn't `@MainActor`;
  2. a `@MainActor` unit test in `ClairUITests`;
  3. a `*.test.sh` beside its script, kept portable to Linux unless it tests a macOS-only tool;
  4. `tests/runtime/`, as the last resort, only for a seam that needs the real engine, the packaged app or real windows;
  5. `tests/probe/`, run locally, for how something looks or resizes.
- **Keep tests fast and safe to run in parallel.** The unit tests will be split across processes, so: no fixed sleep (`Task.sleep`, `Thread.sleep`), wait on a condition; no `UserDefaults.standard` and no fixed path under `/tmp`, give each test its own defaults suite and temporary folder; close every popover and window a test opens; put `@MainActor` only on what needs it; keep suites small and named after the source file they test, so they can be shared out; and when behavior changes, update or delete the tests of the old behavior instead of adding new ones beside them.
- **Never start `quality.yml`:** not with `gh workflow run`, not by re-running a run, not to time a test or to check a fix. Only the author starts it by hand. After changing `tests/runtime/`, check locally that the suite compiles (`xcodebuild -project tests/runtime/ClairRuntimeTests.xcodeproj -scheme ClairRuntimeTests -destination "platform=macOS,arch=arm64" build-for-testing`) and leave running it to the nightly run.

## Unit tests in ClairUI

The merge gate runs every test in `native/ClairUITests` on a hosted Mac, so each one has to earn its time there. `docs/testing.md` has the reasons, with examples from the suites, and says which layer a test belongs to.

- **Write a test for:** a spec scenario about behavior that no test covers, here or in the runtime suite; a regression, with the bug named in its comment; a real edge case (none, one or many, the 500 × 300 window, the 164 pt sidebar, Reduce Motion, incognito, a split, a cancel that must change nothing, bad input); and the one layout test and one observation test each view needs.
- **Don't write a test for:** a constant, a default or a hard-coded title, symbol or colour; a plain pass-through to the host; what AppKit, SwiftUI or Foundation do by themselves; the fakes, unless other suites rely on the behavior without checking it; the plain path that an edge-case test already walks; a variant that takes the same branch as an existing test; how a view looks (a colour, an opacity, a spacing, an animation's curve), which the probe compares; or, through a window, a decision that a test of its logic pins. Give a parameterized test only the arguments that change the outcome.
- **Data formats stay pinned.** A test that pins a preferences key, a stored format or an identifier the runtime suite finds is kept, although it reads like a test of a constant.
- **Cost.** A test that opens a window or runs the run loop needs a reason a test of the logic can't serve: those suites are a seventh of the tests and three quarters of their time. Put a decision in a function that needs no view, and test that. Wait until a condition holds, never for a fixed time; to show that nothing happens, make the wait a closure the test replaces. Don't assume a window as wide as the test asked for: a hosted Mac's smaller screen can cut it.
- **Layout checks.** A suite that calls `expectSoundLayout` takes the `.readsTheLayoutLogAfterEachTest` trait ("AppKit and SwiftUI" in `docs/native-window.md`).
- **Removing one.** Delete it with the helpers only it used; never disable it or comment it out.

## Runtime tests

Each test in `tests/runtime/ClairRuntimeTests` launches the packaged app: 6 s before its first step and 26 s on average, every night and before a release, and one that fails there fails `main` for everyone who merged that day. The answer to "does this need a runtime test?" is no, unless the layer table in `docs/testing.md` says otherwise.

- **Which layer.** A decision `ClairUI` makes is a unit test against `FakeHost` and `FakeBrowser`. Engine C++ that includes no Chromium header is a script test that compiles it alone (`scripts/engine/order-key.test.sh`). A runtime test is for what needs the engine, a real relaunch, the data folder or the keychain, the package (Sparkle, the first run), another process (an extension, a link from another app), or the keyboard or pointer crossing between `ClairUI` and a page. Its comment says which.
- **Don't write one for:** what a unit test pins (a title, a menu's items, a list's order or filter, a dialog's wording); how something looks; each branch of a decision (one path through the seam, the branches in unit tests); or what can't run on a hosted runner: a test that always skips is deleted.
- **Extend a launch before adding one.** Look for a test in the class with the same launch (arguments, preferences, profiles, pages) and add the steps there. A new test function needs a launch the others can't share, or a state their steps would spoil. Keep a scenario under about 60 s, with a message on each assertion that names its step.
- **Cheap.** Wait on a condition (`Harness.wait`, `waitForTabs`, `waitForExistence`); a `Task.sleep` needs a comment saying what can't be waited for, and a wait the harness lacks is added to the harness. To show that nothing happens, check once after a later step, not after a sleep for each case. Shorten clocks through the test's environment. Load only `tests/runtime/pages`, never the real network. Check everything a relaunch can show after one relaunch.
- **Kept whatever else goes:** what the build-pipeline spec's "Runtime suite contents" and "Native window coverage" list.

## Maintaining tests

Each time a change adds or changes a test, at either layer:

- **Read first.** Read the whole suite or class the test lands in before writing it.
- **Merge or remove what it supersedes**, in the same pull request: a test whose path the new one walks, a variant that now takes the same branch, a runtime test whose decision moved into `ClairUI`.
- **Say what it cost** in the pull request. For a runtime class: its time in the latest run on `main`, the launches and relaunches added and removed, and what was merged or removed to make room, or why nothing could go; then read the class's time in the first nightly run after the merge and follow up if it grew by more than that predicts. Never start a quality run, to time it or otherwise. For unit tests: how many were added and removed in suites that open a window.
- **A retried pass is a bug.** `run.sh` retries a failed test once. A test that failed and then passed (`Test Case … failed (` in the job's log) is fixed or deleted, in a pull request of its own if need be, never left to the retry and never given a longer timeout to get by.

## Git and PRs

- Before starting any work, open a new worktree for it (Claude Code's `EnterWorktree`, which puts it in `.claude/worktrees/` on its own branch from `origin/main`), and work only there, never in the main checkout. Everything reaches `main` through a PR, never a push.
- Use Conventional Commits (`feat:`, `fix:`, `build:`, `ci:`, `docs:`, `chore:`…) for commits and PR titles; the PR title becomes the squash commit message. A user-facing change adds a Changie fragment in the same PR (`changie new`). CI, refactors and docs don't.
- After opening a PR, and each time before queueing it again, fetch `main`, rebase the branch onto `origin/main` and push it with `git push --force-with-lease`; `engine-update` is the exception and is never rebased. Then queue its merge with `gh pr merge <number> --squash`, which sets it to join `main`'s merge queue by itself once its checks pass and it's approved. Then wait for it in the background, one watcher per PR, so each PR's result is reported as soon as it happens. Use GitHub's event streams first: `gh event listen --resource <PR URL> --event <types> --timeout 30m`, with `com.github.pull_request.check_suite.status.changed.v1` for the checks, `….review.submitted.v1` for a review and `….state.changed.v1` for the merge. An event only says that something changed, and none from before the listener attached is replayed: read the PR once it prints `Listening for events.`, and again after each event. The listener exits after its first event, and each check suite sends its own, so run it again, or pass `--follow`, until `gh pr checks` shows every check finished.
- Where event streams aren't available (a `gh` without the `event` command, or a 403 saying event subscriptions aren't enabled for the account, which a retry won't change), wait with `gh pr checks <number> --watch --fail-fast` for the checks and `gh run watch <id> --exit-status` for one run. Where only a loop will do (CodeRabbit's review, the merge queue), write it as a script file, never inline (see "Scripts"). Read each value with its own `gh … --jq` call, give the loop a time limit, end it on changes requested as well as on approval, and have it print the PR's review decision, checks and unresolved threads however it ends.
- `main` requires one approval on a PR, and CodeRabbit gives it. Its reviews are limited, so it reviews only a PR labelled `ai-review` (`.coderabbit.yaml`), and only once: what the PR holds when the label is added, and no later push. Judge each PR you open, once its work is complete:
  - **It warrants a review**, being large or complicated: add the label (`gh pr edit <number> --add-label ai-review`) without asking the author first, and report that you did.
  - **It doesn't:** approve it straight away with the comment `@coderabbitai approve`, and report that it was approved without a review.
  - **The author says otherwise:** add the label to a PR they want reviewed, and approve one they say needs no review.
- The review arrives within about 20 minutes of the label, and approves the PR when it finds no issues. Its check passing only means the review ran. Read its decision (`gh pr view <number> --json reviewDecision,mergeStateStatus,reviews`) and its inline threads, which that command doesn't return (the PR's `reviewThreads`, through `gh api graphql`), before calling the PR ready, and read them directly once 20 minutes have passed, whatever the watcher says. If it says its review limit is reached, wait the time it gives and ask once with the PR comment `@coderabbitai review`.
- Answer every CodeRabbit finding: check it against the code, then either fix it or reply in its thread with the technical reason it stands, and resolve the thread. A finding in the review's summary has no thread; answer it in a PR comment. Push the fixes and run the local checks they call for again. CodeRabbit won't review the fixes, so once every finding is answered and its fixes are pushed, approve the PR with `@coderabbitai approve`.
- The merge queue runs the merge gate on the commit that will land, with the macOS jobs the PR's own run never ran, then merges it. The quality checks run that night, not in the queue. A merge group that fails removes the PR from the queue: fix it and queue it again. Afterwards, remove the worktree, then switch the main checkout to `main` and pull; if it has local changes, stop and ask the author rather than switching. A branch can't be pushed to while its PR is in the queue.
- For a PR that changes the engine key: every push restarts the patch check unless that key's engine is published, so build the engine first and push docs afterwards. Before rebasing it, check whether `main` has changed an engine input since the branch was cut (`git diff --name-only HEAD...origin/main`, against the inputs `scripts/engine/engine-key.sh` hashes). If it has, build the rebased branch's engine before queueing it: the queue checks the key of the merged result, not the branch's.

## Identifiers: never change these

- Bundle ID: `com.clairbrowser.clair`
- Data folder: `~/Library/Application Support/Clair`
- Keychain item: "Clair Safe Storage"
- Sparkle feed: `https://github.com/clairbrowser/clair/raw/main/.sparkle/appcast.xml`
- Version scheme: `0.y.z` until the MVP, which becomes `1.0.0`. The build number is the commit count. The Chromium version stays what websites and extensions see.

## Scripts

Shell scripts target macOS: `/bin/bash` 3.2 and the BSD userland. Validate inputs that end up in XML or shell, and keep each script's test file, which sits beside it, up to date.

A script about how the CI itself works goes in `.github/scripts/`; one about the product, with CI merely being what runs it, goes in `scripts/`. See "How to determine where a script should live" in `scripts/README.md`. A new script is added to its folder's `README.md`.

Whatever the agent runs that has a loop or several steps is written as a `#!/bin/bash` script file and run from there, never inline: the agent's shell is zsh, which doesn't word-split `$var`, so a loop over `"name x y"` passes one argument and `set -- $state` leaves one.
