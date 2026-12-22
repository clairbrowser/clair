# Proposal

## Why

The runtime suite runs in `main`'s merge queue, so every code change waits for it: three hosted Macs for about half an hour, on top of the merge gate. 12 of the queue's last 18 failures were runtime tests, each costing about 50 minutes, and merges go one at a time, about two an hour. That is too slow for the days when many changes have to land.

What the suite protects is what users get, and a release already refuses a commit the suite hasn't passed on. So the suite can leave the queue without a release getting any less safe. The author agreed to this change of specified behavior.

The pipeline also decided what to skip by looking for earlier runs on the same file tree (`find-quality-pass.sh`). Nobody could tell from a commit whether the suite would run, so that goes too: whether it runs follows from the event alone.

## What Changes

- **BREAKING (specified behavior):** a merge group runs the merge gate only. `ci.yml` no longer calls `quality.yml`, and `merge-gate.sh` no longer takes a quality result. `main` can now hold a commit that fails the runtime suite.
- `quality.yml` runs on a schedule, `0 7 * * *` UTC, on `main`'s latest commit, and still by hand on any branch and when `release.yml` calls it. It no longer runs for a push to `main`.
- **BREAKING (specified behavior):** no run of the quality checks is reused. `find-quality-pass.sh` and its test are deleted, with `quality.yml`'s `lookup` job and `release.yml`'s lookup step. The nightly run always runs the suite, and so does a release, on the commit it ships.
- A nightly run whose first attempt fails has its failed jobs re-run once, by a new Linux-only workflow, `retry-quality.yml`. The `quality-failure` issue hears of a failure only from the second attempt, and now links the commits merged since the last run that passed on `main`.
- The release is gated as before, by its own run: it calls `quality.yml` on its commit and packages only if that passes.

Out of scope:
- What the suite tests, its three groups, packaging and `verify-app.sh`.
- The merge gate's own jobs, and when each runs (`gate-by-event-and-changed-area`).
- Running the suite for some pull requests by label or by path.
- `main`'s ruleset and the merge queue's settings.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Quality checks before merge" is replaced by "Quality checks run nightly" and a new requirement, "A failed nightly run retries once, then reports". "Quality checks reuse a passed run" is removed. "Merge gate verdict" is replaced by "Verdict of the merge gate", without its scenario about quality checks. "Releases need passing quality checks" says the release runs the suite itself, every time. "Fast merge gate" and "Quality runs started by hand on a branch" lose what they said about quality checks in the merge queue and on pushes.

## Impact

- **Workflows:** `ci.yml` (the `Quality` job and the gate's use of it removed), `quality.yml` (triggers, the `lookup` job and the unused `workflow_call` input removed, report conditions), `retry-quality.yml` (new), `release.yml` (the lookup step removed; `package` needs the `quality` job to have passed).
- **Scripts:** `.github/scripts/merge-gate/merge-gate.sh` and `.github/scripts/quality/report-quality.sh`, each with its test; `.github/scripts/quality/find-quality-pass.sh` and its test are deleted.
- **Runners:** no macOS job or matrix entry is added. A merge group holds only the gate's macOS runners. The nightly run holds three for about half an hour, at most twice, and so does each release.
- **Repository settings:** none. `Merge gate` stays the one required check.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `docs/releasing.md`, `docs/testing.md`, `.github/scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
