# Tasks

## 1. The lookup

- [x] 1.1 Add `.github/scripts/merge-gate/find-gate-pass.sh` (design D1 to D3) with `find-gate-pass.test.sh`. Verify that the test covers the record's name for each job and commit, a pull request's and a merge group's run, each conclusion of the job, a run without the job, the job's pass in a run that failed elsewhere, another workflow, other events, a fork (on the record and on the run), the newest run winning, a failed `gh` call of each kind, and bad input; and that `shellcheck -S warning` passes.
- [x] 1.2 Run the script's queries read-only against the measured runs. Verified: `find-gate-pass.sh --job native` on this checkout exits 1 (no record exists yet), and the run and job queries print `.github/workflows/ci.yml pull_request 1434748929 1434748929 <url>` and `success` for run 50739851334.

## 2. The verdict

- [x] 2.1 Add `--scripts-passed` and `--native-passed` to `merge-gate.sh` (design D4). Verify that `merge-gate.test.sh` covers every row of D4's table, each job judged by itself, a job that ran and failed although covered, a merge group whose quality checks were skipped, and missing or unknown values.

## 3. The workflow

- [x] 3.1 In `ci.yml`: the `Changes` job's lookup step, outputs and `actions: read`; each macOS job's condition, its record's name after the checkout and the upload as its last step; the `Merge gate` job's two new arguments; and `find-gate-pass.test.sh` in `Linux script tests` (design D3, D5, D6). Verify that the file parses and that `actionlint` passes (in the pull request's `Lint` job: it isn't installed on the development machine).
- [x] 3.2 Update ADR 003, `docs/building.md`, `.github/scripts/README.md` and `CLAUDE.md`. Verify that `openspec validate --all --strict` passes.

## 4. After the merge

- [ ] 4.1 Waits for this change's own merge group, the first that can skip: verify that `Changes` reports both jobs as passed with the pull request run's URL, that `Script tests` and `Native layer build and tests` are skipped, that `Quality` starts within about 2 minutes of the merge group, and that `Merge gate` passes. If the jobs ran instead, read the `Changes` job's log: a tree that differs from the pull request run's record means the branch wasn't up to date when it was queued.
