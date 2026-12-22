# Proposal

## Why

Hosted Macs are the pipeline's scarce resource: at most five at once, slow to arrive by day, and soon a monthly budget of minutes on another provider. The merge gate used one or two of them for every push to every pull request, and again in the merge queue, to repeat work a pull request rarely needs before it is queued.

The gate was also hard to read. Whether a job ran depended on whether the change was "documentation-only", on whether the pull request was a draft, and on which branch it came from. The engine update pull request was checked twice on one commit, because marking it ready started the gate again.

The author asked for a pipeline in which every stage has one job, and whether a job runs can be read at a glance, from the event and the changed paths, not worked out from skips added one at a time for speed. The macOS jobs are meant to move to a second provider's runners, with a monthly budget of minutes and two machines at once, so they belong in the merge queue, where minutes follow merges and not pushes.

## What Changes

- **BREAKING (specified behavior):** a pull request's merge gate runs on Linux only. The native layer's build and tests, and the macOS script tests, no longer run for a pull request's pushes: they run in its merge group. The one macOS job a pull request can start is the patch check.
- **BREAKING (specified behavior):** a draft pull request runs the gate like any other, and marking a pull request ready for review starts no run. The engine update pull request is no exception any more, and is no longer checked twice on the commit the bot marks ready.
- One path map, `.github/scripts/merge-gate/changed-areas.sh`, replaces `docs-only.sh`. It names five areas (`native`, `patch`, `mac_scripts`, `linux_scripts`, `runtime_build`) and the paths each owns; a change to a workflow counts as every area. Paths in no area start no path-filtered job, and the map's test fails when a new top-level file or folder is in no area and isn't listed as deliberately in none.
- A merge group runs each macOS job whose area changed: `Native layer build and tests`, `Script tests`, and a new job, `Runtime compile`, which takes the build that kept the runtime suite compiling. The probe's build and its one script test are removed: the probe is a development tool, and nothing in the gate builds or tests it.
- The patch check runs for a pull request only, when it changes what the check applies (`patch`) and its engine isn't published.
- `Linux script tests` runs only when a script changed (`linux_scripts`).
- The check that `native/ClairUI.xcodeproj` is in Xcode's JSON format moves to `Lint`, on Linux.
- `merge-gate.sh` holds the table of which job runs for which event and area, and fails a job that was skipped where it should have run, or ran where it shouldn't have. `Merge gate` stays the one required check.
- `engine-update-status.sh` returns the engine update pull request to draft when the `Changes` job failed, since the patch check is then skipped without having checked anything.
- `CLAUDE.md` gains a "Testing policy" section: when not to add a test, the cheapest layer that proves a thing, what keeps tests fast and safe to run in parallel, and that an agent never starts `quality.yml`.

Out of scope, for later changes:
- Moving macOS jobs to another provider's runners, the runtime suite's runner guards, caching Sparkle, and splitting the unit tests across processes.
- Porting the patch check to Linux, and moving portable `*.test.sh` files to the Linux job.
- An approval lock on `quality.yml`.
- The self-hosted Mac's jobs, and `engine.yml`'s smoke test, which stays on a hosted Mac because it needs an unlocked login session.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Fast merge gate" says what a pull request's gate and a merge group's gate each run. "Draft pull requests run no merge gate" is replaced by "Drafts run the merge gate, and marking one ready starts no run". "Documentation-only changes use no Mac in the merge gate" is replaced by "Merge gate jobs run by changed area". "Patch check for engine changes" adds the `patch` area. "Verdict of the merge gate" says what the verdict accepts for each event. "Engine update pull request follows the patch check" adds the case of a skipped patch check that checked nothing.

## Impact

- **Workflows:** `ci.yml` only. `quality.yml`, `release.yml`, `engine.yml` and the runner labels are untouched by this change.
- **Scripts:** `.github/scripts/merge-gate/changed-areas.sh` (new) and `merge-gate.sh`, each with its test; `docs-only.sh` and its test are deleted; `.github/scripts/engine-update-status.sh` and its test.
- **Runners:** one macOS job is added, at the author's request, and `CLAUDE.md`'s rule against adding one now names the gate's macOS jobs, one per area. A merge group holds at most three hosted Macs, and only when it changes all three areas; a pull request holds at most one, for the patch check.
- **Repository settings:** none. `Merge gate` stays the one required check, with the same name.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `docs/testing.md`, `.github/scripts/README.md`, `scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
