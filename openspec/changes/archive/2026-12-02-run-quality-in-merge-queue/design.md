# Design

## Context

- `ci.yml` runs on pull requests and pushes to `main`. `main`'s ruleset requires its jobs `Script tests and lint`, `Native layer build and tests` and `Engine check` by name, from GitHub Actions, plus `CodeRabbit`. It allows only squash merges, needs one approval and resolved review threads, and doesn't need branches to be up to date. There is no merge queue.
- `quality.yml` runs on pushes to `main`, by hand (`workflow_dispatch`) and from `release.yml` (`workflow_call`). Its `lookup` job, on pushes only, runs `find-quality-pass.sh`, which lists the 30 newest successful `quality.yml` runs and compares their commits' file trees with the pushed commit's, walking back through documentation-only commits. `release.yml` uses the same script to decide whether its commit's quality checks passed.
- A run started by `workflow_call` is part of its caller's run: `gh run list --workflow quality.yml` doesn't list it.
- Merge queues are available to every public repository owned by an organization (GitHub Docs, "Managing a merge queue"). The queue builds a temporary branch `gh-readonly-queue/main/pr-<n>-<sha>` holding `main` and the queued pull requests, sends a `merge_group` event, and merges once the checks the ruleset requires pass on that commit. A required check that never reports on it holds the entry until the queue's timeout, then removes it. A pull request must pass the same required checks before it can be queued.
- GitHub counts a skipped required check as passed, and a job is skipped when a job it `needs` fails, unless its `if` says otherwise.
- `CodeRabbit` reports a successful check titled "Pull request review passed" on a merge queue's commit, without reviewing it, so that the required check doesn't hold up the queue (CodeRabbit's docs, "Status check").
- `engine.yml`'s `recheck` job finds failed check runs named `Engine check` on open pull requests' head commits and re-runs them with `gh run rerun --job`, which also re-runs the jobs that depend on them. `scripts/engine-update-status.sh` reads the `Engine key`, `Patch check` and `Engine check` jobs of `pull_request` runs of `ci.yml` on the `engine-update` branch.
- The organization runs at most 5 hosted macOS jobs (`xcode-27`) at once. Linux jobs start at once.

## Goals / Non-Goals

**Goals:**
- The quality checks pass on the exact tree that lands on `main` before it lands, once, and nobody starts or waits on a run by hand.
- A documentation-only change uses no macOS runner, in a pull request, in the merge queue or on `main`.
- No failure can pass the gate by making a job skip.
- Merging this change is safe while the queue is still off, and `main` keeps its quality coverage throughout.

**Non-Goals:**
- Changing the repository's settings: the owner does that after the merge (D7).
- Changing what the quality checks or the merge gate test.
- More macOS jobs or matrix entries.

## Approaches

Where the suite runs for a merge group:

- **A. `ci.yml` calls `quality.yml` on `merge_group`, and its `Merge gate` job requires it (chosen).** One required check covers both the pull request, where the quality job is skipped by design, and the merge group, where it must pass. `find-quality-pass.sh` has to list `ci.yml`'s merge group runs too, since a called run isn't a `quality.yml` run (D3).
- **B. `quality.yml` runs on `merge_group` as its own workflow, with a required check of its own.** `find-quality-pass.sh` would find those runs unchanged, but the required check must also pass on the pull request, where the suite doesn't run. That needs a job of the same name reporting on pull requests: either `quality.yml` running on `pull_request` (whose successful runs `find-quality-pass.sh` would then take for passes on trees the suite never ran on), or a job of that name in another workflow, which would also report, skipped and so passing, on the merge group commit before the suite finishes.
- **C. The merge gate waits for a separate `quality.yml` run.** A Linux job polling another workflow for 25 minutes, and a second place that decides what counts as a pass.

## Decisions

### D1. The merge queue's quality checks

`ci.yml` gains the `merge_group` trigger and a `Quality` job that calls `quality.yml` when the event is `merge_group`, after the engine check, with the permissions its jobs ask for (`contents: read`, `actions: read`, `issues: write`; the `report` job doesn't run there). It also waits for the two macOS jobs, `Script tests and lint` and `Native layer build and tests`, and runs only when each passed or was skipped (a documentation-only merge group). Running alongside them would save about 6 minutes a merge, but the merge group would then hold all 5 of the organization's hosted macOS runners for those minutes, so every pull request's merge gate would wait, and a merge group that fails them would still run the suite. A merge waits in the queue unattended; an author waits for a pull request's gate. When the macOS jobs fail, `Quality` is skipped, and `Merge gate` fails on both counts (D6).

`quality.yml`'s `lookup` job runs on merge groups as on pushes. A merge group whose tree already passed (its branch was up to date and its quality checks ran by hand), or whose change is documentation-only on top of a covered `main`, skips the suite.

The queue should build one entry at a time (build concurrency 1): each entry holds 2 macOS runners for about 6 minutes and then 3 for about 25, and a second entry built at once would wait for runners anyway, and be rebuilt if the first failed.

### D2. The engine check in the merge queue

`Engine key` and `Engine check` run on merge groups. The key is the merge group commit's, compared with `merge_group.base_sha`; the check passes when it is unchanged, and otherwise only when `chromium-engine-<key>` is published. That is the engine the quality checks download, and it can differ from every pull request's own key when two of them change engine inputs. The patch check doesn't run there: an unpublished engine fails the merge group anyway, and 20 minutes of a Mac wouldn't change that. The failure says to merge `main` into the branch, build its engine and queue it again. `recheck` doesn't re-run merge groups: they are not pull request heads, and a failed merge group has already left the queue.

### D3. What counts as a quality pass

A successful `ci.yml` run for a merge group counts as a quality pass for the merge group's commit. Its `Merge gate` fails unless the `Quality` job passed, and that job passes only when the suite passed or its lookup found a pass that covers the tree, which is what a successful `quality.yml` run means today. `find-quality-pass.sh` lists the newest successful runs of both kinds (`gh run list --workflow ci.yml --event merge_group --status success`) and sorts them together, newest first. Trees are compared, not commits: whether the queue lands the merge group commit itself or a copy of it, `main` gets its tree.

The run on each push to `main` stays. Once the queue lands a merge group, that run finds the merge group's pass and skips the suite on Linux, as it does today for an up-to-date branch. While the queue isn't required, it keeps covering `main` exactly as now, and later it still covers commits that reach `main` without the queue (release commits pushed with the deploy key, or an admin's bypass). A follow-up may drop it once the queue has run for a while, but it costs one Linux job per merge and is the only path that reports to the `quality-failure` issue, so this design keeps it.

### D4. Documentation-only changes

`scripts/docs-only.sh` reads changed paths and exits 0 when each is under `openspec/`, `docs/` or `.changes/`, or is Markdown at the repository root. `find-quality-pass.sh` calls it in place of its own copy of the rule.

`ci.yml`'s `Changes` job (Linux) diffs what the change adds to its base: for a pull request, its base commit to its head through their merge base; for a merge group, `base_sha..head_sha`; for a push, `before..sha`. It lists them with `--no-renames`, as `find-quality-pass.sh` does, since a rename otherwise shows only its new path, and moving code into `docs/` would read as documentation. It outputs `docs_only=true` only when the script says so. The macOS jobs run `if: !cancelled() && needs.changes.outputs.docs_only != 'true'`, so when `Changes` fails they run rather than skip. The engine jobs don't depend on it: a documentation-only change keeps its key, so they finish at once on Linux.

### D5. Lint on Linux

shellcheck, actionlint, `openspec validate`, the Changie check and the appcast's `xmllint` move to a `Lint` job on `ubuntu-latest`, which runs for every change, so a documentation-only change still has its OpenSpec files and Changie fragments checked. shellcheck and actionlint are downloaded at pinned versions (0.11.0 and 1.7.12, what Homebrew gave the macOS job) and checked against their SHA-256. shellcheck's findings depend on its version and each script's shebang (`#!/bin/bash`), not on the platform it runs on. actionlint runs that shellcheck over the workflows' `run` steps, as it did on macOS. Changie comes from the same action and version, which supports Linux. `xmllint` is installed from `libxml2-utils` if the image lacks it. The macOS job keeps the script tests and what they need (cmark-gfm, librsvg, Python, Changie, the DMG artwork tools).

### D6. The `Merge gate` job

`Merge gate` needs every job of the gate, runs with `always()`, and runs `scripts/merge-gate.sh` with the event, the `Changes` output and each job's result. It passes only when:

| Job | Must be |
|---|---|
| `Changes`, `Lint` | success |
| `Script tests and lint`, `Native layer build and tests` | success, or skipped when `Changes` passed and said documentation-only |
| `Engine check` | success on `pull_request` and `merge_group`, skipped on `push` |
| `Quality` | success on `merge_group`, skipped otherwise |

`always()`, not `!cancelled()`: a cancelled run's gate must fail, not skip. `engine-update-scripts` stays outside it, as automate-engine-updates D1 left it out of the required checks. When `recheck` re-runs an `Engine check`, GitHub re-runs `Merge gate` too, since it depends on it, so the pull request still turns green by itself.

`Script tests and lint` keeps its name, though its lint has moved, because the ruleset requires that name until the owner replaces the three names with `Merge gate`. Until then, those three still report on every pull request: a documentation-only pull request skips the two macOS ones, which the ruleset counts as passed, as the gate does.

### D7. Order of the switch

1. This change merges with the queue off. Pull requests and pushes behave as today, except that documentation-only changes skip the macOS jobs and lint runs on Linux. `main`'s quality coverage is unchanged: every push runs `quality.yml` with its lookup.
2. Right after step 1, before any other pull request merges, the owner replaces the three required job names with `Merge gate` (GitHub Actions as the source), keeping `CodeRabbit`. Between the two steps, `Lint` runs but no required check covers it, so nothing else merges in that window. `Merge gate` reports on every pull request opened or updated after step 1.
3. The owner adds the merge queue rule to `main`'s ruleset: squash, build concurrency 1, every entry passing its required checks (`ALLGREEN`), and a status check timeout of 90 minutes (a merge group takes about 35 minutes, plus waiting for macOS runners). The group sizes keep GitHub's defaults, 1 to 5 with a 5-minute wait: with one build at a time, a group never waits for another.
4. The first queued pull request verifies the `merge_group` path: `Merge gate` and `CodeRabbit` report on the merge group commit, the quality checks run there, the queue merges, and the push run on `main` finds the merge group's pass. If `CodeRabbit` doesn't report there, the owner removes it from the required checks: the ruleset still requires an approving review and resolved threads.

Steps 2 and 3 can be one edit of the ruleset. The deploy key and organization admins stay on its bypass list, so the release's push to `main` isn't held by the queue.

To roll back after step 2, the ruleset changes first: one edit removes the merge queue rule and requires the three job names again in place of `Merge gate`. Then a pull request reverting this change merges next, before any other: its own checks run the old `ci.yml`, which reports those three names, with lint back in `Script tests and lint`. Reverting the workflows first would leave `Merge gate` required with nothing reporting it, and every pull request blocked.

## Risks / Trade-offs

- [The `merge_group` path can't run before the owner enables the queue] → The scripts it relies on are tested, actionlint checks the workflow, and D7's step 4 is the first real run, with the push run on `main` as the net if it goes wrong.
- [A merge group holds 2 macOS runners for about 6 minutes, then 3 for about 25] → One entry at a time (D1), never more than 3 runners at once, so a pull request's two macOS jobs can always start beside it, and documentation-only entries use none. A merge waits about 35 minutes in the queue instead of an author waiting for a run they started by hand.
- [The push run on `main` might start before the merge group's run is listed as successful] → Its lookup then finds nothing and the suite runs again on `main`: slower, never wrong. The queue merges only after `Merge gate`, the run's last job, has passed.
- [A cancelled or failed `Changes` job] → The macOS jobs run anyway, and `Merge gate` fails.
- [`CodeRabbit`'s pass on a merge group isn't a review] → The review happened on the pull request, which the ruleset requires before queuing.
- [`Script tests and lint` no longer lints] → Until step 2, a lint failure shows as a failed `Lint` job and `Merge gate` but doesn't block merging by itself, so step 2 follows step 1 before anything else merges. Keeping the lint in a required job instead would mean either a Mac for lint again or a macOS job waiting on `Lint`, and neither would cover a documentation-only pull request, whose macOS jobs are skipped. A follow-up renames the job once the ruleset no longer names it.
