# Testing

How Clair's tests are arranged: what exists, where each runs, how long it may take, and why it is set up this way. It also says when a test is worth adding and how the suites are kept from growing; `CLAUDE.md` has those rules in short ("Testing policy", "Unit tests in ClairUI", "Runtime tests", "Maintaining tests"). [Building](building.md#quality-checks) has the detail of running and debugging the runtime suite, and [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) the options that were weighed.

## The shape

A change is checked in four places, each with one job:

| Stage | When | What it is for | Runs on |
| --- | --- | --- | --- |
| Local | Before queueing | The only build and test of Swift before the merge queue | The development Mac |
| Pull request | Each push | Fast feedback: lint, script tests, the engine check | Linux, about a minute |
| Merge group | When the pull request is queued | The last check before `main`, on the commit that will land | Linux, and a Mac for each area the change touches |
| Night | 07:00 UTC, on `main` | The runtime suite against the packaged app. It gates releases, not merges | Three GitHub-hosted Macs |

A release ships only a commit the night's run passed on, and runs the suite itself when that commit has no passed run.

## Why it is arranged this way

- **GitHub's hosted Macs are scarce.** The organization gets at most five at once, on a preview image (`xcode-27`). By day a job can wait a long time, and GitHub cancels one that no runner took after about half an hour ("The job was not acquired by Runner of type hosted"). So Mac work is kept small, and placed where a missing runner hurts least.
- **A pull request's pushes use no Mac.** A pull request is pushed to several times and merged once: in one week, pushes started 72 native builds and merges 35. Mac time should follow merges. The one exception is the patch check, which is due to move to Linux.
- **The merge gate's Mac jobs run in the merge queue.** That is the commit that lands, tested once. Each job owns an area of the repository and runs only when the change touches it, so a documentation or release-notes change holds no Mac. The queue builds one merge group at a time, and only someone with write access can queue, so a fork's code reaches these runners only after that.
- **The gate's Mac jobs are meant to move to a second provider's runners,** with a monthly budget of minutes and two machines at once. Until then they stay on `xcode-27`, and the night keeps GitHub's Macs to itself either way.
- **The runtime suite runs at night, not in the queue.** It is over an hour of work across three Macs. In the queue it made every merge take 45 to 50 minutes, and 12 of the queue's last 18 failures were runtime tests. At night the hosted Macs are free, so the run is likely to start and finish. The cost: `main` can fail the suite for a day, and a failure names a day's merges, not one pull request.
- **One retry, then an issue.** A failed night re-runs its failed jobs once, then opens the `quality-failure` issue with the failing tests and the commits since the last pass.
- **A release counts only a run on exactly its commit.** Releasing the commit the night tested needs no Mac by day. Matching by file tree, or across documentation-only commits, was dropped with the other skips below.
- **One condition a job.** Skips had been added one at a time to save minutes, until nobody could tell from a pull request what would run. Each job now has one condition, from its event and its area, and the table below is the whole of it. Don't add a skip on top of another.
- **Agents never start the runtime suite.** In one week, runs started by hand on branches used 1,760 Mac minutes, second only to the merge queue. `quality.yml` starts on its schedule, in a release, or when the author starts it.
- **No test compiles Chromium, and none runs on the self-hosted Mac.** That Mac builds engines and signs releases, has no login session, and never runs a pull request's code ([ADR 001](adrs/001-where-to-build-the-chromium-engine.md)). A change to the engine merges only once its engine is published.

## What runs

Every check, with its time on 21 December 2026 and the time it should stay under. The goal for the whole merge gate is 5 minutes; the native job is what keeps it from that today.

| Check | What it does | Runs for | Runner | Now | Goal |
| --- | --- | --- | --- | --- | --- |
| `Lint` | shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, the ClairUI project's format | Every pull request push and merge group | Linux | 30 s | 1 min |
| `Linux script tests` | The tests of the scripts that run on Linux: the engine update, the translation sync, the gate's own | The same, when `linux_scripts` changed | Linux | 20 s | 1 min |
| `Engine key`, `Engine check` | Works out the engine key; passes when it is unchanged or its engine is published | Every pull request push and merge group | Linux | 20 s | 1 min |
| `Patch check` | Fetches Chromium's source and applies every patch, the overlay and the logos. Compiles nothing | A pull request push, when `patch` changed and the engine isn't published | Mac | 20 min | Move to Linux |
| `Native layer build and tests` | Builds `ClairUI`, runs its unit tests, checks its text is translatable | A merge group, when `native` changed | Mac | 15 min | 5 min |
| `Script tests` | Every other `*.test.sh`, three at a time | A merge group, when `mac_scripts` changed | Mac | 3 min | 3 min |
| `Runtime compile` | Builds the runtime suite, and checks its groups name real classes | A merge group, when `runtime_build` changed | Mac | 1 min | 2 min |
| `Probe compile` | Builds the probe and its tools | A merge group, when `probe_build` changed | Mac | 2 min | 2 min |
| `Merge gate` | The verdict: every job above did what this table says. The one required check | Every pull request push and merge group | Linux | 5 s | |
| `Runtime Tests` (1), (2), (3) | Packages the app from the published engine, verifies it, and runs the runtime suite | The night, a release whose commit has no passed run, the author by hand | 3 Macs | 26 to 32 min each | 25 min each, within 5 min of each other |
| `Smoke test` | Launches a newly built engine and loads a page | Each engine build, before it is published | Mac | under 1 min | 1 min |
| The probe (`tests/probe/`) | Compares windows with Arc, Dia or another build, and walks the window through its sizes | By hand, when a view changes | The development Mac | | |

The areas are in one path map, `.github/scripts/merge-gate/changed-areas.sh`. A change under `.github/workflows/` counts as every area.

| Area | Paths |
| --- | --- |
| `native` | `native/**`, `resources/icon/logo-mono-large.svg`, `resources/icon/logo-mono-tile.svg`, `scripts/package/fetch-sparkle.sh`, `scripts/check-localization.sh` |
| `patch` | `engine/**` but for `*.test.sh`, `resources/icon/**`, `ungoogled-chromium`, `build.sh`, `native/ClairHost.h` |
| `mac_scripts` | `scripts/**`, `.github/scripts/**`, `engine/steps/**`, `engine/overlay/**`, `resources/**`, `package.sh`, `.changie.yaml`, `native/ClairHost.h`, `tests/probe/**` |
| `linux_scripts` | `.github/scripts/**`, `scripts/**`, `engine/steps/**`, `tests/probe/**` |
| `runtime_build` | `tests/runtime/ClairRuntimeTests*` |
| `probe_build` | `tests/probe/ClairProbe*`, `tests/probe/lib.sh`, `tests/probe/tools/**` |

A path in no area (`docs/`, `openspec/`, `.changes/`, `.sparkle/`, `crowdin.yml`, `version.txt`, Markdown at the repository root) starts only the checks that always run. A new top-level file or folder has to be added to the map, or to the list of paths in no area in `changed-areas.test.sh`: that test fails until it is.

`Merge gate` runs `.github/scripts/merge-gate/merge-gate.sh`, which holds the same table. GitHub counts a skipped required check as passed, so the verdict fails a job that was skipped where it should have run, and one that ran where it shouldn't have.

## The kinds of test

A behavior is tested once, at the cheapest kind that can show it's broken.

| Kind | Where | How many | Cost of one more | Checked by |
| --- | --- | --- | --- | --- |
| Logic unit test | `native/ClairUITests`, a suite that opens no window | about 1,270 | 0.1 s | `Native layer build and tests` |
| Window unit test | `native/ClairUITests`, a suite that opens a window or runs the run loop | about 200, and three quarters of the unit tests' time | 2.5 s | The same |
| Script test | `*.test.sh` beside its script | 45 files | seconds | `Script tests`, `Linux script tests` |
| Runtime test | `tests/runtime/ClairRuntimeTests`, XCUITest against the packaged app | 148, in 27 classes | 26 s on average, 6 s before its first step | `Runtime Tests` |
| Probe | `tests/probe/` | no permanent tests | a manual run | Nobody: it is a tool |

Which kind a behavior belongs to:

| What decides the behavior | Kind |
| --- | --- |
| Swift in `ClairUI` that needs no view: a list's order, a filter, a menu's items, a schedule | Logic unit test, against `FakeHost` and `FakeBrowser` |
| A view of `ClairUI`: its layout, what it reads from the model, its keyboard and pointer handling | Window unit test: one layout test and one observation test for the view |
| How a view looks: a colour, a spacing, an animation, a place checked against Arc | The probe, when the change is made |
| A shell script, or C++ in `engine/overlay` that includes no Chromium header | Script test |
| The engine: Chromium's behavior, or overlay code that needs Chromium | Runtime test |
| What one launch writes and another reads: preferences, the session, a profile's folder | Runtime test |
| The data folder, the keychain item, the first run, a reset | Runtime test |
| The package: Sparkle, an update and its relaunch | Runtime test |
| Another process: an extension, a link from another app | Runtime test |
| The keyboard or pointer crossing between `ClairUI` and a page | Runtime test |

When a behavior crosses kinds, the runtime test walks one path through the seam and the unit tests walk the branches.

## Before queueing a pull request

A pull request's own run builds nothing on a Mac, so a Swift error or a failing unit test first shows in the merge group, which removes the pull request from the queue. Run what the change touches first:

- **Swift:** `xcodebuild … test -only-testing:ClairUITests/<Suite>` for each suite whose code changed or that tests the views it touches.
- **A view:** `tests/probe/resize-walk.sh` and `tests/probe/compare.sh`, with the states and modes it touches.
- **A script:** its `*.test.sh`, and `shellcheck -S warning`.
- **A runtime test:** build the suite, and leave running it to the night: `xcodebuild -project tests/runtime/ClairRuntimeTests.xcodeproj -scheme ClairRuntimeTests -destination "platform=macOS,arch=arm64" build-for-testing`.

## When to add a test

The suites grew from 444 unit tests to about 1,480, and from 103 runtime tests to 168, in five weeks, mostly from tests that repeated each other. A new test has to earn its time.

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

- **Extend a launch before adding a runtime test.** A test with the same arguments, preferences, profiles and pages takes the new steps. A relaunch costs 8 to 12 s: check everything it can show after one. Keep a scenario under about 60 s, with a message on each assertion that names its step.
- **Wait on a condition, never for a time.** No sleep is needed before a quit: quitting saves the session and the preferences. To show that nothing happens, check once after a later step, or make the wait a closure the test replaces.
- **Test the decision, not the view.** Put it in a function that needs no view. The window suites are a seventh of the unit tests and three quarters of their time.
- **No real network.** Pages come from `tests/runtime/pages`. A request for another host is sent to the suite's server in that host's name, with `--host-resolver-rules` and `--ignore-certificate-errors-spki-list`, as `SearchTests` does.
- **Safe to run beside other tests.** No `UserDefaults.standard`, no fixed path under `/tmp`, and every popover and window closed: the unit tests are to be split across processes.

## Maintaining tests

Each time a change adds or changes a test:

1. **Read the suite or the class it lands in**, all of it, before writing the test.
2. **Merge or remove what the new test supersedes**, in the same pull request: a test whose path the new one walks, a variant that now takes the same branch, a runtime test whose decision moved into `ClairUI`. Delete a removed test with the helpers only it used; never disable it.
3. **Say what it cost** in the pull request. For a runtime class: its time in the latest nightly run, the launches and relaunches added and removed (6 s a launch, 8 to 12 s a relaunch), and what was merged or removed to make room, or why nothing could go. For unit tests: how many were added and removed in suites that open a window. Never start a quality run to time a test. Read the class in the first nightly run after the merge, and follow up if it grew by more than predicted:

   ```sh
   gh run view --job <id> --log | grep -E "Test Case .* (passed|failed) \(|Executed [0-9]+ tests"
   ```

4. **Fix or delete a test that passed on its retry**, whoever's change it was.

When a runtime job grows, shorten it by these rules first. Moving classes between the three groups (`.github/scripts/quality/runtime-test-group.sh`) evens them out without shortening any, so do it last.

### A retried pass is a failure

`tests/runtime/run.sh` retries a failed test once, so a test that fails half the time passes most nights and fails one now and then. A test that failed and then passed has a bug, in the test or in Clair. Find them in a job's log:

```sh
gh run view --job <id> --log | grep -E "Test Case .* failed \("
```

Fix the wait or the race, or delete the test. Don't raise a timeout to get past it, and don't leave it for the retry.
