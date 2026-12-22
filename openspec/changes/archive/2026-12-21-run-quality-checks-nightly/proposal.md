# Proposal

## Why

The runtime suite runs in `main`'s merge queue, so every code change waits for it: three hosted Macs for about half an hour, on top of the merge gate. 12 of the queue's last 18 failures were runtime tests, each costing about 50 minutes, and merges go one at a time, about two an hour. That is too slow for the days when many changes have to land.

What the suite protects is what users get, and a release already refuses a commit the suite hasn't passed on. So the suite can leave the queue without a release getting any less safe. The author agreed to this change of specified behavior.

The pipeline also decided what to skip by looking for earlier runs on the same file tree, or a documentation-only step from one (`find-quality-pass.sh`). Those skips had been added one at a time, for speed, and nobody could tell from a commit whether the suite would run. They go; one plain rule stays, for releases.

## What Changes

- **BREAKING (specified behavior):** a merge group runs the merge gate only. `ci.yml` no longer calls `quality.yml`, and `merge-gate.sh` no longer takes a quality result. `main` can now hold a commit that fails the runtime suite.
- `quality.yml` runs on a schedule, `0 7 * * *` UTC, on `main`'s latest commit, and still by hand on any branch and when `release.yml` calls it. It no longer runs for a push to `main`.
- **BREAKING (specified behavior):** the nightly run always runs the suite: `quality.yml` loses its `lookup` job. A release counts a `quality.yml` run that passed on exactly its commit, and nothing else: `find-quality-pass.sh` loses its file-tree matching, its walk through documentation-only commits and the merge group's runs. A release of the commit the night tested still runs no suite.
- A nightly run whose first attempt fails has its failed jobs re-run once, by a new Linux-only workflow, `retry-quality.yml`. The `quality-failure` issue hears of a failure only from the second attempt, and now links the commits merged since the last run that passed on `main`.
- The release is gated as before: no release without a passed `quality.yml` run on its commit, and it runs the suite itself when there is none.

Out of scope:
- What the suite tests, its three groups, packaging and `verify-app.sh`.
- The merge gate's own jobs, and when each runs (`gate-by-event-and-changed-area`).
- Running the suite for some pull requests by label or by path.
- `main`'s ruleset and the merge queue's settings.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Quality checks before merge" is replaced by "Quality checks run nightly" and a new requirement, "A failed nightly run retries once, then reports". "Quality checks reuse a passed run" is removed; what a release counts as a pass moves into "Releases need passing quality checks". "Merge gate verdict" is replaced by "Verdict of the merge gate", without its scenario about quality checks. "Fast merge gate" and "Quality runs started by hand on a branch" lose what they said about quality checks in the merge queue and on pushes.

## Impact

- **Workflows:** `ci.yml` (the `Quality` job and the gate's use of it removed), `quality.yml` (triggers, the `lookup` job and the unused `workflow_call` input removed, report conditions), `retry-quality.yml` (new), `release.yml` (the lookup takes the commit's hash, and `package` accepts a skipped `quality` job only when the lookup found a pass).
- **Scripts:** `.github/scripts/merge-gate/merge-gate.sh`, `.github/scripts/quality/find-quality-pass.sh` and `.github/scripts/quality/report-quality.sh`, each with its test.
- **Runners:** no macOS job or matrix entry is added. A merge group holds only the gate's macOS runners. The nightly run holds three for about half an hour, at most twice.
- **Repository settings:** none. `Merge gate` stays the one required check.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `docs/releasing.md`, `docs/testing.md`, `.github/scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
