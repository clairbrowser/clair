---
status: accepted
date: 2026-12-02
decision-makers: itsjoshpark
---

# Build the engine on a self-hosted Mac and publish one prebuilt engine per key

## Context and Problem Statement

Clair's engine is ungoogled-chromium with Clair's patches. Compiling it takes hours, and most changes to Clair (Swift, scripts, documentation) don't touch it. The repository is public and uses GitHub's free hosted runners.

The first design (#1) compiled Chromium on hosted macOS runners, in a chain of up to 20 jobs that each stayed under the job time limit, for every pull request that touched a build input. The one build that finished this way took about 22.5 hours with lighter settings than a release needs (run 40894537292), the plan put a full build at 25 to 30 hours, and every push started it again.

Where and when should Chromium be compiled, so that a change that leaves the engine alone never waits for a compile, and a change to the engine can be fixed and rebuilt quickly?

## Decision Drivers

* A standard hosted Mac has 3 cores and 7 GB of memory, below Chromium's 8 GB minimum and too little for the release link.
* A hosted job ends after 6 hours and starts from a fresh machine, so no hosted build is ever incremental.
* Most pull requests don't change the engine and should be checked in minutes.
* A fix to a patch should rebuild in minutes, not hours.
* No paid runners.
* A job that compiles third-party code must not see the author's files and must be given no release secrets.
* No pull request may start a job on the machine that builds the engine. A build starts there only when someone with write access starts one.
* `main` must always have an engine to package and test.

## Considered Options

* Compile on GitHub-hosted runners in chained jobs
* Compile on a self-hosted Mac and publish one prebuilt engine per engine key
* Compile on paid runners
* Speed up hosted compiles with a shared compiler cache or remote build execution

## Decision Outcome

Chosen option: "Compile on a self-hosted Mac and publish one prebuilt engine per engine key", because it is the only option that compiles in hours instead of a day at no cost, rebuilds a patch fix in minutes, and lets every change that leaves the engine alone skip the compile.

How it works:

* **Engine key.** `scripts/engine-key.sh` hashes every engine input (the ungoogled-chromium pin, `build.sh`, `engine/`, `native/ClairHost.h` and the compiled-in branding) into a 16-character key. Clair's version and build number are not inputs, so an engine is reused across commits and releases.
* **One engine per key.** `engine.yml` builds the engine only on the self-hosted Mac (label `clair-release`, an M1 Pro with 32 GB), only when the author starts it, and it is published as `chromium-engine-<key>` in the repository `clairbrowser/engine`. The author starts a build in one of two ways: by running `engine.yml` by hand for a branch, or by starting a release from `main`, which builds the engine first when that commit's engine isn't published. Everything else downloads the engine and never compiles Chromium.
* **A workspace that persists.** The Mac keeps its source tree and build output between runs, so a patch fix recompiles only what changed.
* **The Mac only builds.** It hands the packaged engine to GitHub-hosted jobs: a hosted Mac smoke-tests it, because the runner has no login session and Chromium needs one, and a hosted Linux job publishes it as a GitHub App that can write only to `clairbrowser/engine`.
* **An isolated runner.** The runner is its own standard account, `clair-runner`, started at boot by a LaunchDaemon. It can't read the author's files. No workflow that a pull request triggers targets it, and `engine.yml` builds only branches of this repository and refuses pull request refs. The rule is about what can start a build, not where the code came from: a branch with an open pull request, or one that carries a fork's commits, is built there once someone with write access starts a build for it. The release jobs and `release-secrets-check.yml` run on the same Mac under the same account, and only they are given the release secrets, through the `release` environment.
* **Engine changes wait for their engine.** A pull request that changes the engine key passes its engine check only once that engine is published. Until then a patch check on a hosted Mac fetches the source and applies every patch, without compiling, so a patch that no longer applies is named in about 20 minutes.
* **Engine updates are proposed, not built, automatically.** A scheduled workflow keeps one pull request open for the newest ungoogled-chromium tag. Starting its build stays the author's decision.

### Consequences

* Good, because a pull request that doesn't change the engine is checked in minutes against the prebuilt engine.
* Good, because a full compile takes 3 hours 58 minutes on the Mac, and a one-line patch fix was published 6 minutes 30 seconds after its build started.
* Good, because hosted runners never compile Chromium, so their memory and time limits no longer matter for the engine.
* Good, because no engine job on the Mac holds a credential that can write to `clairbrowser/clair` or `clairbrowser/engine`.
* Good, because it costs nothing beyond a Mac the author already has.
* Bad, because every engine build depends on one machine. It is offline while it sleeps and after a restart until its disk is unlocked, and engine pull requests wait until it is back.
* Bad, because a change to the ungoogled-chromium pin compiles from scratch, about 4 hours, and someone has to start it.
* Bad, because a pull request that changes the engine can't merge until its engine is built. This is accepted so that `main` always has an engine.
* Bad, because engine builds and release jobs share one machine and one account. The engine job is never given the release secrets, but that separates jobs, not machines: third-party code that took over the runner's account during a build could reach the secrets of a later release.
* Bad, because the workspace takes about 38 GB of the Mac's internal disk, and a build refuses to start unless 30 GB would stay free.
* Bad, because an incremental build is only as correct as the logic that updates the tree in place. Where the two conflict, `build.sh` starts from fresh source.

### Confirmation

* `scripts/engine-key.test.sh` checks what is and isn't an engine input.
* The engine check is part of the required `Merge gate` check, so an engine change can't merge without a published engine.
* `runner-check.yml` fails if the runner's account is an administrator or in `staff`, if a tool the jobs call is missing, or if the workspace's build output names a folder the account can't reach.
* `engine.yml` verifies the app's identity and a hosted Mac smoke-tests the packaged engine before it is published.
* The engine requirements of [the `build-pipeline` spec](../../openspec/specs/build-pipeline/spec.md) state the behavior, and `openspec validate` runs in the merge gate.

## Pros and Cons of the Options

### Compile on GitHub-hosted runners in chained jobs

Up to 20 jobs, each compiling until shortly before the 6-hour limit and passing the partial build output to the next. This is how ungoogled-chromium-macos builds, and how #1 built Clair.

* Good, because it needs no hardware and costs nothing in a public repository.
* Good, because every build starts from a clean machine.
* Bad, because a build took about 22.5 hours even with lighter settings, and every push restarted it.
* Bad, because 7 GB of memory is too little for the official release link, so releases could not be built this way at all.
* Bad, because nothing is incremental: a one-line patch fix costs a full build.

### Compile on a self-hosted Mac and publish one prebuilt engine per engine key

The pattern Crest (`pauljoda/Crest`) uses.

* Good, because a full compile takes about 4 hours and a patch fix a few minutes.
* Good, because changes that leave the engine alone never wait for a compile.
* Good, because it is free.
* Neutral, because an engine built on a branch is also the engine for the merged commit, as long as the engine inputs are the same.
* Bad, because it depends on one machine and on the author starting each build.
* Bad, because a persistent machine that compiles third-party code needs its own account, its own publishing path and a rule that it never runs pull request jobs.

### Compile on paid runners

Depot, estimated at about $34 for a release build, or GitHub's larger runners, which need a Team plan.

* Good, because it removes the dependence on one machine and on the author being available.
* Good, because builds could start automatically.
* Bad, because it costs money for every build, and a from-scratch build is needed for every engine update.
* Neutral, because it stays the fallback if the self-hosted Mac becomes impractical.

### Speed up hosted compiles with a shared compiler cache or remote build execution

`sccache` or remote build execution in front of the hosted chain.

* Good, because unchanged files would not be recompiled.
* Bad, because it needs paid storage or a paid build service.
* Bad, because the hosted runner's memory limit for the release link stays.

## More Information

* History: #1 (2026-10-29) built on hosted runners. #6 (2026-10-29) revised the plan to prebuilt engines after comparing Crest and Dia. #20 (2026-11-01) removed the hosted compile jobs, and their fetch and patch job became the patch check. #33 (2026-11-04) skipped the patch check once an engine is published. #211 (2026-11-21) added the engine update pull request. #301 (2026-12-01) moved the runner from the author's account to its own. #309 (2026-12-02) moved engines to `clairbrowser/engine` and publishing to a hosted job.
* Design records: the archived OpenSpec changes [`ship-plain-ungoogled-build`](../../openspec/changes/archive/2026-11-05-ship-plain-ungoogled-build/design.md) (D9 to D11), [`automate-engine-updates`](../../openspec/changes/archive/2026-11-20-automate-engine-updates/design.md) and [`move-engines-to-own-repo`](../../openspec/changes/archive/2026-12-01-move-engines-to-own-repo/design.md).
* How to use it: [Building](../building.md) and [The self-hosted runner](../runner.md), which also hold the measured build times and workspace sizes.
* [ADR 0002](0002-ci-cd-shaped-by-hosted-macos-runner-limits.md) builds on this decision for the checks and merges around the engine.
* Revisit when: the Mac can no longer serve as the build machine; engine builds are needed more often than the author can start them; or hosted macOS runners gain enough memory and time to build a release.
