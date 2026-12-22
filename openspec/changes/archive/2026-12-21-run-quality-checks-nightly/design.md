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
- A release is exactly as strict as before: it ships no commit the suite hasn't passed on.
- Whether the suite runs follows from the event alone: no run looks for an earlier one.
- One flaky test or lost runner doesn't open an issue; a real failure does, and says which commits it covers.
- No macOS job or matrix entry is added, and no repository setting changes.

**Non-Goals:**
- Keeping `main` green at every commit. It can now be red from a merge until its fix.
- Finding the pull request that broke the suite automatically (a bisect).
- Changing the suite, its groups, or how the app is packaged for it.

## Decisions

### D1. The merge gate has no quality job

`ci.yml`'s `Quality` job is removed, with its place in `Merge gate`'s `needs` and arguments. `merge-gate.sh` no longer knows a `quality` job: it isn't one of the jobs it requires, so a result given for it is refused like any unknown job's.

`Merge gate` still reports for a merge group: `ci.yml` keeps `on: merge_group`, and the job keeps its name, its `always()` condition and its place as the last job. The ruleset requires that name and nothing else, so no setting changes.

### D2. Nightly, on `main`, at 07:00 UTC

`quality.yml` gains `schedule: "0 7 * * *"` and loses `push`. 07:00 UTC is 2am in New York in winter and 3am in summer; a comment in the workflow says the schedule is UTC and may start late. A scheduled run checks out `main`'s latest commit, which is what the suite uses.

`workflow_dispatch` and `workflow_call` stay. `workflow_call`'s `report_issue` input goes: `release.yml` never set it, and `ci.yml` was the other caller.

### D3. No run is reused (the release gate)

`find-quality-pass.sh` is deleted, with its test, `quality.yml`'s `lookup` job and `release.yml`'s lookup step. It found a passed run on the same file tree, or across documentation-only commits, and let the nightly run and a release skip the suite. With it, whether the suite ran depended on the history of earlier runs, which nobody can read from a commit; without it, every nightly run and every release runs the suite.

- **`quality.yml`** has no `lookup` job: `Runtime Tests` needs nothing and has no condition, and `report` reads its result alone.
- **`release.yml`**'s `validate` job no longer looks for a passed run, and loses `actions: read`, which only that step used. Its `quality` job calls `quality.yml` whenever `validate` passed and the engine is there, and `package` needs it to have succeeded: skipped no longer counts.
- **`report-quality.sh`** still asks for the last run that passed on `main` (D5). That only adds a link to the issue's text; it decides nothing.

What that costs: a night with no merges holds three Macs for half an hour to learn nothing new, and every release waits half an hour for the suite, even on the commit the night passed on. Both run when hosted Macs are idle or when someone has decided to release, not while pull requests wait.

Alternatives:
- **Keep the lookup for releases only.** It saves half an hour on a release the morning after a pass, and keeps a second definition of "passed" (same tree, or a documentation-only step from one) to keep right forever.
- **Skip the night when `main` has no commit since the last night.** It reads only the checkout, but a scheduled run can start late or be dropped, so "since the last night" needs the last run's time, which is a lookup again.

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
- `find-quality-pass.sh` and its test, and their entries in `.github/scripts/README.md` and `ci.yml`'s `Linux script tests`.
- `quality.yml`: the `push` trigger, the `lookup` job, the `workflow_call` input, and the report job's test for a push to `main`.
- `release.yml`: the lookup step and its output.
- `ci.yml`'s `Linux script tests` gains `report-quality.test.sh`: the script runs on Linux in both workflows that use it.

## Risks / Trade-offs

- **`main` can be red.** A commit that breaks the suite stays on `main` until someone fixes it, and blocks every release meanwhile. The release gate is the safeguard; the issue is the signal.
- **A failure names a range, not a pull request.** The issue links the range. A change likely to break the suite should run it on its branch first.
- **GitHub may delay or drop a scheduled run.** Then a regression is found a night later, or by the release's own run: slower, not less safe.
- **A real failure costs two runs.** A failed night holds three Macs for up to an hour, not half an hour, before the issue opens.
- **Every release waits for the suite,** about half an hour, and a dry run does too.
- **Artifacts across attempts.** The second attempt's `report` job reads the `failures-<group>` artifacts; that it reads the re-run jobs' new ones is checked on the first real retry (task 5.2).
