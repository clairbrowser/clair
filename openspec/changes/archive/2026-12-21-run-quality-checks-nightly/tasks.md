# Tasks

## 1. The merge gate

- [x] 1.1 Remove the `quality` job from `merge-gate.sh` and its test (design D1). Verify that `merge-gate.test.sh` passes, that it still covers a merge group and a pull request for each remaining job, and that `shellcheck -S warning` passes.
- [x] 1.2 In `ci.yml`, remove the `Quality` job, its entry in `Merge gate`'s `needs` and the `quality=` argument, and bring the comments in line. Verify that the file parses, that `Merge gate` keeps its name and `always()` condition, and that `main`'s ruleset requires only `Merge gate` (read with `gh api repos/clairbrowser/clair/rulesets/26575506`).

## 2. What counts as a passed run

- [x] 2.1 Rewrite `find-quality-pass.sh` to find a successful `quality.yml` run on exactly a commit (design D3). Verify that `find-quality-pass.test.sh` passes, and that it covers a run on the commit, none, a run on another commit, a failed `gh` and bad input.
- [x] 2.2 In `release.yml`, pass the release's commit to the script, run the suite unless it found a pass, and have `package` accept a skipped `quality` job only then. Verify that the file parses.

## 3. The nightly run

- [x] 3.1 In `quality.yml`: the `schedule` trigger with its comment, no `push` trigger, no `workflow_call` input, no `lookup` job, and the report job for `schedule` or `report_issue` (design D2, D3). Verify that the file parses.
- [x] 3.2 Add `retry-quality.yml`, and the first-attempt case in `quality.yml`'s report step (design D4). Verify that both files parse.
- [x] 3.3 Add the commits since the last passed run to `report-quality.sh` (design D5), with `actions: read` on the report job. Verify that `report-quality.test.sh` covers the link, each case that leaves it out, and a failed lookup that still reports; and that `shellcheck -S warning` passes.
- [x] 3.4 Add `report-quality.test.sh` to `ci.yml`'s `Linux script tests`.
- [x] 3.5 Verify that `actionlint` passes on the four workflows.

## 4. Specs and docs

- [x] 4.1 Update ADR 003, `docs/building.md`, `docs/releasing.md`, `docs/testing.md`, `.github/scripts/README.md` and `CLAUDE.md`. Verify with a search that no doc or spec still says a merge group or a push to `main` runs the quality checks, or that a run on another commit counts for a release.
- [x] 4.2 Sync the delta into `openspec/specs/build-pipeline/spec.md`. Verify that `openspec validate --all --strict` passes.

## 5. After the merge

- [ ] 5.1 Waits for this change's own merge group: verify that it runs no `Quality` job, that `Merge gate` passes, and that no `quality.yml` run starts for the push to `main`.
- [ ] 5.2 Waits for the first night after the merge: verify that a `schedule` run of `quality.yml` starts at about 07:00 UTC on `main`'s latest commit and runs the suite, and that the next night with nothing merged runs it again.
- [ ] 5.3 Waits for the first nightly run that fails: verify that `Retry quality` starts, that attempt 2 re-runs only the failed groups and the report job, that the first attempt opened no issue, and that a second failure opens the issue with the failing tests of the re-run groups and the link to the commits since the last pass. If `workflow_run` didn't start, or the re-run was refused, read `Retry quality`'s log: the issue should then have been opened by its last step.
- [ ] 5.4 Waits for the first release after the merge: verify that `validate` finds the nightly run when `main` hasn't moved since, and that `quality` runs the suite when it has.
