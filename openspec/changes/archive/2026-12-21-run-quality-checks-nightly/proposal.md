# Proposal

## Why

The runtime suite runs in `main`'s merge queue, so every code change waits for it: three hosted Macs for about half an hour, on top of the merge gate. 12 of the queue's last 18 failures were runtime tests, each costing about 50 minutes, and merges go one at a time, about two an hour. That is too slow for the days when many changes have to land.

What the suite protects is what users get, and a release already refuses a commit the suite hasn't passed on. So the suite can leave the queue without a release getting any less safe. The author agreed to this change of specified behavior.

## What Changes

- **BREAKING (specified behavior):** a merge group runs the merge gate only. `ci.yml` no longer calls `quality.yml`, and `merge-gate.sh` no longer takes a quality result. `main` can now hold a commit that fails the runtime suite.
- `quality.yml` runs on a schedule, `0 7 * * *` UTC, on `main`'s latest commit, and still by hand on any branch and when `release.yml` calls it. It no longer runs for a push to `main`.
- The nightly run keeps the lookup that skips the suite when a passed run covers the commit (`find-quality-pass.sh`), so a night with no merges, or with documentation-only merges, uses no Mac.
- Only a successful run of `quality.yml` counts as a passed quality run. A merge group's successful `ci.yml` run stops counting, in the nightly lookup and in the release's.
- A nightly run whose first attempt fails has its failed jobs re-run once, by a new Linux-only workflow, `retry-quality.yml`. The `quality-failure` issue hears of a failure only from the second attempt, and now links the commits merged since the last run that passed on `main`.
- The release is gated as before: no release without a passed `quality.yml` run that covers its commit (same file tree, or a documentation-only step from one), and it runs the suite itself when there is none.

Out of scope:
- What the suite tests, its three groups, packaging and `verify-app.sh`.
- The merge gate's own jobs and its reuse of passed macOS jobs.
- Running the suite for some pull requests by label or by path.
- `main`'s ruleset and the merge queue's settings.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Quality checks before merge" is replaced by "Quality checks run nightly" and a new requirement, "A failed nightly run retries once, then reports". "Quality checks reuse a passed run" is replaced by "Nightly run reuses a passed quality run", which says that only the quality checks' own runs count. "Merge gate verdict" is replaced by "Verdict of the merge gate", without its scenario about quality checks. "Releases need passing quality checks" gains the morning-after scenarios. "Fast merge gate", "Merge gate reuses a passed macOS job" and "Quality runs started by hand on a branch" lose what they said about quality checks in the merge queue and on pushes.

## Impact

- **Workflows:** `ci.yml` (the `Quality` job and the gate's use of it removed), `quality.yml` (triggers, lookup and report conditions, the unused `workflow_call` input removed), `retry-quality.yml` (new). `release.yml` is unchanged: its lookup script changes under it.
- **Scripts:** `.github/scripts/merge-gate/merge-gate.sh`, `.github/scripts/quality/find-quality-pass.sh` and `.github/scripts/quality/report-quality.sh`, each with its test.
- **Runners:** no macOS job or matrix entry is added. A merge group holds at most the gate's two macOS runners, and usually none. The nightly run holds three for about half an hour, at most twice.
- **Repository settings:** none. `Merge gate` stays the one required check.
- **Engine key:** unchanged. No file this change touches is an engine input.
- **Specs and docs:** `build-pipeline`, ADR 003, `docs/building.md`, `docs/releasing.md`, `docs/testing.md`, `.github/scripts/README.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
