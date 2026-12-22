# Design

## Context

- `ci.yml` runs for pull requests and merge groups. Its `Quality` job called `quality.yml` for a merge group once the engine check passed and the two macOS jobs passed or were skipped, and `Merge gate` (`merge-gate.sh`) required its result on `merge_group` and required it skipped otherwise.
- `quality.yml` also ran for every push to `main`, where its `lookup` job (`find-quality-pass.sh`) normally found the merge group's run and skipped the suite, and by hand. Its `report` job wrote to the `quality-failure` issue for a push to `main`, or when a hand-started run asked for it.
- `find-quality-pass.sh` counted two kinds of run as a pass: a successful `quality.yml` run, and a successful `ci.yml` run for a merge group, because that run's `Merge gate` passed only when its quality checks did.
- `release.yml` runs `find-quality-pass.sh --commit HEAD` in `validate`, and calls `quality.yml` (`workflow_call`) when it finds nothing. `package` needs that job to have passed or been skipped.
- `tests/runtime/run.sh` already retries a failed test once inside a job.
- `main`'s ruleset (read on 21 December 2026) requires one check, `Merge gate`, from GitHub Actions, and a merge queue with squash merges. Nothing in it names the quality checks.
- GitHub runs a scheduled workflow from the default branch's copy of the file, on that branch's latest commit. The schedule is in UTC, and a run may start late or be dropped under load.
- A workflow can't re-run its own run while the run is in progress. `workflow_run` starts another workflow, from the default branch's copy, when a named workflow's run completes, whatever event started that run, and again each time a re-run of it completes. `engine.yml`'s `recheck` job already re-runs jobs with the workflow's token and `actions: write`.

## Goals / Non-Goals

**Goals:**
- A merge waits for the merge gate and nothing else.
- A release is exactly as strict as before: no release without a passed `quality.yml` run that covers its commit.
- A night without code merges uses no Mac.
- One flaky test or lost runner doesn't open an issue; a real failure does, and says which commits it covers.
- No macOS job or matrix entry is added, and no repository setting changes.

**Non-Goals:**
- Keeping `main` green at every commit. It can now be red from a merge until its fix.
- Finding the pull request that broke the suite automatically (a bisect).
- Changing the suite, its groups, or how the app is packaged for it.

## Decisions

### D1. The merge gate has no quality job

`ci.yml`'s `Quality` job is removed, with its place in `Merge gate`'s `needs` and arguments. `merge-gate.sh` no longer knows a `quality` job: it isn't one of the jobs it requires, so a result given for it is refused like any unknown job's. Its `--event` stays, because a macOS job skipped for a passed run still counts only in a merge group.

`Merge gate` still reports for a merge group: `ci.yml` keeps `on: merge_group`, and the job keeps its name, its `always()` condition and its place as the last job. The ruleset requires that name and nothing else, so no setting changes.

A merge group whose macOS jobs are skipped (documentation-only, or already passed on its tree) now runs only Linux jobs. That is the remaining reason for `reuse-passed-gate-jobs`: a shorter queue.

### D2. Nightly, on `main`, at 07:00 UTC

`quality.yml` gains `schedule: "0 7 * * *"` and loses `push`. 07:00 UTC is 2am in New York in winter and 3am in summer; a comment in the workflow says the schedule is UTC and may start late. A scheduled run checks out `main`'s latest commit, which is what the lookup and the suite use.

The `lookup` job runs for `schedule` only. A hand-started run always runs the suite, as before: someone who starts one wants a run. A release does its own lookup before it calls the workflow.

`workflow_dispatch` and `workflow_call` stay. `workflow_call`'s `report_issue` input goes: `release.yml` never set it, and `ci.yml` was the other caller.

### D3. Only `quality.yml`'s runs count as a pass (the release gate)

`find-quality-pass.sh` lists successful `quality.yml` runs and nothing else. The `ci.yml` merge-group branch is deleted, not dated: a merge group's run after this change runs no suite, and a rule such as "merge-group runs before a given time count" would be a second definition of a pass to keep right forever.

What that costs: nothing for commits already on `main`. Each merge through the old queue also produced a `quality.yml` run for its push to `main`, which found the merge group's pass and succeeded; those runs still count, and they are true passes. Only a merge group's run with no push run after it stops counting, and the first nightly run or the release's own run covers that.

`gh run list --workflow quality.yml` doesn't list the runs `release.yml` makes by calling the workflow (those are `Release` runs), as before. A release that ran the suite itself leaves no record another release can reuse; the release commit it pushes changes `version.txt`, so the next night runs the suite on it anyway.

A successful `quality.yml` run is a true pass in each case: the suite's three jobs passed (possibly on a second attempt), or the nightly lookup found an earlier successful run on the same tree or across documentation-only commits. A cancelled or failed run isn't successful, and a lookup that fails runs the suite.

`release.yml` doesn't change. Its `validate` job calls the same script, so it stops counting merge-group runs with it; when no run covers the commit, it calls `quality.yml` and packages only if that passes.

### D4. One retry, by a `workflow_run` workflow

`retry-quality.yml` (Linux only) starts when a `Quality` run completes, and runs `gh run rerun <id> --failed` when the run's event is `schedule`, its attempt is 1 and its conclusion is `failure` or `timed_out`. The attempt check is what stops it: the second attempt's completion starts the workflow again, and the job is skipped.

- **Permissions.** The job has `actions: write` for the re-run, as `engine.yml`'s `recheck` has. It also has `contents: read` and `issues: write`, used only by the step that reports when the re-run can't be started (below). The workflow's own default is no permission. It runs `main`'s code only: `workflow_run` uses the default branch's file, and a scheduled run is always on `main`.
- **Reporting.** `quality.yml`'s `report` job runs in every attempt. In a scheduled run's first attempt it reports a pass and says nothing of a failure. `--failed` re-runs the failed jobs and the jobs that need them, so `report` runs again as attempt 2 and reports whatever the result is then.
- **If the re-run can't be started**, nothing else would report the night, so `retry-quality.yml` calls `report-quality.sh --result failure` itself, with the run's commit and URL, and fails.
- **Runs started by hand aren't retried**, and report as before (only with `report_issue`). Whoever starts one is watching it and can re-run it; retrying would make a deliberate check on a branch take up to an hour to say no.

Alternatives:
- **A retry loop inside each job.** It can't recover a job whose runner was lost or that timed out, and `run.sh` already retries each failed test.
- **A second scheduled run later in the night.** It runs whether or not the first failed, and when the first passed it only costs a lookup, but a failure would then be reported twice or need state to tell the two apart.
- **Retrying in the `report` job.** A run can't re-run itself while it is in progress.

### D5. The issue links the commits a failure covers

A failure now covers up to a day of merges. `report-quality.sh` asks for the newest successful `quality.yml` run on `main` (`gh run list --workflow quality.yml --branch main --status success --limit 1`) and adds one line to the issue's text: a link to GitHub's comparison from that run's commit to the failing one. It is one more API call, and the `report` job gets `actions: read` for it. The line is left out when the call fails, when there is no such run, or when it is on the same commit.

### D6. What goes with the old flow

- `ci.yml`: the `Quality` job, its comment about holding five runners, and the gate's `QUALITY` argument.
- `merge-gate.sh` and its test: the `quality` job, its two cases and their tests.
- `find-quality-pass.sh` and its test: the merge-group list, the sort that merged the two lists by time (`gh` lists one workflow's runs newest first), and the fake `gh`'s second list.
- `quality.yml`: the `push` trigger, the `merge_group` case of the lookup, the `workflow_call` input, and the report job's test for a push to `main`.
- `ci.yml`'s `Linux script tests` gains `report-quality.test.sh`: the script runs on Linux in both workflows that use it.

## Risks / Trade-offs

- **`main` can be red.** A commit that breaks the suite stays on `main` until someone fixes it, and blocks every release meanwhile. The release gate is the safeguard; the issue is the signal.
- **A failure names a range, not a pull request.** The issue links the range. A change likely to break the suite should run it on its branch first.
- **GitHub may delay or drop a scheduled run.** Then `main` isn't covered in the morning, and the release runs the suite itself: slower, not less safe.
- **A real failure costs two runs.** A failed night holds three Macs for up to an hour, not half an hour, before the issue opens.
- **The first release after this change** may find no passed run and run the suite itself, if the merge that lands this change has no `quality.yml` run on its tree yet.
- **Artifacts across attempts.** The second attempt's `report` job reads the `failures-<group>` artifacts; that it reads the re-run jobs' new ones is checked on the first real retry (task 5.2).
