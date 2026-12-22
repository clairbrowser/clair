# Testing

How Clair's tests are arranged: what exists, where each runs, how long it may take, and why it is set up this way. It also says when a test is worth adding and how the suites are kept from growing; `CLAUDE.md` has those rules in short ("Testing policy", "Unit tests in ClairUI", "Runtime tests", "Maintaining tests"). [Building](building.md#quality-checks) has the detail of running and debugging the runtime suite, and [ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md) the options that were weighed.

## The shape

A change is checked in four places, each with one job:

| Stage | When | What it is for | Runs on |
| --- | --- | --- | --- |
| Local | Before queueing | The only build and test of Swift before the merge queue | The development Mac |
| Pull request | Each push | Fast feedback: lint, script tests, the engine check | Linux, about a minute |
| Merge group | When the pull request is queued | The last check before `main`, on the commit that will land | Linux, and a Mac for each area the change touches |
| Night | Once a night, on `main` | The runtime suite against the packaged app. It gates releases, not merges | Three GitHub-hosted Macs |

A release ships only a commit the night's run passed on, and runs the suite itself when that commit has no passed run. The author can start a release with the checks skipped (`skip-quality`).

## Why it is arranged this way

- **Development speed comes first.** A pull request hears back in about a minute and merges in about five, so many changes can land in a day. Every choice below is made to keep that true without letting a broken build reach users.
- **GitHub's hosted Macs are scarce.** The organization gets at most five at once, on a preview image (`xcode-27`). By day a job can wait a long time, and GitHub cancels one that no runner took after about half an hour ("The job was not acquired by Runner of type hosted"). So Mac work is kept small, and placed where a missing runner hurts least.
- **A pull request's pushes use no Mac.** A pull request is pushed to many times and merged once, so Mac time follows merges, not pushes. Its patch check runs on Linux too, and leaves the two steps that need a Mac to the engine build ([What the patch check leaves out](#what-the-patch-check-leaves-out)).
- **The merge gate's Mac jobs run in the merge queue.** That is the commit that lands, tested once. Each job owns an area of the repository and runs only when the change touches it, so a documentation or release-notes change holds no Mac. The queue builds one merge group at a time, and only someone with write access can queue, so a fork's code reaches these runners only after that.
- **The gate's Mac jobs run on a second provider's runners,** so a merge doesn't wait on GitHub's scarce pool. The provider gives two machines at once and a budget of minutes, which is why the gate has two Mac jobs and no more, and why they run for merges, not pushes. Every other Mac job keeps GitHub's runner ([ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md)).
- **The runtime suite runs at night, not in the queue.** It is over an hour of work across three Macs, and it drives a real app, so it sometimes fails for reasons no change caused: too slow and too unsteady to stand before every merge. At night the hosted Macs are most likely to be free, so the run is likely to start and finish. The cost: `main` can fail the suite for a day, and a failure names a day's merges, not one pull request.
- **A Cloudflare Worker starts the night's run at 07:00 UTC,** 2am in New York in winter and 3am in summer ([`infra/nightly-quality`](../infra/nightly-quality/README.md)). GitHub's own schedule started this repository's runs 5.5 to 11 hours late, in the working day, when a hosted Mac is hardest to get. This is the only place the time is written; the Worker's `cloudflare.config.ts` sets it.
- **One retry, then an issue.** A failed night re-runs its failed jobs once, then opens the `quality-failure` issue with the failing tests and the commits since the last pass.
- **A release counts only a run on exactly its commit.** Releasing the commit the night tested needs no Mac by day. Any other commit runs the suite in the release.
- **One condition a job.** Each job runs by its event and its area, and the table below is the whole of it. Don't add a skip on top of another to save minutes: what runs must be readable from a pull request.
- **Agents never start the runtime suite.** A run holds three hosted Macs for half an hour. `quality.yml` starts each night, in a release, or when the author starts it.
- **No test compiles Chromium, and none runs on the self-hosted Mac.** That Mac builds engines and signs releases, has no login session, and never runs a pull request's code ([ADR 001](adrs/001-where-to-build-the-chromium-engine.md)). A change to the engine merges only once its engine is published.

## What runs

Every check, and the time it should stay under. The whole merge gate should take 5 minutes or less, and it holds two Macs at most: `ClairUI tests` and `Script tests (macOS)`.

| Check | What it does | Runs for | Runner | Goal |
| --- | --- | --- | --- | --- |
| `Lint` | shellcheck, actionlint, strict OpenSpec validation, the Changie fragments, the appcast's XML, the ClairUI project's format | Every pull request push and merge group | Linux | 1 min |
| `Script tests (Linux)` | The tests of the scripts that run on Linux: the engine update, the translation sync, the gate's own, the steps the patch check runs | The same, when `linux_scripts` changed | Linux | 1 min |
| `Engine key`, `Engine check` | Works out the engine key; passes when it is unchanged or its engine is published | Every pull request push and merge group | Linux | 1 min |
| `Patch check` | Fetches Chromium's source and applies every patch, the overlay and the logos (`./build.sh -c fetch prepare`). Compiles nothing | A pull request push, when `patch` changed and the engine isn't published | Linux | 20 min |
| `ClairUI tests` | Builds `ClairUI`, runs its unit tests, checks its text is translatable | A merge group, when `native` changed | Mac | 5 min |
| `Script tests (macOS)` | Two parts. The script tests: every other `*.test.sh`, three at a time, when `mac_scripts` changed. Then "Compile the runtime tests": builds the runtime tests without running them and checks their groups name real classes, when `runtime_build` changed | A merge group, when either area changed | Mac | 4 min |
| `Merge gate` | The verdict: every job above did what this table says. The one required check | Every pull request push and merge group | Linux | seconds |
| `Runtime Tests` (1), (2), (3) | Packages the app from the published engine, verifies it, and runs the runtime suite | The night, a release whose commit has no passed run, the author by hand | 3 Macs | 25 min each, within 5 min of each other |
| `Smoke test` | Launches a newly built engine and loads a page | Each engine build, before it is published | Mac | 1 min |
| The probe (`tests/probe/`) | Compares a window with Dia's or another build's, and walks the window through its sizes. A development tool: `Lint` shellchecks its scripts, and no check builds, tests or runs it | By hand, when a view changes | The development Mac | |

The areas are in one path map, `.github/scripts/merge-gate/changed-areas.sh`. A change under `.github/workflows/` counts as every area.

| Area | Paths |
| --- | --- |
| `native` | `native/**`, `resources/icon/logo-mono-large.svg`, `resources/icon/logo-mono-tile.svg`, `scripts/package/fetch-sparkle.sh`, `scripts/check-localization.sh` |
| `patch` | `engine/**` but for `*.test.sh`, `resources/icon/**`, `ungoogled-chromium`, `build.sh`, `native/ClairHost.h` |
| `mac_scripts` | `scripts/**`, `.github/scripts/**`, `engine/steps/**`, `engine/overlay/**`, `resources/**`, `package.sh`, `.changie.yaml`, `native/ClairHost.h` |
| `linux_scripts` | `.github/scripts/**`, `scripts/**`, `engine/steps/**` |
| `runtime_build` | `tests/runtime/ClairRuntimeTests*` |

A path in no area (`docs/`, `openspec/`, `.changes/`, `.sparkle/`, `infra/`, `tests/probe/`, `crowdin.yml`, `version.txt`, Markdown at the repository root) starts only the checks that always run. A new top-level file or folder has to be added to the map, or to the list of paths in no area in `changed-areas.test.sh`: that test fails until it is.

`Merge gate` runs `.github/scripts/merge-gate/merge-gate.sh`, which holds the same table. GitHub counts a skipped required check as passed, so the verdict fails a job that was skipped where it should have run, and one that ran where it shouldn't have.

### A pull request, from push to `main`

Each box is a job. The label on an arrow into a job says when the job is skipped; an arrow with no label is always followed. The engine build is drawn beside the pull request because the engine check waits for it.

```mermaid
flowchart TD
  push(["Push to a pull request"])
  merged(["Merged to main"])
  removed(["Removed from the queue"])
  queue(["Merge queue"])

  subgraph pr["Each push: ci.yml, on Linux only"]
    changes["Changes<br/>maps the changed paths to areas"]
    lint["Lint"]
    key["Engine key<br/>is the key new, and is its engine published?"]
    linux["Script tests (Linux)"]
    patch["Patch check"]
    echeck["Engine check<br/>passes when the key is unchanged or its engine is published"]
    gate["Merge gate<br/>the one required check"]
    changes -->|"skipped unless linux_scripts changed"| linux
    changes --> patch
    key -->|"skipped unless patch changed, the key is new and its engine isn't published"| patch
    key --> echeck
    patch --> echeck
    lint --> gate
    linux --> gate
    echeck --> gate
  end

  subgraph engine["Engine build: engine.yml, started by hand for the branch"]
    build["Build the engine<br/>self-hosted Mac"]
    upload["Upload the packaged engine<br/>self-hosted Mac"]
    smoke["Smoke test<br/>hosted Mac"]
    publish["Publish the engine"]
    recheck["Re-run the engine check on open pull requests"]
    build -->|"skipped when the engine is already published"| upload
    upload --> smoke
    smoke --> publish
    publish --> recheck
  end

  subgraph group["Merge group: ci.yml again, on the commit that will land, with no patch check"]
    mchanges["Changes"]
    mlint["Lint"]
    mkey["Engine key"]
    mlinux["Script tests (Linux)"]
    mecheck["Engine check<br/>needs the engine of the merge group's own key"]
    clairui["ClairUI tests<br/>Mac"]
    mac["Script tests (macOS)<br/>Mac: the script tests for mac_scripts,<br/>then the compiling of the runtime tests for runtime_build"]
    mgate["Merge gate"]
    mchanges -->|"skipped unless linux_scripts changed"| mlinux
    mchanges -->|"skipped unless native changed"| clairui
    mchanges -->|"skipped unless mac_scripts or runtime_build changed"| mac
    mkey --> mecheck
    mlint --> mgate
    mlinux --> mgate
    mecheck --> mgate
    clairui --> mgate
    mac --> mgate
  end

  push --> changes
  push --> lint
  push --> key
  echeck -.->|"fails until the engine is published"| build
  recheck -.-> echeck
  gate -->|"passed, approved and queued"| queue
  queue --> mchanges
  queue --> mlint
  queue --> mkey
  mgate -->|"passed"| merged
  mgate -->|"failed"| removed
```

### What the patch check leaves out

`Patch check` runs `build.sh`'s patch-only mode on Linux, and the engine build runs the whole `prepare` stage on the self-hosted Mac. The check can't show what only a Mac can. A pull request that changes the engine can't merge until its engine is published, so each of these is still found before `main`, but later:

| Not checked on Linux | Still checked by |
| --- | --- |
| The app icon compiles (`actool`, `iconutil`) | `Script tests (macOS)` in the merge group, which compiles the real icon set, and the engine build |
| The macOS toolchains download, match their hashes and unpack (`engine/downloads-arm64.ini`) | The engine build, about 10 minutes in |
| The Mac's own `patch` applies the series as GNU patch does | The engine build |
| No overlay file or patch clashes with a Chromium file by letter case alone: Linux's disk tells `Foo.h` from `foo.h`, the Mac's doesn't | The engine build |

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

## Before queueing a pull request

A pull request's own run builds nothing on a Mac, so a Swift error or a failing unit test first shows in the merge group, which removes the pull request from the queue. Run what the change touches first:

- **Swift:** `xcodebuild … test -only-testing:ClairUITests/<Suite>` for each suite whose code changed or that tests the views it touches.
- **A view:** `tests/probe/resize-walk.sh` and `tests/probe/compare.sh`, with the states and modes it touches.
- **A script:** its `*.test.sh`, and `shellcheck -S warning`.
- **A runtime test:** build the suite, and leave running it to the night: `xcodebuild -project tests/runtime/ClairRuntimeTests.xcodeproj -scheme ClairRuntimeTests -destination "platform=macOS,arch=arm64" build-for-testing`.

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
