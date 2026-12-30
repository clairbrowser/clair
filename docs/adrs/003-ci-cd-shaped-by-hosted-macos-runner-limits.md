---
status: accepted
date: 2026-12-21
decision-makers: itsjoshpark
---

# CI/CD shaped by hosted macOS runner limits

## Context and Problem Statement

Every change to Clair needs a Mac to check it: the native layer has to build and pass its tests, and the runtime suite has to drive the packaged app. [ADR 001](001-where-to-build-the-chromium-engine.md) keeps the Chromium build off those Macs, but everything else runs on GitHub's hosted macOS runners, which are slow and scarce:

* We can run at most 5 macOS jobs at once, sometimes fewer.
* The image we need is a preview. About a quarter of our macOS jobs waited more than 2 minutes for a runner, and a few never got one.
* The runtime suite is 168 tests and 71 minutes of work. Split over three runners, it takes about half an hour, and it grows with every feature.
* The suite drives a real app on a shared machine, so it fails now and then for reasons no change caused. When it ran in the merge queue, 12 of the queue's last 18 failures were runtime tests, each costing about 50 minutes.

How do we arrange checks, merges and releases so that a pull request gets its answer in minutes, a merge takes minutes too, nothing that fails the suite reaches users, and we ask as little as possible of hosted macOS runners?

## Decision Drivers

* A pull request's checks finish in minutes.
* A merge takes minutes, so many changes can land in a day.
* No release ships a commit the suite hasn't passed on.
* Nobody starts a run by hand and waits for it, except to release sooner.
* One run never takes all five macOS runners, and the merge gate never more than two.
* What runs can be read at a glance: one condition a job, not skips added one on another to save time.
* Anything that can run on Linux does.
* No pull request can start a job on the self-hosted Mac.
* No fork pull request can start a job on a third-party runner.
* We stay on free runners.

## Considered Options

* Quality checks nightly, gating releases, behind a fast merge gate
* Quality checks in a merge queue, behind a fast merge gate
* Quality checks after each merge
* Quality checks on every push
* More parallel test groups
* Checks on the self-hosted Mac

## Decision Outcome

Chosen option: "Quality checks nightly, gating releases, behind a fast merge gate", because the suite then costs three runners for half an hour once a day, whatever the number of merges, a merge waits for nothing slower than the gate, and what users get is still only what the suite passed.

Each stage has one job:

* **A pull request** gets fast feedback from Linux: lint, the engine check, and the tests of the scripts that run on Linux. It starts no macOS job. Its patch check, when it changes what that check applies and its engine isn't published yet, runs on Linux too: it applies every patch, the overlay and the logos, and leaves the two steps that need a Mac, compiling the icon and unpacking the macOS toolchains, to the engine build.
* **Its merge group** is the last check before `main`. It runs the Linux jobs again on the commit that will land, and each of its two macOS jobs whose area of the repository changed: `ClairUI tests` (the native build and unit tests) and `Script tests (macOS)` (the script tests, and the compiling of the runtime tests). It runs no patch check, because it can't land without a published engine, which the same patches built.
* **The night** runs the runtime suite on `main`'s latest commit, whatever merged that day. A failed night re-runs its failed jobs once, and then opens the `quality-failure` issue with the commits merged since the last pass.
* **A release** ships only a commit the suite passed on. It counts a quality run that passed on exactly that commit, normally the night's, and runs the suite itself when there is none. Releases are packaged and signed on the self-hosted Mac, the only place the signing secrets go.

One path map says which paths each job owns (`.github/scripts/merge-gate/changed-areas.sh`). Documentation, OpenSpec files, Changie fragments, the appcast, `crowdin.yml` and `version.txt` are in no area, so such a change uses no Mac at any stage before the night. An earlier design also skipped a merge group's macOS jobs, and the night's suite, when a run had already passed on the same file tree or a documentation-only step from it. Those skips had been added one at a time, for speed, until nobody could tell from a pull request what would run, and they were dropped. The one result still reused is the plain one: a release counts a quality run on its own commit.

The merge group's two macOS jobs and the engine's smoke test run on GetMac's runners, a third-party provider's, which give two Macs at once outside GitHub's limit of five. The one other hosted macOS job, the night's suite, runs on GitHub's `xcode-27` runner, three jobs at once. GetMac's Macs start each job with the display asleep and the screen locked, so the native build and tests, and the smoke test, run `caffeinate` to wake the display: on a Mac whose display is asleep, AppKit finishes no animation. [Third-party hosted runners](../runner.md#third-party-hosted-runners) says how GetMac's runners are locked down.

| Work | Runs on | Started by |
|---|---|---|
| Engine build | Self-hosted Mac | The author, by hand or through a release |
| Merge gate: lint, engine check | Linux | Every pull request and merge group |
| Merge gate: Linux script tests | Linux | The same, when a script changed |
| Merge gate: build of the nightly run's Worker | Linux | The same, when `infra/nightly-quality` changed |
| Patch check | Linux | A pull request that changes what the check applies, until its engine is published |
| Merge gate: native build and tests | GetMac-hosted Mac | A merge group that changes the native layer |
| Merge gate: script tests, and compiling the runtime tests | GetMac-hosted Mac | A merge group that changes a script or a file its tests read, or a runtime test |
| Engine smoke test | GetMac-hosted Mac | Each engine build, before the engine is published. It needs a login session, which the self-hosted Mac's runner doesn't have |
| Quality checks: the runtime suite | GitHub-hosted Mac, 3 jobs | Each night, started by a Cloudflare Worker (`infra/nightly-quality`); a release whose commit no run passed on; the author, by hand |
| Retry of a failed night | Linux | The end of a run on `main` whose first attempt failed |
| Release: package, sign, notarize, publish | Self-hosted Mac | The author, by hand from `main` |

### Consequences

* Good, because a pull request's push holds no Mac, so daytime pushes don't wait for one, and a merge waits only for the macOS jobs its change calls for.
* Good, because the suite's runner time no longer grows with the number of merges, and a slow or flaky runtime test delays no merge.
* Good, because a change to documentation, specs or release notes needs no macOS runner and merges in about a minute.
* Good, because what runs can be read from the workflow's table: an event and the changed paths.
* Good, because a release is as safe as before: it ships only a commit the suite passed on.
* Bad, because the patch check, on Linux, can't show what only a Mac can: that the icon compiles, that the macOS toolchains download and unpack, and that the Mac's own `patch` and case-insensitive disk agree with Linux's. The engine build shows all three, and nothing merges without its engine, but a pull request learns of such a failure only when its engine is built.
* Bad, because a pull request learns that its Swift doesn't build, or that a unit test fails, only in the merge queue, where the failure removes it from the queue. The local checks before queueing are what catch it earlier.
* Bad, because `main` can hold a commit that fails the suite, from its merge until a fix lands. The release gate is what keeps this honest: nothing ships from a red `main`.
* Bad, because a failure points at up to a day of merges, not at one pull request. The issue links the range, and whoever fixes it has to find the change in it.
* Bad, because a change that breaks the suite also blocks the release of every change merged with it.
* Bad, because an interface regression shows up the next morning, not while the pull request is being written. A change that is likely to break the suite can run it on its branch first, by hand.
* Bad, because a release started after a day's merges, before the night, waits half an hour for the suite, and fails if no hosted Mac is free by day.
* Bad, because a night with no merges runs the suite all the same.
* Bad, because we still depend on GitHub Actions and on hosted macOS runners being available. When they aren't, nothing merges, and GitHub may start a scheduled run late or drop it.

### Confirmation

* `main`'s ruleset requires the `Merge gate` check and the merge queue, and `ci.yml` calls no runtime test.
* `release.yml` looks for a `quality.yml` run that passed on exactly its commit, and runs the suite when there is none; no other workflow's run counts.
* The path map and the gate's verdict have tests, and the gate runs them.
* The `quality-failure` issue is open exactly while the last nightly run failed.

## Pros and Cons of the Options

### Quality checks nightly, gating releases, behind a fast merge gate

* Good, because the suite runs once a day, however many changes merge.
* Good, because merges take minutes and aren't stopped by a runtime test that fails by chance.
* Good, because a failed night retries by itself before anyone is told.
* Bad, because `main` can be red for a day, and the failure names a range of commits.
* Bad, because a release may have to wait for a run.

### Quality checks in a merge queue, behind a fast merge gate

* Good, because `main` only takes a commit whose files have passed the suite.
* Good, because a failure names the one pull request that caused it.
* Bad, because a merge takes 30 to 50 minutes and merges go one at a time, about two an hour.
* Bad, because the suite's chance failures stop merges: 12 of the queue's last 18 failures, each costing about 50 minutes.
* Bad, because every merge holds three macOS runners for half an hour.

### Quality checks after each merge

* Good, because merges never wait for the suite, and a failure names one merge.
* Bad, because a day of merges runs the suite many times, three runners each, against a limit of five.
* Bad, because the runs of merges that follow each other queue behind one another, so the answer for the last can be hours late.

### Quality checks on every push

* Good, because every push gets the full answer.
* Bad, because every push would hold three more macOS runners for about half an hour, against a limit of five.
* Bad, because a pull request's checks would take about half an hour instead of minutes.

### More parallel test groups

* Good, because each group would be shorter.
* Bad, because one run would then hold four or five of our five macOS runners.

### Checks on the self-hosted Mac

* Good, because it is faster than a hosted runner and outside the limit of five.
* Bad, because pull requests could then start jobs on the machine that signs releases.
* Bad, because the suite needs a login session, which the runner doesn't have, and deletes the current user's Clair data.
* Bad, because a 4-hour engine build would block every check.
