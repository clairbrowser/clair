# CI scripts

Scripts for how the CI itself works: what the merge gate counts as a pass, which quality run covers a commit, and preparing and checking the runners. A script about the product, which a workflow merely runs, lives in [`scripts/`](../../scripts/): see "How to determine where a script should live" in [`scripts/README.md`](../../scripts/README.md).

Each script's test, `<name>.test.sh`, sits beside it and runs in the merge gate.

## `merge-gate/`

| Script            | Purpose                                                                                                   | Run by                     |
| ----------------- | --------------------------------------------------------------------------------------------------------- | -------------------------- |
| `docs-only.sh`    | Decides whether a change is documentation-only, so the merge gate can skip its macOS jobs.                | [`.github/workflows/ci.yml`](../workflows/ci.yml), [`.github/scripts/quality/find-quality-pass.sh`](quality/find-quality-pass.sh) |
| `find-gate-pass.sh` | Finds a run that already passed one of the merge gate's macOS jobs on a commit's file tree, so a merge group doesn't run it again. | [`.github/workflows/ci.yml`](../workflows/ci.yml) |
| `merge-gate.sh`   | The merge gate's verdict: passes only when every other job passed or was skipped on purpose.              | [`.github/workflows/ci.yml`](../workflows/ci.yml)                   |
| `run-tests.sh`    | Runs the script tests a few at a time, and prints each one's output whole when it finishes.               | [`.github/workflows/ci.yml`](../workflows/ci.yml)                   |

## `quality/`

| Script                    | Purpose                                                                                        | Run by                               |
| ------------------------- | ---------------------------------------------------------------------------------------------- | ------------------------------------ |
| `find-quality-pass.sh`    | Finds a passed quality run that covers a commit, so the nightly run and a release don't run the suite again on the same files. | [`.github/workflows/quality.yml`](../workflows/quality.yml), [`.github/workflows/release.yml`](../workflows/release.yml) |
| `runtime-test-group.sh`   | Prints the test classes of one group of the runtime suite; each group runs in its own job.     | [`.github/workflows/quality.yml`](../workflows/quality.yml)                        |
| `report-quality.sh`       | Opens, comments on or closes the `quality-failure` issue after a nightly quality run, with the commits since the last pass. | [`.github/workflows/quality.yml`](../workflows/quality.yml), [`.github/workflows/retry-quality.yml`](../workflows/retry-quality.yml) |

## `runner/`

| Script                | Purpose                                                                                                          | Run by                          |
| --------------------- | ---------------------------------------------------------------------------------------------------------------- | ------------------------------- |
| `select-xcode.sh`     | Selects Xcode 27 on a hosted runner and prints its path.                                                         | [`.github/workflows/ci.yml`](../workflows/ci.yml), [`.github/workflows/quality.yml`](../workflows/quality.yml), `prepare-runner.sh` |
| `prepare-runner.sh`   | Prepares a hosted runner for the patch check. Never run it on the self-hosted Mac: it deletes Xcode versions and simulators. | [`.github/workflows/ci.yml`](../workflows/ci.yml)       |
| `runner-check.sh`     | Checks the self-hosted Mac: its account, toolchain, engine workspace and free disk space. It only reads.         | [`.github/workflows/runner-check.yml`](../workflows/runner-check.yml)              |

## Top level

| Script                      | Purpose                                                                                              | Run by                       |
| --------------------------- | ---------------------------------------------------------------------------------------------------- | ---------------------------- |
| `engine-update-status.sh`   | Follows the patch check on the engine update pull request: marks it ready or draft, and keeps its status comment. | [`.github/workflows/engine-update-status.yml`](../workflows/engine-update-status.yml) |

## `crowdin/`

| Script              | Purpose                                                                                                   | Run by                                            |
| ------------------- | --------------------------------------------------------------------------------------------------------- | ------------------------------------------------- |
| `translation-pr.sh` | Keeps the one translation pull request in step with the latest Crowdin download: opens, rebuilds or closes it. | [`.github/workflows/crowdin.yml`](../workflows/crowdin.yml) |
