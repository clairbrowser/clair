# Proposal

## Why

`clairbrowser/clair`'s Releases page and tag list mix two unrelated things: the app releases users download (`v0.2.0`) and the engine builds CI packages from (`chromium-engine-<key>`). On 2026-12-01, 5 of its 9 releases and 5 of its 9 tags were engines, and the newest five entries on the page were all engines. Publishing them there also means the engine workflow, which runs on the owner's Mac, holds a token that can write to the repository's contents and to every release in it.

## What Changes

- Engines are published to a new public repository, `clairbrowser/engine`, as the same prereleases with the same names and assets. `clairbrowser/clair` keeps only app releases and `v*` tags.
- The Mac no longer publishes. It hands the packaged engine to a GitHub-hosted job as a workflow artifact, and that job publishes it with a token from a new GitHub App installed on `clairbrowser/engine` only.
- `engine.yml` needs no write access to `clairbrowser/clair`'s contents any more, and no job on the Mac holds a credential that can write to either repository.
- The engine's smoke test moves from the Mac to a GitHub-hosted Mac, where it tests the packaged engine before it is published. The self-hosted runner has had no login session since it moved to its own account, and Chromium crashes at exit without one.
- `clairbrowser/engine` prunes itself: a workflow there runs after each publish, keeps the 5 newest engines and any that `clairbrowser/clair`'s `main` or an open pull request needs, and deletes the rest. `engine.yml` loses its prune job.
- Pruning works out each commit's engine key with `main`'s `scripts/engine-key.sh`, reading the commit as data. It runs no code from a pull request.
- Everything that reads an engine (the merge gate's engine check, the quality checks, the release, `scripts/run-local.sh`) reads it from `clairbrowser/engine`. A fork can read them too, where today a fork has no engines.
- The engines `main` and open pull requests need are copied to the new repository, then the engine releases and tags are deleted from `clairbrowser/clair`.

Out of scope:
- App releases, the Sparkle feed, and every download URL in the appcast. They stay on `clairbrowser/clair`.
- The engine key, the engine's file names and `engine.json`.
- Who starts an engine build, and where it compiles.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `build-pipeline`: "Prebuilt engines published per key" names the repository engines are published to, and says `clairbrowser/clair` holds no engine releases or tags. "Engine builds run on the owner's Mac when started by the owner" says where the smoke test runs. New requirements cover the credentials that publishing may use and the pruning of old engines.

## Impact

- **Workflows:** `engine.yml` (smoke-test and publish through hosted jobs, no prune job, `contents: read`), `ci.yml`, `quality.yml` and `release.yml` (read from `clairbrowser/engine`; the permissions `release.yml` grants its engine job shrink).
- **Scripts:** `.github/scripts/smoke-test.sh` (takes the app to test), `scripts/prune-engines.sh` (engines in one repository, pull requests in another; keys from the checkout's own `engine-key.sh`) and `scripts/run-local.sh`, each with its test.
- **New repository (owner):** `clairbrowser/engine`, public, holding a README and one workflow, `prune.yml`.
- **Repository settings (owner):** a GitHub App installed on `clairbrowser/engine` only, with read and write access to its contents, and an `engine-publish` environment in `clairbrowser/clair`, open to every branch, that holds the App's ID and private key.
- **Engine key:** unchanged. No file this change touches is an engine input, so no engine is rebuilt.
- **Specs and docs:** `build-pipeline`, `docs/building.md`, `docs/releasing.md`, `docs/runner.md`, `docs/updates.md` and `CLAUDE.md`.
- **Release notes:** none. Nothing changes for users.
