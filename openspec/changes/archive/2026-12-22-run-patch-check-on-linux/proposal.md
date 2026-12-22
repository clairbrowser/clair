# Proposal

## Why

The patch check is the only macOS job a pull request's push can start, and it runs on GitHub's `xcode-27` runners, the scarce pool: by day it waits a long time, and GitHub cancels it when no runner takes it. It runs for about 20 minutes on every push to a pull request that changes the engine key before that key's engine is published, mostly the engine update bot's, whose draft state follows its result.

The check is an early warning, not the gate: `engine.yml` applies the same patches on the self-hosted Mac, and nothing merges without its engine. Everything the check proves about the patches can be shown on Linux. `gate-by-event-and-changed-area` left this move out of scope, for a later change.

## What Changes

- The patch check runs on `ubuntu-latest`, with the same condition: a pull request that changes the `patch` area and whose engine isn't published. A pull request's pushes then start no macOS job at all.
- `build.sh` gains `-c`, the patch-only mode for any host: it allows only `fetch` and `prepare`, and leaves out what needs a Mac. Without `-c`, `build.sh` does what it did.
- **BREAKING (specified behavior):** the patch check no longer compiles the app icon (`actool`, `iconutil`) and no longer downloads, verifies and unpacks the macOS toolchains (LLVM, Node.js, Rust, Crubit). It still checks that every logo destination exists and copies the logos. The engine build runs both steps, and the macOS script tests compile the real icon set.
- The tests of the steps the check runs (`patch-no-fuzz.sh`, `apply-overlay.sh`, `install-native-contract.sh`, `filter-domain-substitution.sh`) also run in the Linux script tests, since those steps now run on Linux with GNU tools.
- The checks `Linux script tests` and `Script tests` are renamed `Script tests (Linux)` and `Script tests (macOS)`: the two are divided by where their scripts run, and only one said so.
- `.github/scripts/runner/prepare-runner.sh`, which prepared the hosted Mac, is deleted: the Linux runner needs only two Python packages.
- Two hunks in Clair's series are rewritten with equal context on both sides, which GNU patch needs with no fuzz and Apple's patch doesn't. What they change stays the same.
- `docs/testing.md` and `docs/releasing.md` each gain a diagram of their workflow: the jobs, and the condition that skips each.

Out of scope:
- Running the toolchain step on Linux. `engine/retrieve_and_unpack_resource.py` picks its downloads by host architecture, and changing it would compile this change's engine from scratch.
- Installing another `patch` on the self-hosted Mac.
- Moving any other macOS job or script test to Linux.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Fast merge gate" says a pull request's gate runs on Linux only, with no exception. "Patch check for engine changes" says the check runs on a Linux runner. A new requirement, "Patch check leaves the Mac's steps to the engine build", says what it no longer does.

## Impact

- **Workflows:** `ci.yml` only: the patch check's runner, steps and timeout, the two names, and the Linux script tests' list.
- **Scripts:** `build.sh`, `engine/steps/replace-icon-resources.sh` and its test, `.github/scripts/runner/prepare-runner.sh` (deleted), the timeout in `.github/scripts/engine-update-status.sh` and its test.
- **Engine key:** changes, because `build.sh`, a file in `engine/steps/` and two patches are engine inputs. The engine updates in place: `engine/retrieve_and_unpack_resource.py` and `engine/downloads*.ini` are untouched, so the base key stays.
- **Runners:** one hosted Mac fewer. No pull request push holds a Mac, and the merge gate still holds two at most, in the merge queue.
- **Repository settings:** none. `Merge gate` stays the one required check, with the same name.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `docs/testing.md`, `docs/releasing.md`, `.github/scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
