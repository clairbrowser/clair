---
status: accepted
date: 2026-12-02
decision-makers: itsjoshpark
---

# Build the engine on a self-hosted Mac

## Context and Problem Statement

Clair's engine is ungoogled-chromium with our patches. Compiling it takes hours, and most changes to Clair don't touch it.

We first compiled it on GitHub's hosted macOS runners, in a chain of up to 20 jobs. A hosted Mac has 3 cores and 7 GB of memory, stops a job after 6 hours and starts every job from a fresh machine. One build took about 22.5 hours, and every push started it again.

Where should we compile Chromium, so that most changes never wait for a compile and an engine fix rebuilds quickly?

## Decision Drivers

* A build finishes in hours, not a day.
* A patch fix rebuilds in minutes.
* A change that doesn't touch the engine never waits for a compile.
* `main` always has an engine.
* We stay on free runners.
* Third-party build code stays away from the author's files and the release secrets.
* No pull request can start a job on the build machine.

## Considered Options

* GitHub-hosted runners, in chained jobs
* A self-hosted Mac, with one prebuilt engine per engine key
* Paid runners
* Hosted runners with a shared compiler cache

## Decision Outcome

Chosen option: "A self-hosted Mac, with one prebuilt engine per engine key", because it is the only free option that builds in hours and rebuilds a fix in minutes.

We build the engine on one self-hosted Mac that keeps its workspace between runs. A hash of the engine's inputs, the engine key, names each build, and we publish one prebuilt engine per key. Everything else downloads that engine and never compiles Chromium. The author starts each build, by hand or through a release.

### Consequences

* Good, because a change that doesn't touch the engine is checked in minutes.
* Good, because a full build takes about 4 hours and a one-line patch fix about 6 minutes.
* Good, because it costs nothing beyond a Mac the author already has.
* Bad, because every engine build depends on one machine and on the author starting it. An engine update is a 4-hour build.
* Bad, because a pull request that changes the engine can't merge until its engine is built. We accept that so `main` always has an engine.
* Bad, because engine builds and releases share that Mac and one account. Only which job is given the release secrets keeps third-party build code away from them.

### Confirmation

* The merge gate fails a pull request whose engine isn't published.
* `runner-check.yml` checks the runner's account, tools and workspace.
* A hosted Mac smoke-tests every engine before it is published.

## Pros and Cons of the Options

### GitHub-hosted runners, in chained jobs

* Good, because it needs no hardware and is free.
* Bad, because a build took about 22.5 hours and every push restarted it.
* Bad, because 7 GB of memory is too little to link a release build.

### A self-hosted Mac, with one prebuilt engine per engine key

* Good, because builds take hours and fixes take minutes.
* Good, because it is free.
* Bad, because it depends on one machine and one person.
* Bad, because a machine that keeps its state needs its own account, and a rule that no pull request can start a job on it.

### Paid runners

* Good, because builds wouldn't depend on one machine or on the author.
* Bad, because every build costs money: about $34 on Depot, by the estimate at the time.
* Neutral, because it stays our fallback if the Mac becomes impractical.

### Hosted runners with a shared compiler cache

* Good, because unchanged files wouldn't be recompiled.
* Bad, because it needs paid storage, and the memory limit stays.

## More Information

* [Building](../building.md) and [The self-hosted runner](../runner.md) describe how it works day to day, with the measured build times.
* [ADR 0002](0002-ci-cd-shaped-by-hosted-macos-runner-limits.md) covers the checks and merges built around this decision.
* Design records: the archived OpenSpec changes [`ship-plain-ungoogled-build`](../../openspec/changes/archive/2026-11-05-ship-plain-ungoogled-build/design.md), [`automate-engine-updates`](../../openspec/changes/archive/2026-11-20-automate-engine-updates/design.md) and [`move-engines-to-own-repo`](../../openspec/changes/archive/2026-12-01-move-engines-to-own-repo/design.md).
* Revisit this if the Mac can no longer serve as the build machine, or if we need engine builds more often than the author can start them.
