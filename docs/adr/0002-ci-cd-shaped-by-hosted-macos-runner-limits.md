---
status: accepted
date: 2026-12-02
decision-makers: itsjoshpark
---

# CI/CD shaped by hosted macOS runner limits: a fast merge gate and quality checks in a merge queue

## Context and Problem Statement

Every change to Clair has to be checked, `main` has to stay releasable, and a release has to be signed and notarized. [ADR 0001](0001-build-the-engine-on-a-self-hosted-mac.md) settled where Chromium is compiled: on one self-hosted Mac, published as a prebuilt engine. Everything else needs a Mac too: building and testing the native layer, the script tests, and the runtime suite, which packages the app and drives its interface.

The free Macs are GitHub-hosted runners, and they are slow and scarce:

* The organization can run at most 5 hosted macOS jobs at once, sometimes fewer. Linux jobs start at once.
* Clair's macOS jobs need the `xcode-27` image, a public preview. Of the first 6 quality runs, 2 failed after 15 minutes because no runner took the job. Across 682 hosted macOS jobs up to 2026-12-02, 26% waited more than 2 minutes for a runner, and the longest wait was 29 minutes.
* The runtime suite is about an hour of tests that can't run in parallel on one machine. Split over three runners, each group takes about 23 minutes.

Until 2026-12-02 the quality checks ran after each merge and didn't block it. In practice they blocked it anyway: a pull request that touched the interface ran them by hand on its branch, and someone waited for the result before merging. Those branch runs used more macOS minutes than the runs on `main`, and a third of the merge gate's macOS jobs (100 of 308) ran on documentation branches that needed no Mac.

How should checks, merges and releases be arranged so that a pull request gets its answer in minutes, `main` only receives changes that pass the full suite, and the pipeline asks as little as possible of hosted macOS runners?

## Decision Drivers

* A pull request's checks should finish in minutes; the merge gate's target is under 10.
* Hosted macOS runners are capped at 5 at once and are not always available, so the pipeline must use few of them and never all of them for one merge.
* Linux runners are plentiful, so anything that can run on Linux should.
* The runtime suite must pass before a change reaches `main`, and no release ships without it.
* Nobody should have to start a run by hand and wait for it before merging.
* No pull request may start a job on the self-hosted Mac, and its runner has no login session.
* Release secrets must never be given to a job that runs pull request code or compiles third-party code.
* No paid runners.

## Considered Options

* Quality checks after merge, started by hand on a branch when needed
* Quality checks in a merge queue, behind a fast merge gate
* Quality checks on every pull request push
* More parallel test groups
* Run the checks on the self-hosted Mac

## Decision Outcome

Chosen option: "Quality checks in a merge queue, behind a fast merge gate", because it runs the suite once per merge on the exact commit that lands, keeps a pull request's own checks at a few minutes, never uses more than three macOS runners for one merge, and makes the suite a real gate that nobody waits on.

The pipeline as it stands:

| Work | Runs on | Started by |
|---|---|---|
| Engine build (`engine.yml`, see ADR 0001) | Self-hosted Mac | The author, by hand, or a release whose commit has no published engine |
| Engine smoke test and publishing | Hosted Mac, then Linux as a GitHub App | The engine build |
| Merge gate: `Lint`, `Changes`, engine check, `Merge gate` (`ci.yml`) | Linux | Every pull request, merge group and push to `main` |
| Merge gate: script tests, native layer build and unit tests | Hosted Mac, 2 jobs | The same, unless the change is documentation-only |
| Patch check | Hosted Mac | A pull request whose engine key changed and whose engine isn't published |
| Quality checks: the runtime suite in 3 groups (`quality.yml`) | Hosted Mac, 3 jobs | The merge queue, after the two macOS jobs pass; by hand on a branch; a release |
| Release: validate, package, sign, notarize, publish (`release.yml`) | Self-hosted Mac, `release` environment | The author, by hand from `main` |
| Engine update pull request | Linux, as a GitHub App | A schedule, every 6 hours |

The rules that make it work:

* **Two tiers.** A pull request runs only the merge gate. When it is added to `main`'s merge queue, its merge group runs the gate again and then the quality checks, on the commit that will land, and merges only if they pass.
* **Quality waits for the fast jobs.** In a merge group the suite starts only after the two macOS jobs of the gate have passed. A merge group then uses two macOS runners and afterwards three, never five, and one that fails the fast jobs runs no suite.
* **One merge-queue entry is built at a time,** since each holds three macOS runners for about 25 minutes.
* **Documentation-only changes use no Mac in the merge gate.** Lint, OpenSpec validation and the Changie check run on Linux, and `scripts/docs-only.sh` decides whether the gate's two macOS jobs run at all. In the merge queue such a change also skips the suite when the lookup finds a passed run that covers the merge group's commit, which for a documentation-only change includes a pass on the commit before it. The suite runs when the lookup finds none, or fails.
* **One required check.** GitHub counts a skipped required check as passed, so the `Merge gate` job is the only check `main`'s ruleset requires from GitHub Actions. It fails unless every other job passed or was skipped on purpose (`scripts/merge-gate.sh`).
* **A passed run is reused.** A commit whose file tree already passed the suite, or that adds only documentation to one that did, doesn't run it again (`scripts/find-quality-pass.sh`). The run on each push to `main` and each release look for a pass the same way.
* **Never add a macOS job or a test group.** With a limit of five, every extra one makes other work wait.
* **Secrets stay with the release.** The merge gate and the quality checks get no secrets. The signing and notarization credentials live in the `release` environment, which only `main` can use, and reach only the self-hosted Mac. The release pushes its commit to `main` with a deploy key, which is on the ruleset's bypass list.

### Consequences

* Good, because a pull request's merge gate takes about 6 minutes when a runner is free.
* Good, because a documentation-only change normally uses no macOS runner, and went through the queue in under a minute (#326).
* Good, because a code change merges by itself about 30 minutes after it is queued (#325: 29.5 minutes), with no run to start or watch.
* Good, because `main` receives the exact commit the queue tested.
* Good, because the suite runs once per merge instead of on a branch and then sometimes again on `main`.
* Bad, because code merges go through one at a time, about two an hour.
* Bad, because everything still depends on GitHub Actions and on hosted macOS runners being available. When they are not, nothing merges.
* Bad, because the suite still takes about 23 minutes per group, and it can only get faster by making the tests faster, not by adding runners.
* Bad, because the fast checks run twice for every code change, once on the pull request and once in its merge group.
* Bad, because a regression in the interface is found when the pull request is queued, not while it is being written, unless its author starts the suite on the branch.
* Bad, because the merge-queue path adds scripts that decide what counts as a pass, and a mistake in them would let a change through.

### Confirmation

* `main`'s ruleset requires the `Merge gate` and `CodeRabbit` checks and a merge queue that builds one entry at a time.
* `scripts/merge-gate.test.sh`, `scripts/docs-only.test.sh` and `scripts/find-quality-pass.test.sh` cover the scripts the gate relies on, and `actionlint` checks the workflows in the `Lint` job.
* The requirements of [the `build-pipeline` spec](../../openspec/specs/build-pipeline/spec.md) and [the `release-distribution` spec](../../openspec/specs/release-distribution/spec.md) state the behavior.
* A release looks for a passed quality run that covers its commit, runs the suite itself when there is none, and packages only if it passed.
* Whoever reads a quality run compares the three groups' durations and rebalances them when the longest and shortest are more than 5 minutes apart.
* The first merge-queue runs behaved as designed: #325 ran the gate and then the suite on its merge group's commit (groups of 22.9, 23.2 and 22.8 minutes), and the run on `main` afterwards found that pass and skipped the suite. #326, documentation-only, ran no macOS job.

## Pros and Cons of the Options

### Quality checks after merge, started by hand on a branch when needed

The design until 2026-12-02. The merge gate was the only required check; the suite ran on each push to `main` and opened a `quality-failure` issue when it failed.

* Good, because the merge gate stays fast and the suite never holds up a merge.
* Good, because it is simple: one workflow per trigger.
* Bad, because a broken `main` is found after the fact, and then blocks every release until it is fixed.
* Bad, because in practice the suite was run by hand before merging anyway, so people waited on it without it being a gate.
* Bad, because those hand-started runs used more macOS minutes than the runs on `main`, and their result only carried over to `main` when the branch was up to date (47 of 77 pushes).

### Quality checks in a merge queue, behind a fast merge gate

* Good, because the suite runs once per merge, on the commit that lands.
* Good, because queuing replaces waiting: the merge happens unattended.
* Good, because one merge never uses more than three macOS runners at once.
* Neutral, because the fast checks run again in the merge group, which costs two macOS runners for about 6 minutes per merge.
* Bad, because a merge takes about 30 minutes from queuing, and merges are serialized.
* Bad, because it needs a merge-group path through the workflows, with its own engine check and its own rule for what counts as a pass.

### Quality checks on every pull request push

Make the suite part of the merge gate itself.

* Good, because it is the easiest arrangement to understand, and every push gets the full answer.
* Bad, because every push would hold three more macOS runners for about 25 minutes. That is an estimated doubling of the suite's macOS load, against a limit of five.
* Bad, because a pull request's checks would take about 25 minutes instead of 6.
* Bad, because the tree tested on a pull request is not always the tree that lands, so `main` would still need its own run.

### More parallel test groups

Split the suite over four or five runners to shorten each group.

* Good, because each group would take an estimated 15 to 18 minutes instead of 23.
* Bad, because one quality run would then hold four or five of the five macOS runners, and every other pull request's merge gate would wait.
* Bad, because each extra group repeats about 3 minutes of packaging and building.

### Run the checks on the self-hosted Mac

Use the Mac that builds the engine for the merge gate and the suite as well.

* Good, because it has more cores and memory than a hosted runner and is not subject to the limit of five.
* Bad, because it would let pull requests start jobs on the machine that holds the engine workspace and signs releases.
* Bad, because the runtime suite drives the interface and needs a login session, which the runner's account doesn't have, and it deletes the current user's Clair data.
* Bad, because it is one machine that is not always online, and a 4-hour engine build would block every check.

## More Information

* History: #25 (2026-11-02) added the engine check and retired the hosted build workflow. #57 (2026-11-04) made the release push with a deploy key. #106 (2026-11-08) split the suite in two and began reusing a passed run. #195 (2026-11-19) split it into three balanced groups. #324 (2026-12-02) added the merge queue path, the `Lint`, `Changes` and `Merge gate` jobs and documentation-only skipping. #325 (2026-12-02) made the queue's quality checks wait for the fast jobs.
* Design records: the archived OpenSpec changes [`ship-plain-ungoogled-build`](../../openspec/changes/archive/2026-11-05-ship-plain-ungoogled-build/design.md) (D5, D6 and D12) and [`run-quality-in-merge-queue`](../../openspec/changes/archive/2026-12-02-run-quality-in-merge-queue/design.md).
* How to use it: [Building](../building.md), [Releasing](../releasing.md) and [The self-hosted runner](../runner.md).
* Revisit when: the limit of five hosted macOS jobs changes; the `xcode-27` image leaves preview or becomes unreliable; a quality group takes more than about 30 minutes; or one merge at a time starts to hold work up.
