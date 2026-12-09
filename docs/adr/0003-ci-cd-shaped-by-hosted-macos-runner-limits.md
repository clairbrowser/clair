---
status: accepted
date: 2026-12-02
decision-makers: itsjoshpark
---

# CI/CD shaped by hosted macOS runner limits

## Context and Problem Statement

Every change to Clair needs a Mac to check it: the native layer has to build and pass its tests, and the runtime suite has to drive the packaged app. [ADR 0001](0001-where-to-build-the-chromium-engine.md) keeps the Chromium build off those Macs, but everything else runs on GitHub's hosted macOS runners, which are slow and scarce:

* We can run at most 5 macOS jobs at once, sometimes fewer.
* The image we need is a preview. About a quarter of our macOS jobs waited more than 2 minutes for a runner, and a few never got one.
* The runtime suite is about an hour of tests. Split over three runners, it takes about 23 minutes.

The suite used to run after each merge and didn't block it. In practice we ran it by hand on the branch and waited for it before merging anyway.

How do we arrange checks, merges and releases so that a pull request gets its answer in minutes, `main` only takes changes that pass the suite, and we ask as little as possible of hosted macOS runners?

## Decision Drivers

* A pull request's checks finish in minutes.
* The suite passes before a change reaches `main`.
* Nobody starts a run by hand and waits for it.
* One merge never takes all five macOS runners.
* Anything that can run on Linux does.
* No pull request can start a job on the self-hosted Mac.
* No fork pull request can start a job on a third-party runner.
* We stay on free runners.

## Considered Options

* Quality checks after merge
* Quality checks in a merge queue, behind a fast merge gate
* Quality checks on every push
* More parallel test groups
* Checks on the self-hosted Mac

## Decision Outcome

Chosen option: "Quality checks in a merge queue, behind a fast merge gate", because it makes the suite a gate that nobody waits on, runs it at most once per merge, and keeps a pull request's checks at a few minutes.

A pull request runs only the merge gate. When it is queued, its merge group runs the gate again and then the suite, and merges if both pass. The suite is skipped when it has already passed on the same files, or when the change adds only documentation to a commit that passed. The queue builds one entry at a time. Documentation-only changes skip the gate's macOS jobs. Releases are packaged and signed on the self-hosted Mac, the only place the signing secrets go.

The jobs that launch an app, the runtime suite and the engine smoke test, run on GitHub's `xcode-27` runner, and the other hosted macOS jobs, the native build and tests among them, on a third-party provider's Macs: on 2026-12-08 some of the provider's Macs couldn't bring an app to the foreground or finish an `NSPopover`'s closing animation, so those jobs failed depending on the Mac they got. The native tests no longer wait for that animation (#407). On 2026-12-09 every one of the provider's Macs started its job with the display asleep and the screen locked, unlike GitHub's image, which keeps the display awake and logs in unlocked: nothing drew, and no app could come to the foreground. The native job keeps the display awake with `caffeinate`, which lets AppKit draw and finish its animations, but the screen stays locked, so a job that brings an app to the foreground still needs GitHub's runner. A fork's pull request runs every job on GitHub's runners, and the provider's runners are locked down as in [Third-party hosted runners](../runner.md#third-party-hosted-runners).

| Work | Runs on | Started by |
|---|---|---|
| Engine build | Self-hosted Mac | The author, by hand or through a release |
| Merge gate: lint, engine check | Linux | Every pull request and merge group |
| Merge gate: script tests | Third-party hosted Mac | The same, unless documentation-only |
| Merge gate: native build and tests | Third-party hosted Mac | The same, unless documentation-only |
| Engine smoke test | GitHub-hosted Mac | Each engine build, before the engine is published |
| Patch check | Third-party hosted Mac | A pull request that changes the engine, until its engine is published |
| Quality checks: the runtime suite | GitHub-hosted Mac, 3 jobs | The merge queue, after the gate's macOS jobs pass |
| Release: package, sign, notarize, publish | Self-hosted Mac | The author, by hand from `main` |

### Consequences

* Good, because a pull request's checks take about 6 minutes.
* Good, because a code change merges by itself about 30 minutes after it is queued.
* Good, because a documentation-only change normally needs no macOS runner and merges in about a minute.
* Good, because `main` only takes a commit whose files have passed the suite, or that adds only documentation to one that has.
* Bad, because code merges go one at a time, about two an hour.
* Bad, because we still depend on GitHub Actions and on hosted macOS runners being available. When they aren't, nothing merges.
* Bad, because the suite still takes about 23 minutes, and only faster tests can shorten it, not more runners.
* Bad, because the gate runs twice for each code change, on the pull request and in the queue.
* Bad, because an interface regression shows up when the pull request is queued, not while it is being written.
* Bad, because the provider's free plan has a monthly allowance of minutes. Once it is used up, the macOS jobs wait for a runner and nothing merges.
* Bad, because keeping fork pull requests off the provider's runners depends on settings outside the repository, and on checking that a fork's pull request changes nothing in `.github/` before approving its run.

### Confirmation

* `main`'s ruleset requires the `Merge gate` check and the merge queue.
* The scripts that decide what counts as a pass have tests, and the gate runs them.
* The first queued changes behaved as designed: a code change merged in 29.5 minutes, and a documentation-only change ran no macOS job.
* The third-party runner group and the repository's approval setting are set and checked as in [Third-party hosted runners](../runner.md#third-party-hosted-runners).

## Pros and Cons of the Options

### Quality checks after merge

* Good, because merges never wait for the suite.
* Bad, because a broken `main` is found after the fact.
* Bad, because we ran the suite by hand before merging anyway, which used more runner time than the runs on `main`.

### Quality checks in a merge queue, behind a fast merge gate

* Good, because the suite runs at most once per merge, on the commit that lands.
* Good, because queuing replaces waiting.
* Good, because one merge uses at most three macOS runners at once.
* Bad, because a merge takes about 30 minutes, and merges are serialized.

### Quality checks on every push

* Good, because every push gets the full answer.
* Bad, because every push would hold three more macOS runners for about 25 minutes, against a limit of five.
* Bad, because a pull request's checks would take about 25 minutes instead of 6.

### More parallel test groups

* Good, because each group would be shorter.
* Bad, because one run would then hold four or five of our five macOS runners.

### Checks on the self-hosted Mac

* Good, because it is faster than a hosted runner and outside the limit of five.
* Bad, because pull requests could then start jobs on the machine that signs releases.
* Bad, because the suite needs a login session, which the runner doesn't have, and deletes the current user's Clair data.
* Bad, because a 4-hour engine build would block every check.
