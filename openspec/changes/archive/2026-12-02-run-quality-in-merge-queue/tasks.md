# Tasks

One pull request implements tasks 1.x to 4.x. Tasks 5.x are the owner's settings after it merges (design D7), and 6.x verify the merge queue once it is on.

## 1. Documentation-only changes

- [x] 1.1 Add `scripts/docs-only.sh` (design D4) and `scripts/docs-only.test.sh`, and make `scripts/find-quality-pass.sh` call it in place of its own copy of the rule. Verify that the test covers each documentation path, Markdown outside the root and outside the documentation folders, quoted paths, an empty list and a missing final newline, that `scripts/find-quality-pass.test.sh` still passes, and that `shellcheck -S warning` passes.
- [x] 1.2 Add the `Changes` job to `ci.yml` and skip `Script tests and lint` and `Native layer build and tests` when it says documentation-only, for `pull_request`, `merge_group` and `push` (design D4). Verify that `actionlint` passes, and that on this change's pull request, which isn't documentation-only, `Changes` outputs `false` and both macOS jobs run.

## 2. Lint on Linux and the gate job

- [x] 2.1 Move shellcheck, actionlint, `openspec validate`, the Changie check and the appcast check to a `Lint` job on `ubuntu-latest`, with shellcheck and actionlint pinned and checked against their SHA-256 (design D5). Verify that `Lint` passes on the pull request with the versions the macOS job used, and that `Script tests and lint` still runs every script test.
- [x] 2.2 Add `scripts/merge-gate.sh` with its test, and the `Merge gate` job that runs it with `always()` (design D6). Verify that the test covers every row of D6's table for each event, a job skipped after a failure, a failed or silent `Changes` job, and bad input; that `shellcheck -S warning` passes; and that `Merge gate` passes on the pull request.

## 3. Quality checks in the merge queue

- [x] 3.1 Add the `merge_group` trigger to `ci.yml`, run `Engine key` and `Engine check` on merge groups with the merge group's key and not `Patch check` (design D2), and add the `Quality` job that calls `quality.yml` on merge groups (design D1). Run `quality.yml`'s lookup on merge groups. Verify that `actionlint` passes, that on the pull request `Quality` is skipped and `Engine check` passes as before, and that `engine.yml`'s `recheck` and `scripts/engine-update-status.sh` still find the job names they read.
- [x] 3.2 Make `scripts/find-quality-pass.sh` also count successful `ci.yml` runs for merge groups, newest first with `quality.yml`'s runs (design D3). Verify that `scripts/find-quality-pass.test.sh` covers a merge group's run covering the merged commit and a documentation-only commit after it, a merge group on another tree, both kinds ordered together by time, the limit for both, and a failed listing of either.
- [x] 3.3 Add `quality.yml`'s concurrency group, cancelling only an older run started by hand on the same branch. Verify that `actionlint` passes, and that starting the quality checks twice on the branch cancels the first run.
- [x] 3.4 Make the `Quality` job wait for `Script tests and lint` and `Native layer build and tests`, and run only when each passed or was skipped (design D1). Verify that `actionlint` passes, that on the pull request `Quality` is skipped and `Merge gate` passes, and, with task 6.1, that the merge group's `Quality` job starts after the two macOS jobs finish.

## 4. Test groups, docs and the last checks

- [x] 4.1 Move `BookmarksTests` from runtime test group 3 to group 1 in `quality.yml`. Verify that the classes groups 1 and 2 name are exactly the classes group 3 skips.
- [x] 4.2 Update `docs/building.md`, `docs/releasing.md` and `CLAUDE.md` for the merge queue, the `Lint`, `Changes` and `Merge gate` jobs, documentation-only changes and the test groups.
- [x] 4.3 On the last push, verify that the merge gate passes, and that the quality checks started on the branch (`gh workflow run quality.yml --ref <branch>`) pass; compare the three groups' durations.

## 5. Owner: settings, after merging

- [x] 5.1 In `main`'s ruleset, require `Merge gate` (from GitHub Actions) and `CodeRabbit` instead of `Script tests and lint`, `Native layer build and tests`, `Engine check` and `CodeRabbit` (design D7, step 2). Verify that an open pull request updated from `main` shows `Merge gate` as required and can merge once it passes.
- [x] 5.2 Add the merge queue rule to the ruleset: squash, build concurrency 1, group size 1 to 5, every entry passing its required checks, status check timeout 90 minutes (design D7, step 3). Verify with `gh api repos/clairbrowser/clair/rulesets/<id>` that the rule is there and the bypass list still holds the deploy key and organization admins.

## 6. The merge queue's first entries

- [x] 6.1 Queue a pull request that changes code. Verify that its merge group runs `ci.yml` with the `Quality` job, that `Merge gate` and `CodeRabbit` report on the merge group's commit, that the queue merges it, and that the quality run for the push to `main` finds the merge group's run and skips the suite. If `CodeRabbit` never reports there, remove it from the required checks.
- [x] 6.2 Queue a documentation-only pull request. Verify that its merge group runs no macOS job and merges.

## Workflow follow-up

- One docs-only pull request ticks the tasks the last checks verified, syncs the delta spec and archives this change.
- Once `Merge gate` is the required check, a later change may rename `Script tests and lint` to `Script tests`.
