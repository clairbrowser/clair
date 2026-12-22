# Tasks

## 1. The path map

- [x] 1.1 Add `.github/scripts/merge-gate/changed-areas.sh` and its test (design D2). Verify that the test covers each area's paths, paths in no area, a workflow, a quoted path, `--all`, and bad arguments, and that `shellcheck -S warning` passes.
- [x] 1.2 Check each area against what its job reads: the ClairUI project's references outside `native/`, the paths the script tests read outside their folders, and what the probe's tools source. Record what was added and what was left out in design D2.
- [x] 1.3 Add the test that every tracked top-level path is in an area or listed as in none (design D2). Verify that it fails for a new top-level folder and for a stale entry of the list.
- [x] 1.4 Delete `docs-only.sh` and its test. Verify with a search that nothing names them.

## 2. The verdict

- [x] 2.1 Rewrite `merge-gate.sh` around the table of jobs by event and area (design D3). Verify that `merge-gate.test.sh` covers, for each event: every job that always runs, each macOS job with its area changed and unchanged, a macOS job that ran where it shouldn't, a failed or silent `Changes` job, and bad input.

## 3. The workflow

- [x] 3.1 In `ci.yml`: the table in the header, `Changes` with the five outputs, no `ready_for_review` and no draft condition, each macOS job for `merge_group` and its area, `Linux script tests` by area, and the patch check for `pull_request` with `patch` (design D1, D4, D5).
- [x] 3.2 Rename the native job `ClairUI tests`; move the compiling of the runtime tests into `Script tests` as a step for `runtime_build`; remove the probe's build and `launch-clair.test.sh`; move the project format check to `Lint` (design D6).
- [x] 3.3 Pass the areas and the eight results to `merge-gate.sh` from `Merge gate`. Verify that `actionlint` passes, and that `Merge gate` keeps its name and `always()` condition.
- [x] 3.4 In `engine-update-status.sh`, return the pull request to draft when `Changes` didn't pass (design D4), with a test.

## 4. Specs and docs

- [x] 4.1 Update ADR 003, `docs/building.md`, `docs/testing.md`, `.github/scripts/README.md`, `scripts/README.md` and `CLAUDE.md`, and add `CLAUDE.md`'s "Testing policy". Verify with a search that nothing still describes documentation-only changes, the draft rule or the removed scripts.
- [x] 4.2 Sync the delta into `openspec/specs/build-pipeline/spec.md`. Verify that `openspec validate --all --strict` passes.

## 5. After the merge

- [ ] 5.1 Waits for this pull request's own run and merge group: verify that the pull request's run starts no macOS job, that its merge group runs every macOS job (it changes a workflow), and that `Merge gate` passes in both.
- [ ] 5.2 Waits for the first merge group that changes only Swift: verify that it runs `ClairUI tests` and no other macOS job.
- [ ] 5.3 Waits for the next engine update pull request: verify that the bot marking it ready starts no `ci.yml` run, and that its `Merge gate` still fails until the engine is published and `engine.yml` re-runs the engine check.
