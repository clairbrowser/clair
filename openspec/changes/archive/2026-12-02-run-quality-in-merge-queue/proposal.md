# Proposal

## Why

The quality checks (`quality.yml`) run after a merge, and only `main`'s run reports a failure. In practice they are already the gate before a merge: a pull request that touches the runtime suite's views runs them on its branch by hand first, and those hand-started runs use more macOS minutes than the runs on `main`. 47 of 77 pushes to `main` skipped the suite because a branch run already covered them (`scripts/find-quality-pass.sh`), which only works when the branch was up to date when it merged. Nobody should have to start a run and wait on it, and a branch that was behind still runs the suite again after the merge.

The organization can run at most 5 hosted macOS jobs at once, sometimes fewer. The merge gate (`ci.yml`) uses 2 and the quality checks 3. 100 of 308 merge gate macOS jobs ran on documentation branches (OpenSpec proposals and archives), which need neither the native build nor the script tests, and the gate's lint steps hold a Mac only because they share a job with the script tests.

The three runtime test groups take 20 to 26 minutes each. Group 1 is usually the shortest and group 3, which takes every class the others don't name, has grown with each new class.

## What Changes

- `ci.yml` also runs for each merge group in `main`'s merge queue, and in the merge queue it calls `quality.yml` on the merge group's commit. A pull request needs only the fast checks; queuing it runs those and the quality checks on the exact tree that will land, and it merges only if they pass. `quality.yml` keeps its hand-started runs for early signal on a branch.
- A merge group's passed `ci.yml` run counts as a quality pass for its tree: `find-quality-pass.sh` lists those runs as well as `quality.yml`'s. The run for the push to `main` finds it and skips the suite, and so does a release of that commit. The push run stays as the safety net while the queue isn't required yet, and for commits that reach `main` without it, such as release commits.
- A merge group's quality checks look for a passed run first, as a push to `main` does: a documentation-only merge group, or one whose tree already passed on its branch, skips the suite.
- The engine check also runs on merge groups, on the merge group's own engine key: two pull requests that each change the engine can need an engine neither of them built. The patch check doesn't run in the queue.
- A new `Changes` job (Linux) decides whether a change is documentation-only (`openspec/`, `docs/`, `.changes/` and Markdown files at the repository root), from one shared script, `scripts/docs-only.sh`, which `find-quality-pass.sh` also uses. The macOS jobs (`Script tests and lint`, `Native layer build and tests`) are skipped for such a change, for pull requests, merge groups and pushes.
- shellcheck, actionlint, `openspec validate`, the Changie fragment check and the appcast check move to a new `Lint` job on `ubuntu-latest`, with shellcheck and actionlint pinned. They still run for documentation-only changes.
- A new `Merge gate` job runs after every other job, whatever their results, and passes only when each passed or was skipped for the intended reason (`scripts/merge-gate.sh`). It becomes the one required status check.
- A newer hand-started quality run on a branch cancels the older one. Runs on `main`, in the merge queue and in a release are never cancelled that way.
- `BookmarksTests` moves from runtime test group 3 to group 1.

Out of scope:
- The repository's settings. This change prepares the workflows; the owner then requires the merge queue and the `Merge gate` check in `main`'s ruleset (design D7).
- Removing the quality run on each push to `main` (design D3).
- Renaming `Script tests and lint`, which keeps its name while the ruleset requires it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Fast merge gate" covers merge groups and lists every check the gate runs. "Quality checks after merge" becomes "Quality checks before merge": they run in the merge queue and block the merge. "Quality checks reuse a passed run" counts a merge group's pass and applies to the merge queue. New requirements cover the `Merge gate` job's verdict, documentation-only changes, hand-started runs cancelling older ones on the same branch, and the engine check in the merge queue.

## Impact

- **Workflows:** `ci.yml` (the `merge_group` trigger, `Changes`, `Lint`, `Quality` and `Merge gate` jobs, the engine jobs on merge groups, the macOS jobs skipped for documentation) and `quality.yml` (its lookup on merge groups, concurrency, test groups).
- **Scripts:** `scripts/docs-only.sh` and `scripts/merge-gate.sh`, new, each with a test; `scripts/find-quality-pass.sh` and its test.
- **Unchanged readers:** `engine.yml`'s `recheck` still finds the job named `Engine check`, and `scripts/engine-update-status.sh` still reads `Engine key` and `Patch check` from pull request runs. `release.yml` still calls `quality.yml` and `find-quality-pass.sh`.
- **Repository settings (owner):** `main`'s ruleset gains the merge queue rule (squash, one entry built at a time) and requires `Merge gate` instead of the three job names it requires today.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, `docs/building.md`, `docs/releasing.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
