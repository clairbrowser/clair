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
- A release of the commit the night tested needs no hosted Mac by day, when they are hardest to get.
- Whether the suite runs can be said in one line for each event, with no skips layered on each other.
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

### D3. A release counts a run on exactly its commit

`find-quality-pass.sh` found a passed run on a commit with the same file tree, walked back through documentation-only commits, and counted a merge group's `ci.yml` run. It is rewritten to one rule: a successful `quality.yml` run on exactly the given commit, asked for with `gh run list --workflow quality.yml --commit <sha> --status success`. It takes a full hash, checks that the run it is given is on that commit, and exits 1 when there is none and 2 when `gh` fails.

- **`release.yml`**'s `validate` job calls it with the release's commit. Its `quality` job calls `quality.yml` unless a pass was found, so a failed lookup runs the suite. `package` needs that job to have succeeded, or to have been skipped with a pass found: a skip for any other reason no longer counts.
- **`quality.yml`** has no `lookup` job: `Runtime Tests` needs nothing and has no condition, and `report` reads its result alone. The nightly run always runs the suite.
- **`report-quality.sh`** still asks for the last run that passed on `main` (D5). That only adds a link to the issue's text; it decides nothing.

Why the release keeps a lookup: the night is when hosted Macs are easiest to get, so the nightly run is the one most likely to finish, and a release the morning after then needs none. Why the night has none: skipping a night on which nothing merged would save three idle Macs for half an hour, and cost a second rule.

A successful `quality.yml` run is a true pass: the suite's three jobs passed, possibly on a second attempt. `gh run list --workflow quality.yml` doesn't list the runs `release.yml` makes by calling the workflow (those are `Release` runs), so a release that ran the suite leaves nothing a later release can count; the release commit it pushes is a new commit anyway.

Alternatives:
- **The old matching, by file tree and across documentation-only commits.** It found more passes, and was two more rules, each with its own failure modes, behind a check nobody watches until a release.
- **No lookup at all.** Every release would wait for three hosted Macs by day.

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
- `find-quality-pass.sh` and its test: the merge-group list, the file-tree matching, the walk through documentation-only commits, `--limit`, and the fake `gh`'s lists of runs and trees.
- `quality.yml`: the `push` trigger, the `lookup` job, the `workflow_call` input, and the report job's test for a push to `main`.
- `ci.yml`'s `Linux script tests` gains `report-quality.test.sh`, and loses `find-quality-pass.test.sh`: only `release.yml` runs that script now, on a Mac, so the macOS script tests cover it.

## Risks / Trade-offs

- **`main` can be red.** A commit that breaks the suite stays on `main` until someone fixes it, and blocks every release meanwhile. The release gate is the safeguard; the issue is the signal.
- **A failure names a range, not a pull request.** The issue links the range. A change likely to break the suite should run it on its branch first.
- **GitHub may delay or drop a scheduled run.** Then `main` isn't covered in the morning, and the release runs the suite itself: slower, not less safe.
- **A real failure costs two runs.** A failed night holds three Macs for up to an hour, not half an hour, before the issue opens.
- **A release after a day's merges runs the suite itself,** by day, when a hosted Mac may not come: GitHub cancels a job no runner took after about half an hour, and the release fails before packaging. Releasing the commit the night tested avoids it.
- **A documentation-only merge after the night's run** is a new commit, so a release of it runs the suite, where the old lookup would have found the night's run.
- **Artifacts across attempts.** The second attempt's `report` job reads the `failures-<group>` artifacts; that it reads the re-run jobs' new ones is checked on the first real retry (task 5.2).
