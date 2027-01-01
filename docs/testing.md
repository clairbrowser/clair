# Testing

Every check Clair has: where each runs, how long it may take, and why it is set up this way. Also when a test is worth adding and how the suites are kept from growing; `native/CLAUDE.md` and `tests/CLAUDE.md` have those rules in short. [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) records the options that were weighed.

## The shape

A change is checked in four places, each with one job:

| Stage | When | What it is for | Runs on |
| --- | --- | --- | --- |
| Local | Before the pull request | The only build and test of Swift before the merge queue | The development Mac |
| Pull request | Each push | Fast feedback: lint, script tests, the Worker's build, the engine check | Linux, about a minute |
| Merge group | When the pull request is queued | The last check before `main`, on the commit that will land | Linux, and a Mac for each area the change touches |
| Night | Once a night, on `main` | The runtime suite against the packaged app. It gates releases, not merges | Three GitHub-hosted Macs |

A release ships only a commit the suite passed on ([Quality checks](#quality-checks)), unless the author starts it with the checks skipped (`skip-quality`).

## Why it is arranged this way

- **Development speed comes first.** A pull request hears back in about a minute and merges in about five. Every choice below keeps that true without letting a broken build reach users.
- **GitHub's hosted Macs are scarce.** The organization gets at most five at once, on a preview image (`xcode-27`). By day a job can wait a long time, and GitHub cancels one that no runner took after about half an hour ("The job was not acquired by Runner of type hosted"). So Mac work is kept small, and placed where a missing runner hurts least.
- **Mac time follows merges, not pushes.** A pull request is pushed to many times and merged once, so its pushes use no Mac, and the gate's Mac jobs run in the merge queue, each only when the change touches its area. Only someone with write access can queue, so a fork's code reaches these runners only after that.
- **The gate's Mac jobs and the engine's smoke test run on a second provider's runners,** so a merge, or a finished engine, doesn't wait on GitHub's pool. The provider gives two machines at once and a budget of minutes, which is why the gate has two Mac jobs and no more. The runtime suite keeps GitHub's runners.
- **The runtime suite runs at night, not in the queue.** It is over an hour of work across three Macs, and it drives a real app, so it sometimes fails for reasons no change caused: too slow and too unsteady to stand before every merge. At night the hosted Macs are most likely to be free. The cost: `main` can fail the suite for a day, and a failure names a day's merges, not one pull request.
- **A Cloudflare Worker starts the night's run at 07:00 UTC,** 2am in New York in winter and 3am in summer ([`infra/nightly-quality`](../infra/nightly-quality/README.md)). GitHub's own schedule started this repository's runs 5.5 to 11 hours late, in the working day. This is the only place the time is written; the Worker's `cloudflare.config.ts` sets it.
- **No run on a commit already checked.** `ci.yml` has no trigger that runs again on a commit it has checked, which is why it doesn't listen for `ready_for_review`. GitHub takes the newest check run of each name on a commit and counts a skipped required check as passed: a second run with its jobs skipped would show a passed `Merge gate` over a failed engine check, hide the real `Engine check` from `engine.yml`'s re-check, and send the engine update pull request back to draft.
- **One condition a job.** Each job runs by its event and its area, and the table below is the whole of it. Don't add a skip on top of another to save minutes, or a new macOS job or matrix entry: what runs must be readable from a pull request.
- **No test compiles Chromium, and none runs on the self-hosted Mac.** That Mac builds engines and signs releases, has no login session, and never runs a pull request's code ([ADR 001](adrs/001-where-to-build-the-chromium-engine.md)).
- **Every check runs macOS 27.** The hosted runners and the probe have nothing older, so nothing about the window was ever measured on macOS 15 or 26, which Clair supports. A layout fault there shows only when someone uses Clair on one.

## What runs

Every check, and the time it should stay under. The whole merge gate (`.github/workflows/ci.yml`) should take 5 minutes or less, and it holds two Macs at most: `ClairUI tests` and `Script tests (macOS)`.

| Check | What it does | Runs for | Runner | Goal |
| --- | --- | --- | --- | --- |
| `Lint` | shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, the ClairUI project's format | Every pull request push and merge group | Linux | 1 min |
| `Script tests (Linux)` | The tests of the scripts that run on Linux: the engine update, the bundled lists, the translation sync, the gate's own, the steps the patch check runs | The same, when `linux_scripts` changed | Linux | 1 min |
| `Worker build` | Installs the packages of the nightly run's Worker from its lockfile and builds it as a deploy would (`cf deploy --dry-run`). Uploads nothing, and needs no Cloudflare account | The same, when `worker` changed | Linux | 1 min |
| `Engine key`, `Engine check` | Works out the engine key; passes when it is unchanged or its engine is published | Every pull request push and merge group | Linux | 1 min |
| `Patch check` | Fetches Chromium's source and applies every patch, the overlay and the logos (`./build.sh -c fetch prepare`). Compiles nothing | A pull request push, when `patch` changed and the engine isn't published | Linux | 15 min |
| `ClairUI tests` | Builds `ClairUI`, runs its unit tests, checks its text is translatable | A merge group, when `native` changed | Mac | 5 min |
| `Script tests (macOS)` | Two parts. The script tests: every other `*.test.sh`, three at a time, when `mac_scripts` changed. Then "Compile the runtime tests": builds the runtime tests without running them and checks their groups name real classes, when `runtime_build` changed | A merge group, when either area changed | Mac | 4 min |
| `Merge gate` | The verdict: every job above did what this table says. The one required check | Every pull request push and merge group | Linux | seconds |
| `Runtime Tests` (1), (2), (3) | Packages the app from the published engine, verifies it, and runs the runtime suite ([Quality checks](#quality-checks)) | The night, a release whose commit has no passed run, the author by hand | 3 Macs | 25 min each, within 5 min of each other |
| `Smoke test` | Launches a newly built engine and loads a page | Each engine build, before it is published | Mac | 1 min |
| The probe (`tests/probe/`) | Compares a window with Dia's or another build's, and walks the window through its sizes. A development tool: `Lint` shellchecks its scripts, and no check builds, tests or runs it | By hand, when a view changes | The development Mac | |

The areas are in one path map, `.github/scripts/merge-gate/changed-areas.sh`. A change under `.github/workflows/` counts as every area.

| Area | Paths |
| --- | --- |
| `native` | `native/**`, `resources/icon/logo-mono-large.svg`, `resources/icon/logo-mono-sunglasses.svg`, `resources/icon/logo-mono-tile.svg`, `scripts/package/fetch-sparkle.sh`, `scripts/check-localization.sh` |
| `patch` | `engine/**` but for `*.test.sh`, `resources/icon/**`, `ungoogled-chromium`, `build.sh`, `native/ClairHost.h` |
| `mac_scripts` | `scripts/**`, `.github/scripts/**`, `engine/steps/**`, `engine/overlay/**`, `resources/**`, `package.sh`, `.changie.yaml`, `native/ClairHost.h` |
| `linux_scripts` | `.github/scripts/**`, `scripts/**`, `engine/steps/**` |
| `runtime_build` | `tests/runtime/ClairRuntimeTests*` |
| `worker` | `infra/nightly-quality/**` |

A path in no area (`docs/`, `openspec/`, `.changes/`, `.sparkle/`, `tests/probe/`, `crowdin.yml`, `version.txt`, Markdown at the repository root) starts only the checks that always run. A new top-level file or folder has to be added to the map, or to the list of paths in no area in `changed-areas.test.sh`: that test fails until it is. A few script tests read `version.txt`, `.sparkle/` and `tests/runtime/update-key/`, which stay in no area on purpose: only a release changes the first two, past the gate, and the third never changes. `tests/runtime/run.sh`, `server.py` and `pages/` are in none either: `Lint` shellchecks `run.sh`, and the night is their test.

- **The verdict.** `Merge gate` runs `.github/scripts/merge-gate/merge-gate.sh`, which holds the same table. GitHub counts a skipped required check as passed, so the verdict fails a job that was skipped where it should have run, and one that ran where it shouldn't have.
- **Drafts.** A draft pull request runs the same jobs as any other, and marking one ready for review starts no run.
- **A push to `main` runs no gate,** so a commit pushed past `main`'s ruleset never passed it: the release commit, or an admin's merge that bypasses the queue.
- **A re-run repeats its run's commit and workflow file.** After a workflow change merges, an open pull request picks it up only through a new run, by updating its branch from `main` (with a merge on `engine-update`), never through a re-run.

### A pull request, from push to `main`

Each box is a job. A label on an arrow says when the job it points to runs; a job with no label always runs. The engine build sits beside the pull request because the engine check waits for it.

```mermaid
flowchart TD
  push(["Push"])
  queue(["Merge queue"])
  merged(["Merged to main"])
  removed(["Removed from the queue"])

  subgraph pr["Each push, on Linux"]
    changes["Changes"]
    lint["Lint"]
    key["Engine key"]
    linux["Script tests (Linux)"]
    worker["Worker build"]
    patch["Patch check"]
    echeck["Engine check"]
    gate["Merge gate"]
    changes -->|"only if linux_scripts changed"| linux
    changes -->|"only if worker changed"| worker
    changes --> patch
    key -->|"only if patch changed and the engine isn't published"| patch
    key --> echeck
    patch --> echeck
    lint --> gate
    linux --> gate
    worker --> gate
    echeck --> gate
  end

  subgraph engine["Engine build, started by hand"]
    build["Build the engine"]
    upload["Upload the packaged engine"]
    smoke["Smoke test"]
    publish["Publish the engine"]
    recheck["Re-run the engine check"]
    build -->|"skipped if already published"| upload
    upload --> smoke
    smoke --> publish
    publish --> recheck
  end

  subgraph group["Merge group, with no patch check"]
    mchanges["Changes"]
    mlint["Lint"]
    mkey["Engine key"]
    mlinux["Script tests (Linux)"]
    mworker["Worker build"]
    mecheck["Engine check"]
    clairui["ClairUI tests"]
    mac["Script tests (macOS)"]
    mgate["Merge gate"]
    mchanges -->|"only if linux_scripts changed"| mlinux
    mchanges -->|"only if worker changed"| mworker
    mchanges -->|"only if native changed"| clairui
    mchanges -->|"only if mac_scripts or runtime_build changed"| mac
    mkey --> mecheck
    mlint --> mgate
    mlinux --> mgate
    mworker --> mgate
    mecheck --> mgate
    clairui --> mgate
    mac --> mgate
  end

  push --> changes
  push --> lint
  push --> key
  echeck -.->|"waits for the engine"| build
  recheck -.-> echeck
  gate -->|"approved and queued"| queue
  queue --> mchanges
  queue --> mlint
  queue --> mkey
  mgate -->|"passed"| merged
  mgate -->|"failed"| removed
```

### The engine check and the patch check

A pull request that changes the engine key ([Building](building.md#building-in-github-actions-the-usual-way)) can't merge until its engine is published:

- **`Engine key`** compares the pull request's key with its base's. When they differ, its log lists the engine inputs the pull request changed.
- **`Patch check`** takes about 10 minutes. Its log names whatever no longer applies: each patch on a `clair-patch-failed: <path>` line ([Editing patches](building.md#editing-patches)), an overlay file that clashes with a Chromium file, or a logo path that no longer exists in Chromium (`resources/icon/README.md`). Once the engine is published the job is skipped, because `engine.yml` applied the same inputs to build it.
- **`Engine check`** passes at once when the key is unchanged. Otherwise it fails until `chromium-engine-<key>` is published, and its error gives the `gh workflow run engine.yml` command that builds it. Once `engine.yml` publishes an engine, it re-runs the engine check of every open pull request waiting for that key, so the pull request turns green by itself.

In the merge queue, the engine check uses the key of the merge group's own commit, which is what lands, and the patch check doesn't run. Two pull requests that each change the engine can therefore need an engine neither built: merge `main` into the second one's branch, build its engine and queue it again.

### What the patch check leaves out

`Patch check` runs `build.sh`'s patch-only mode on Linux. It stands in fairly for the Mac's `prepare`: ungoogled-chromium's patch to gclient skips every cipd and GCS dependency and runs no hooks, no git dependency in Chromium's `DEPS` has a condition on the host, and Clair's series touches no path under the toolchains and has no rename, mode change, binary hunk, or file added or deleted, the forms where patch tools differ most. Pull request 503 compared the two trees: of the Linux tree's 526,377 files all but six were the Mac's byte for byte, the six being the esbuild module that `configure` replaces with a link. A patch that adds, deletes or renames a file, or a host-conditional dependency in `DEPS`, would weaken that.

Don't make the toolchain step run on Linux, and don't add a download check in its place. `engine/retrieve_and_unpack_resource.py` is an input of the base key, so changing it makes the next engine build compile from fresh source; and downloading and hashing the toolchains is 1.3 GB a run, to find a typo in a file that changes once per Chromium major.

What only a Mac can show, the check can't. The engine build runs the whole `prepare` stage, and a pull request can't merge without its engine, so each of these is still found before `main`, but later:

| Not checked on Linux | Still checked by |
| --- | --- |
| The app icon compiles (`actool`, `iconutil`) | `Script tests (macOS)` in the merge group, which compiles the real icon set, and the engine build |
| The macOS toolchains download, match their hashes and unpack (`engine/downloads-arm64.ini`) | The engine build, about 10 minutes in |
| The Mac's own `patch` applies the series as GNU patch does | The engine build |
| No overlay file or patch clashes with a Chromium file by letter case alone: Linux's disk tells `Foo.h` from `foo.h`, the Mac's doesn't | The engine build |

## Quality checks

`.github/workflows/quality.yml` packages the app from the commit's engine and runs the runtime suite in `tests/runtime/` against it. The quality checks gate releases, not merges: a pull request merges on the merge gate alone, and a release ships only a commit they passed on ([Releasing](releasing.md)).

### When they run

- **Every night,** on `main`'s latest commit, whatever merged that day, started by the Worker with `report_issue` set.
- **By hand,** on any branch, when the author starts them: `gh workflow run quality.yml`, with `--ref <branch>` for a branch other than `main`. Add `-f report_issue=true` to have the run report to the `quality-failure` issue as the nightly run does. A newer run started by hand on a branch cancels the older one. An agent never starts them: a run holds three hosted Macs for half an hour.
- **In a release,** when no run has passed on exactly the commit being released (`.github/scripts/quality/find-quality-pass.sh`). A release of the commit the night tested runs none, and so needs no Mac by day.

Every run runs the whole suite. If there's no engine for the commit's key, the run fails with "no engine for <key>" and the command to build it.

### When a night fails

A failed nightly run covers every commit merged since the last run that passed, up to a day of them, and `main` stays red until a fix merges and a run passes. A release started meanwhile runs the suite on its own commit and stops when it fails.

- **One retry, then an issue.** When the first attempt of a run on `main` fails, `.github/workflows/retry-quality.yml` re-runs its failed jobs once. If the second attempt fails too, the run opens the `quality-failure` issue, or comments on the open one, with the failing tests and a link to the commits since the last run that passed. A later pass closes the issue. A run on another branch isn't retried.
- **Fixing it.** Read the failing tests in the issue and find the pull request among the linked commits. The author can check the fix on its branch before merging (`gh workflow run quality.yml --ref <branch>`) and, after it merges, close the issue without waiting for the night (`gh workflow run quality.yml -f report_issue=true`); otherwise the next night's pass closes it.
- **A test that passed on the retry** hid a bug all the same: fix it or delete it ([A retried pass is a failure](#a-retried-pass-is-a-failure)).

### The three jobs

The suite runs as three parallel jobs on hosted Macs, `Runtime Tests (1)`, `(2)` and `(3)`, split by test class so each runs about the same time. `.github/scripts/quality/runtime-test-group.sh` is the list: groups 1 and 2 name their classes, and group 3 runs every class they don't, so a new class always runs. When the suite doesn't run, GitHub shows the skipped job as `Runtime Tests`.

When a job grows, first shorten it ([Maintaining tests](#maintaining-tests) says when to tell the author). Only then move classes between groups, from a full run's job durations and per-class times (`Executed N tests … in S seconds` in each job's log). Besides its tests, group 1 packages the update and group 3 verifies the app.

### The suite

`tests/runtime/ClairRuntimeTests/` is an XCUITest bundle that drives the native UI through the accessibility APIs and reads page state over the Chrome DevTools Protocol. `tests/runtime/run.sh` packages the commit and runs the tests against it; its header says how.

- **Debugging a failure.** Read the failing test's message in the job log. A failed job's `runtime-results-<group>` artifact, such as `runtime-results-1`, has the result bundle, each launch's Clair log, the web server's log and Sparkle's log.
- **Running it on your Mac.** The tests delete Clair's data directory, preferences and keychain item for the current user, so `run.sh` refuses to run outside a hosted runner unless `CLAIR_RUNTIME_DELETE_MY_DATA=1` says you're ready to lose your own Clair data.
- **Keyboard navigation.** The hosted Macs have macOS's default, off (System Settings › Keyboard). With it on, more of Clair's controls take the keyboard, so a test that uses it can pass on your Mac and fail at night: run that test with it off. Only the Mac's own setting counts, not one written for Clair.
- **Running part of it.** Pass xcodebuild's options to both `run.sh prepare` and `run.sh test`, for example `-only-testing:ClairRuntimeTests/FullscreenTests`. Only a selection with an update test (`AppTests`, `UpdateMenuTests`, `IdleInstallTests`) packages a newer Clair to update to, as a DMG, which needs dmgbuild, and makes the test appcasts, signed with the test-only key ([Updates](updates.md#the-test-only-key)).

A few things in the suite look odd, for reasons that aren't obvious:

- **Launching:** XCUITest sees Clair only when it launches it with `XCUIApplication(url:)`. That handle doesn't follow a relaunch, so tests read the state after a relaunch over DevTools.
- **Developer mode:** the suite's pages come from `localhost`, where developer mode is on by default, so each launch turns it off there unless the test passes `developerMode: true`.
- **Failed steps:** tests never set `continueAfterFailure = false`. In an async test, that hangs until the test's time allowance runs out: 2 minutes, unless the test sets a longer one. Steps that later ones depend on call `require()`, which throws.
- **The test runner's sandbox:** Xcode sandboxes UI test runners by default, and `ClairRuntimeTests.entitlements` turns that off, so the tests can reset Clair's state.
- **Downloads:** ungoogled-chromium asks where to save every download, so the download test sets a folder over DevTools.
- **The reset:** `DataResetTests`' full reset uses the real keychain and launches one copy of the app throughout. Hosted builds are signed ad hoc, so macOS takes a differently built copy, such as the update tests', for another app, and asks before letting it read the item: a prompt nothing on a runner can answer.

## The kinds of test

A behavior is tested once, at the cheapest kind that can show it's broken.

| Kind | Where | Cost of one more | Checked by |
| --- | --- | --- | --- |
| Logic unit test | `native/ClairUITests`, a suite that opens no window | 0.1 s | `ClairUI tests` |
| Window unit test | `native/ClairUITests`, a suite that opens a window or runs the run loop | 2.5 s | The same |
| Script test | `*.test.sh` beside its script | seconds | `Script tests (macOS)`, `Script tests (Linux)` |
| Runtime test | `tests/runtime/ClairRuntimeTests`, XCUITest against the packaged app | 26 s on average, 6 s before its first step | `Runtime Tests`, at night; `Script tests (macOS)` only compiles them |
| Probe | `tests/probe/` | a manual run | Nobody: it is a tool |

Which kind a behavior belongs to:

| What decides the behavior | Kind |
| --- | --- |
| Swift in `ClairUI` that needs no view: a list's order, a filter, a menu's items, a schedule | Logic unit test, against `FakeHost` and `FakeBrowser` |
| A view of `ClairUI`: its layout, what it reads from the model, its keyboard and pointer handling | Window unit test: one layout test and one observation test for the view |
| How a view looks: a colour, a spacing, an animation, a place checked against Dia | The probe, when the change is made |
| A shell script, or C++ in `engine/overlay` that includes no Chromium header | Script test |
| The engine: Chromium's behavior, or overlay code that needs Chromium | Runtime test |
| What one launch writes and another reads: preferences, the session, a profile's folder | Runtime test |
| The data folder, the keychain item, the first run, a reset | Runtime test |
| The package: Sparkle, an update and its relaunch | Runtime test |
| Another process: an extension, a link from another app | Runtime test |
| The keyboard or pointer crossing between `ClairUI` and a page | Runtime test |

When a behavior crosses kinds, the runtime test walks one path through the seam and the unit tests walk the branches.

## Local checks

A pull request's own run builds nothing on a Mac, so a Swift error or a failing unit test first shows in the merge group, which removes the pull request from the queue. Run what the change touches first:

- **Swift:** `xcodebuild … test -only-testing:ClairUITests/<Suite>` for each suite whose code changed or that tests the views it touches.
- **A view:** `tests/probe/resize-walk.sh` and `tests/probe/compare.sh`, with the states and modes it touches.
- **A script:** its `*.test.sh`, and `shellcheck -S warning`.
- **A runtime test:** build the suite, and leave running it to the night: `xcodebuild -project tests/runtime/ClairRuntimeTests.xcodeproj -scheme ClairRuntimeTests -destination "platform=macOS,arch=arm64" build-for-testing`.
- **iCloud:** by hand, on a Mac signed in to iCloud and listed in Clair's development provisioning profile, with a Clair packaged with that profile ([Apple's developer account](setup.md#apples-developer-account)). An ad hoc build can't use iCloud. A virtual machine works if it was created on macOS 15 or later. An ad hoc build syncs through a folder instead, which two copies can share: launch each with `CLAIR_TEST_SYNC_FOLDER=<folder>`. What one Mac hears from another needs a second device, and push notifications need two physical Macs, since none arrives in a virtual machine.

## When to add a test

A new test has to earn its time: a unit test runs in every merge that touches the native layer, and a runtime test every night.

Add one for:

- a spec scenario about behavior that no test covers, at either layer;
- a regression, with the bug named in its comment;
- a real edge case: none, one or many, the 500 × 300 window, the 164 pt sidebar, Reduce Motion, incognito, a cancel that must change nothing, bad input;
- the one layout test and the one observation test each view needs;
- a stored format, a preferences key or an identifier, which stays pinned although it reads like a constant.

Don't add one for:

- how something looks (a colour, a spacing, an icon, copy): the probe compares it when it changes;
- a constant, a default, a plain pass-through, or what AppKit, SwiftUI or Foundation do by themselves;
- a variant that takes the same branch as an existing test, or the plain path an edge-case test already walks;
- through a window, a decision that a test of its logic pins;
- at runtime, what a unit test pins (a title, a menu's items, a list's order, a dialog's wording), or each branch of a decision;
- something that can't run on a hosted runner: a test that always skips is deleted;
- documentation, OpenSpec, Changie or Sparkle files.

A runtime test says in its comment which row of the table above makes it one; without one, it's a unit test. What the build-pipeline spec lists under "Runtime suite contents" and "Native window coverage" stays, whatever else is merged or removed.

## Keeping a test cheap

- **Extend a launch before adding a runtime test.** A test with the same arguments, preferences, profiles and pages takes the new steps. A relaunch costs about 3 s and its own waits: check everything it can show after one. Keep a scenario under about 60 s, with a message on each assertion that names its step.
- **Build state before the launch, not by clicking.** A Space or a profile added through the UI costs 6 to 20 s: where it's only the setting for the test, write it to the data folder first (`startWithPage(workProfile: true)`). One test of each still goes through the UI.
- **Wait on a condition, never for a time.** In a runtime test, wait for an element with `appears(within:)` and `disappears(within:)`: XCTest's `waitForExistence(timeout:)` takes a second even when the element is there. No sleep is needed before a quit: quitting saves the session and the preferences. To show that nothing happens, check once after a later step, or make the wait a closure the test replaces.
- **Test the decision, not the view.** Put it in a function that needs no view. The window suites are a seventh of the unit tests and three quarters of their time.
- **No real network.** Pages come from `tests/runtime/pages`. A request for another host is sent to the suite's server in that host's name, with `--host-resolver-rules` and `--ignore-certificate-errors-spki-list`, as `SearchTests` does.
- **Safe to run beside other tests.** No `UserDefaults.standard`, no fixed path under `/tmp`, and every popover and window closed: the unit tests are to be split across processes.
- **A unit test sets its own pointer and keyboard.** The Mac's are shared with whatever else runs on it, so `ClairUI` asks for both through `SystemInput`, and the test bundle puts `TestInput` in its place as it loads: the pointer is over no window and no window is key, until the test says so.
  - `view.takePointer()` and `view.losePointer()`, or `window.movePointer(to:)`, then `hover.update()`, which AppKit calls as a view moves.
  - `window.takeKeyboard()`, not `makeKey()`, which takes the keyboard from the app in front.
  - `window.showOffScreen()`, not `orderFront(nil)`, unless a display link drives what the test waits for.
  - `PressEvents` for what follows a press that a control tracks itself.
- **A test that looks while something moves controls the time.** Lengthen the duration it reads (`WindowMotion.deadline`, `SplitLogic.slideDuration`), or stop the clock with `view.holdAnimations()`: on a busy Mac a motion of 0.2 s is over before the test looks.

## Maintaining tests

Each time a change adds or changes a test:

1. **Read the suite or the class it lands in**, all of it, before writing the test.
2. **Merge or remove what the new test supersedes**, in the same pull request: a test whose path the new one walks, a variant that now takes the same branch, a runtime test whose decision moved into `ClairUI`. Delete a removed test with the helpers only it used; never disable it.
3. **Say what it cost** in the pull request. For a runtime class: its time in the latest nightly run, the launches and relaunches added and removed (6 s a launch, about 3 s a relaunch), and what was merged or removed to make room, or why nothing could go. For unit tests: how many were added and removed in suites that open a window. Never start a quality run to time a test. Read the class in the first nightly run after the merge, and follow up if it grew by more than predicted:

   ```sh
   gh run view --job <id> --log | grep -E "Test Case .* (passed|failed) \(|Executed [0-9]+ tests"
   ```

4. **Fix or delete a test that passed on its retry**, whoever's change it was.

Whenever you read a quality run's results, read the three jobs' durations, their slowest tests and any test that passed on its retry. If the longest job and the shortest differ by more than 5 minutes, tell the author which tests in the longest job's classes these rules say to merge, move to a unit test or remove. Moving classes between the three groups evens them out without shortening any, so suggest it only when there are none.

### A retried pass is a failure

`tests/runtime/run.sh` retries a failed test once, so a test that fails half the time passes most nights and fails one now and then. A test that failed and then passed has a bug, in the test or in Clair. Find them in a job's log:

```sh
gh run view --job <id> --log | grep -E "Test Case .* failed \("
```

Fix the wait or the race, or delete the test. Don't raise a timeout to get past it, and don't leave it for the retry.
