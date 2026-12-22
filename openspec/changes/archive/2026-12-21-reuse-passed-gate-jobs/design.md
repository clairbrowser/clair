# Design

## Context

- `ci.yml` runs for pull requests and for merge groups. Its `Changes` job (Linux) decides whether the change is documentation-only; the macOS jobs `Script tests` and `Native layer build and tests` need it and run unless it says so. `Quality` needs the engine check and both macOS jobs, and runs when each of those two passed or was skipped (run-quality-in-merge-queue D1). `Merge gate` runs `merge-gate.sh`, which accepts a skipped macOS job only when `Changes` passed and said documentation-only.
- The quality checks skip the suite when `find-quality-pass.sh` finds a passed run on a commit with the same file tree. It lists successful runs and compares the tree of each run's `head_sha`.
- A `pull_request` run checks out `GITHUB_SHA`, GitHub's test merge of the branch head into the base as it was when the event fired. The API reports the run's `head_sha` as the branch head, and nothing in it names the base or the merge: both runs measured below have an empty `pull_requests` list.
- A merge group's commit is the squash of the pull request onto the group's base (`main`, or the entry ahead of it). A merge group's run checks out exactly that commit, and its `head_sha` is that commit.
- Measured: merge group run 50741742996 held 2 macOS runners for 16 minutes before `Quality` started. The pull request's run 50739851334 had passed both jobs on head `64186d7`, whose tree `626a267` is also the tree of the merge group's commit `203482c`.
- GitHub's API lists a repository's artifacts by exact name (`GET /repos/{owner}/{repo}/actions/artifacts?name=`), each with the id of the run that uploaded it, that run's repository and its head repository. It needs `actions: read`.
- Caches can't carry this: one saved by a pull request's run is scoped to that pull request's ref, and a merge group's run can't read it.

## Goals / Non-Goals

**Goals:**
- A merge group whose tree already passed the two macOS jobs doesn't run them again, and its suite starts at once.
- `main` keeps what it is guaranteed today: every code commit that lands has a tree on which both jobs passed, under the `ci.yml` in that tree.
- Any doubt (no record, a failed lookup, a run that isn't what it should be) runs the job.
- One merge still never holds more than 3 macOS runners at once, and no macOS job is added.

**Non-Goals:**
- Reusing anything in a pull request's own run.
- Skipping the Linux jobs or the engine check, which read state outside the tree (the published engine) or take a minute.
- Changing the quality checks' own reuse (`find-quality-pass.sh`).

## Approaches

How a merge group learns that its tree passed a job:

- **A. The job records the tree it tested; the merge group looks the record up by tree (chosen).** The proof is made where the fact is known. It needs no reasoning about bases, and it also serves a merge group that is queued again.
- **B. List `ci.yml`'s pull request runs and compare each `head_sha`'s tree with the merge group's, as `find-quality-pass.sh` does.** That script's runs test the commit they name; a pull request's run doesn't. D1 shows two ways the head's tree can equal the merge group's while the run tested something else, and the API doesn't say what the run's base was, so the missing fact can't be checked afterwards.
- **C. B, plus a check that the merge group's base is an ancestor of the branch head.** This closes the moved-base case (every earlier `main` is then inside the head, so the test merge was the head itself) but not a pull request whose base branch was changed after its run, and it needs the pull request's number and history. More code than A, for a weaker proof.

`find-quality-pass.sh`'s shape is kept (same options, same exit codes, the same `case` on its status in the workflow, the same kind of test with a fake `gh`), but not its code: it finds runs by workflow and conclusion and compares head trees, and neither step is sound here.

## Decisions

### D1. What proves the merge group's tree was tested (correctness point 1)

"A passed pull request run on head H, and H's tree equals the merge group's" is not a proof. The run tested `merge(H, B)`, with B the base when the run started, and two cases break it:

- **A base that moved and moved back.** `main` is at M1 when the run starts and the branch was cut from M0, so the run tests H plus M1's change. M2 then reverts M1. At queueing, the squash of H onto M2 has H's tree, which no run tested.
- **A base branch that was changed.** The run tested H merged into another branch, ahead of H; the pull request is then pointed at `main`, which H already holds. Changing the base starts no run (`ci.yml` doesn't run on `edited`), so the old run still stands on H, and the squash onto `main` has H's tree.

So the job itself says what it tested. Each macOS job, right after checking out, takes `git rev-parse HEAD^{tree}` and, as its last step, uploads an artifact named `gate-pass-<scripts|native>-<tree>`. The merge group's `Changes` job computes its own commit's tree and looks for that name. Equal names mean the job ran on exactly the files the merge group holds, whatever the bases were:

- The branch was rebased onto `main` and `main` hasn't moved (the usual path, CLAUDE.md's "rebase, push, queue"): the test merge is H itself, the squash onto `main` has H's tree, and the names match. This is the measured case.
- The branch is behind, and `main` hasn't moved since the run: the test merge and the squash merge the same two commits. The names match if GitHub's two merges give the same tree, and if they don't the jobs run.
- `main` moved after the run with a change to files: the merge group's tree is new, nothing matches, and the jobs run as today. A documentation-only commit on `main` also changes the tree, so the jobs run then too; the lookup matches whole trees and doesn't walk back through documentation as `find-quality-pass.sh` does, which keeps the proof to one comparison.
- Either case above: the record names H plus the other base's changes, not H's tree, so nothing matches.
- A merge group whose base is the entry ahead of it: its tree holds that entry's changes, so only a run on that same combination matches.

The tree also holds `ci.yml`, the gate's scripts and every pinned action reference, so a match means the same workflow definition ran. What the tree doesn't hold is the runner image, Xcode's point release and Homebrew's packages. The record is kept 7 days, and a match also needs `main` not to have changed in that time, so in practice it is minutes old; the quality checks' reuse has the same exposure with no time limit.

### D2. What counts as a pass (correctness point 2)

An artifact is only a name, and any workflow can upload one, so `find-gate-pass.sh` reads the run each record names and counts it only when all of these hold:

- the run's `path` is `.github/workflows/ci.yml`;
- its event is `pull_request` or `merge_group`;
- its head repository is this repository (checked on the record and again on the run), so a fork's pull request never counts;
- the job named `Script tests` (or `Native layer build and tests`) has the conclusion `success` among the run's jobs with `filter=latest`, and exactly one job has that name.

The run's own conclusion is not read. A run cancelled by a later push after one job passed still proves that job; a draft's or a documentation-only run is successful and proves nothing, and leaves no record because its jobs never ran. With `filter=latest`, a job that passed and then failed when the run was started again doesn't count, and one that failed and then passed does, as a pull request that is re-run until green passes today.

The upload is the job's last step, so a record exists only when every step passed. It has `continue-on-error`: a failed upload costs a repeated job later, not this job's pass.

**Can a pull request that edits `ci.yml` or the gate's scripts use this to skip checks?**

- *Its own merge group.* The record must name the merge group's tree, and that tree holds the pull request's `ci.yml` and scripts. So the only run that can cover it is one that ran the same edited workflow on the same files, which is what the merge group would run again. A pull request that empties its own jobs passes its merge group today too; review is what stops that, and it still is.
- *Forks.* Excluded, twice.
- *A forged record for someone else's tree.* Someone with write access could push a branch whose `ci.yml` uploads a record for a tree its job never tested. This is accepted. Such a person can already land an emptied gate through a pull request of their own, approved with one comment; the forgery needs a deliberate, visible run in this repository; and the suite, lint, the Linux script tests and the engine check still run on the merge group itself. Binding the record more tightly would need a secret that pull request runs can't hold.

### D3. A lookup that fails (correctness point 3)

`find-gate-pass.sh` exits 0 with the run's URL, 1 when no run counts, and 2 on bad input or when any `gh` call fails, as `find-quality-pass.sh` does. The `Changes` job's step sets `scripts=true` or `native=true` only on 0; on 2 it prints a warning and sets `false`. The macOS jobs' conditions test `!= 'true'`, so an empty output (the step didn't run, or `Changes` failed) also runs them. A run id that isn't a number is refused, not skipped. The step runs only for a merge group that isn't documentation-only.

### D4. The verdict (correctness point 4)

`merge-gate.sh` takes two more required options, `--scripts-passed` and `--native-passed`, the `Changes` job's outputs. A skipped macOS job passes the gate only when `Changes` succeeded and either `--docs-only` is `true`, or the event is `merge_group` and that job's own option is `true`. So:

| `Changes` | Event | Said | A skipped `scripts` |
|---|---|---|---|
| success | any | documentation-only | passes |
| success | `merge_group` | `--scripts-passed true` | passes |
| success | `merge_group` | only `--native-passed true`, `false`, or nothing | fails |
| success | `pull_request` | `--scripts-passed true` | fails |
| not success | any | anything | fails |

A job that ran must still have passed, whatever the lookup said. `Quality`'s condition is unchanged: it already runs when each macOS job's result is `success` or `skipped`, and leaves it to `Merge gate` to say whether a skip was allowed. A job skipped for no good reason therefore still lets the suite run, as today, and the gate then fails.

### D5. Runners (correctness point 5)

A skipped job holds no runner. With both skipped, `Quality` starts once `Changes` and the engine check finish, about a minute in, and the merge group holds the suite's 3 runners and nothing else. With one skipped, it holds 1 and then 3. `Quality` still needs both jobs, so it never runs beside one of them. No macOS job or matrix entry is added; the lookup runs inside `Changes`, on Linux, and adds a few API calls.

### D6. Where the lookup lives

In `Changes`, not a job of its own: that job already decides which macOS jobs run, both macOS jobs already need it, and `merge-gate.sh` already trusts its outputs only when it passed. It gains `actions: read`. The record's name is built in one place, `find-gate-pass.sh --name`, which the macOS jobs call, so the uploader and the lookup can't drift apart; the job names it matches are noted beside each job in `ci.yml`.

## Risks / Trade-offs

- [The `merge_group` path can't run before this merges] → The script and the verdict are tested against a fake `gh`, the queries were run read-only against the two measured runs, and the first merge group after this lands is the check (task 4.1). That merge group's own pull request ran this `ci.yml`, so it is also the first that can skip.
- [A flaky test that passed once is not run a second time] → True, and intended: the same files passed. The queue's second run was never a deliberate flake detector.
- [Hosted runner drift between the record and its use] → D1: at most 7 days, in practice minutes.
- [GitHub's artifact listing lags behind the upload] → The lookup finds nothing and the jobs run.
- [Two small artifacts for each run] → One line each, deleted after 7 days.

## Migration

None. A pull request whose branch predates this change runs its own `ci.yml`, without records, and its merge group runs both jobs until it is rebased. To roll back, revert the pull request: records already uploaded are ignored and expire.
