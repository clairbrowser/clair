# Proposal

## Why

The merge queue is the bottleneck: a code change takes about 49 minutes to merge, and 13 to 16 of them repeat work that passed minutes earlier. A merge group runs the merge gate's two macOS jobs, `Script tests` and `Native layer build and tests`, and its quality checks wait for both, so that one merge never holds all 5 of the organization's hosted macOS runners. In merge group run 50741742996 the gate's jobs started at 06:17:43, the native job took 929 seconds, and `Quality` started only at 06:33:45; the suite then took 32 minutes. The pull request's own run (50739851334) had passed the same two jobs just before, on the same files: the pull request's head commit and the merge group's commit have the same tree, `626a267`.

ADR 003 lists "the gate runs twice for each code change" among the costs it accepted. The quality checks already avoid the same cost: they skip the suite when a passed run covers a commit with the same file tree (`find-quality-pass.sh`).

## What Changes

- A macOS job of the merge gate that passes leaves a record: an artifact named for the job and for the file tree of the commit it checked out. For a pull request that is the merge of the branch into its base, which is what the job tested.
- In a merge group, the `Changes` job looks for such a record for the merge group's tree, one job at a time (`.github/scripts/merge-gate/find-gate-pass.sh`, new). A record counts only when its run is a `pull_request` or `merge_group` run of this repository's `ci.yml`, not from a fork, and the job concluded `success` in that run's latest attempt. A job with such a run is skipped; one without, or whose lookup fails, runs as today.
- `merge-gate.sh` accepts a skipped macOS job in a merge group only when the `Changes` job passed and said a run already passed that job. Each job is judged by itself.
- `Quality` already starts when the two jobs are skipped, so the suite starts about a minute after the merge group is created, and the merge group holds only the suite's 3 macOS runners.
- A pull request's own gate is unchanged: it always runs both jobs.

Out of scope:
- Making the jobs themselves faster, or changing what they test (the `ClairUI` unit tests are trimmed separately in the same pull request).
- Skipping the Linux jobs, which take about a minute and start at once.
- Reusing a passed job in a pull request's run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: two new requirements, "Merge gate reuses a passed macOS job" and "Passed macOS jobs are recorded by the tree they tested". "Fast merge gate" says a merge group's gate doesn't run such a job again. "Merge gate verdict" says when a skipped macOS job passes the gate. "Quality checks before merge" says the quality checks also start when the macOS jobs were skipped for that reason.

## Impact

- **Workflows:** `ci.yml`: the `Changes` job's lookup and its `actions: read` permission, the two macOS jobs' conditions and their record steps, the `Merge gate` job's arguments, and the new test in `Linux script tests`.
- **Scripts:** `.github/scripts/merge-gate/find-gate-pass.sh`, new, with its test; `.github/scripts/merge-gate/merge-gate.sh` and its test.
- **Artifacts:** two one-line artifacts for each run of the gate whose macOS jobs pass, kept 7 days.
- **Unchanged:** `quality.yml`, `find-quality-pass.sh`, `release.yml`, `engine.yml`'s `recheck`, and the repository's settings: `Merge gate` stays the one required check. No macOS job or matrix entry is added.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `.github/scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
