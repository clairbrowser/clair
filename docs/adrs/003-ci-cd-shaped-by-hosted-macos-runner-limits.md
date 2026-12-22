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
* One run never takes all five macOS runners.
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

A pull request runs the merge gate. When it is queued, its merge group runs the gate again on the commit that will land, and merges if it passes. The gate's two macOS jobs are skipped there when they already passed on the same files, normally in the pull request's own run minutes earlier, so the merge group usually runs only the Linux jobs. Documentation-only changes skip the gate's macOS jobs everywhere.

The runtime suite runs every night on `main`'s latest commit. It is skipped when it has already passed on the same files, or when only documentation was added to a commit that passed, so a night with no merges uses no Mac. A failed night re-runs its failed jobs once, and then opens the `quality-failure` issue with the commits merged since the last pass. A release ships only a commit that a passed run covers, and runs the suite itself when none does. Releases are packaged and signed on the self-hosted Mac, the only place the signing secrets go.

Every hosted macOS job runs on GitHub's `xcode-27` runner. The native build and tests still run `caffeinate` to keep the display awake: on a Mac whose display is asleep, AppKit finishes no animation. The macOS jobs once ran partly on a third-party provider's Macs, which start each job with the display asleep and the screen locked; [Third-party hosted runners](../runner.md#third-party-hosted-runners) says how to lock such runners down if a job moves there again.

| Work | Runs on | Started by |
|---|---|---|
| Engine build | Self-hosted Mac | The author, by hand or through a release |
| Merge gate: lint, engine check | Linux | Every pull request and merge group |
| Merge gate: script tests | GitHub-hosted Mac | The same, unless documentation-only, or a merge group whose files already passed them |
| Merge gate: native build and tests | GitHub-hosted Mac | The same, with the same exceptions |
| Engine smoke test | GitHub-hosted Mac | Each engine build, before the engine is published |
| Patch check | GitHub-hosted Mac | A pull request that changes the engine, until its engine is published |
| Quality checks: the runtime suite | GitHub-hosted Mac, 3 jobs | The nightly schedule, unless a passed run covers `main`; the author, by hand; a release that no passed run covers |
| Retry of a failed night | Linux | The end of a nightly run whose first attempt failed |
| Release: package, sign, notarize, publish | Self-hosted Mac | The author, by hand from `main` |

### Consequences

* Good, because a merge waits only for the gate: about a minute when the pull request's run tested the same files, and the gate's macOS jobs otherwise.
* Good, because the suite's runner time no longer grows with the number of merges, and a slow or flaky runtime test delays no merge.
* Good, because a documentation-only change needs no macOS runner and merges in about a minute.
* Good, because a release is as safe as before: it ships only files the suite passed on.
* Bad, because `main` can hold a commit that fails the suite, from its merge until a fix lands. The release gate is what keeps this honest: nothing ships from a red `main`.
* Bad, because a failure points at up to a day of merges, not at one pull request. The issue links the range, and whoever fixes it has to find the change in it.
* Bad, because a change that breaks the suite also blocks the release of every change merged with it.
* Bad, because an interface regression shows up the next morning, not while the pull request is being written. A change that is likely to break the suite can run it on its branch first, by hand.
* Bad, because a release started after a day's merges, before the night, waits half an hour for the suite.
* Bad, because the gate runs twice for each code change, on the pull request and in the queue, though its macOS jobs run again only when `main` has moved in between.
* Bad, because we still depend on GitHub Actions and on hosted macOS runners being available. When they aren't, nothing merges, and GitHub may start a scheduled run late or drop it.

### Confirmation

* `main`'s ruleset requires the `Merge gate` check and the merge queue, and `ci.yml` calls no runtime test.
* `release.yml` looks for a passed `quality.yml` run that covers its commit and runs the suite when there is none; no other workflow's run counts.
* The scripts that decide what counts as a pass have tests, and the gate runs them.
* The `quality-failure` issue is open exactly while the last nightly run failed.

## Pros and Cons of the Options

### Quality checks nightly, gating releases, behind a fast merge gate

* Good, because the suite runs at most once a day, and not at all when nothing merged.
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
