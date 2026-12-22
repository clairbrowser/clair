# Tasks

## 1. The patch-only mode

- [x] 1.1 Add `-c` to `build.sh` (design D1, D2): the stages it allows, no `-k`, the toolchains skipped, the `.clair_patch_only` mark, and the `patch` version printed before each series. Verify that `shellcheck -S warning build.sh` passes, that `./build.sh -c compile` and `./build.sh -c -k fetch` are refused before anything is fetched, and that `./build.sh -h` describes the option.
- [x] 1.2 Add `--no-compile` to `engine/steps/replace-icon-resources.sh` (design D3). Verify that `replace-icon-resources.test.sh` covers a run that copies the logos and leaves `Assets.car` and `app.icns`, and a missing destination with the option, and that it passes.
- [x] 1.3 Describe the mode in `docs/building.md`. Verify that the documented command is the one `ci.yml` runs.

## 2. The job

- [x] 2.1 Delete `.github/scripts/runner/prepare-runner.sh` (design D4), with its row in `.github/scripts/README.md` and `CLAUDE.md`'s line about it. Verify with a search that nothing names it.
- [x] 2.2 Move `Patch check` to `ubuntu-latest` in `ci.yml` (design D4), and update `ci.yml`'s header and the comment in `merge-gate.sh`. Verify that `actionlint` passes and that the job's `if` is unchanged.
- [x] 2.3 Add the four step tests to the Linux script tests' list (design D6). Verify that they pass in the pull request's run.
- [x] 2.4 Rename the two checks (design D7) in `ci.yml`, `docs/testing.md`, `docs/building.md`, ADR 003 and `CLAUDE.md`. Verify with a search that no script finds either job by its old name and that nothing still names `Linux script tests`.
- [x] 2.5 Update `docs/testing.md`, `docs/building.md` and ADR 003 for the move: where the check runs, what it leaves out and where that is still checked. Verify with a search that nothing still says a pull request can start a macOS job.
- [x] 2.6 Add the two diagrams (design D9). Verify each against its workflow's `needs` and `if`, and that GitHub renders them.

## 3. Proof

- [x] 3.0 Give the two hunks GNU patch rejected equal context on both sides (design D10), and say in `docs/building.md` to let quilt write the hunks. Verify that the edited `protocol_serializer.cc` section applies with no fuzz to that file.

- [x] 3.1 First push: verify that `Patch check` passes on `ubuntu-latest`, and read its disk figures, its `patch` version and its time.
- [x] 3.2 Second push, with one outermost context line of one Clair patch changed: verify that `Patch check` fails and names the patch on a `clair-patch-failed:` line.
- [x] 3.3 Set the timeout in `ci.yml`, in `engine-update-status.sh` and in its test from those runs (design D5), revert the break and remove the temporary step. Verify that `engine-update-status.test.sh` passes and that `Patch check` passes on the final state.
- [x] 3.4 Build the branch's engine. Verify that it updates in place and publishes, and read the Mac's `patch` version from its log.
- [x] 3.5 Compare the tree list from 3.1 with the engine build's `build/src` (design D8). Verify that only the toolchains, `Assets.car`, `app.icns` and the build's own files differ, and record the result in the pull request.

## 4. Specs

- [x] 4.1 Sync the delta into `openspec/specs/build-pipeline/spec.md`. Verify that `openspec validate --all --strict` passes.

## 5. After the merge

- [ ] 5.1 Waits for the next engine update pull request, after the merge: verify that its `Patch check` runs on Linux, and that the bot's comment and the draft state follow it.

## Workflow follow-up

- Archive the change in the same pull request, once 1 to 4 are done.
