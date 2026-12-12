# Design

## Context

- `engine.yml` has four jobs. `engine` (Mac) builds and packages three files into `build/package` in its workspace, which outlives the job: `Clair-Chromium-Engine-<key>-arm64.zip` (165 MB), its `.sha256` and `engine.json`. `publish` (Mac) creates the prerelease `chromium-engine-<key>` in `clairbrowser/clair`, as a draft until every asset is uploaded. It is a job of its own because the `engine` job's token can stop working before a full compile ends. `recheck` and `prune` are hosted. The workflow asks for `contents: write`.
- A workflow's own token can write only to the repository the workflow runs in. It can read any public repository, but not a draft release there: a draft reads as "not found".
- Everything that reads an engine asks `gh release view chromium-engine-<key> --json isDraft` and treats anything but `false` as "not published": `ci.yml` (twice), `quality.yml`, `release.yml` (three places, one of which fetches only `engine.json`), `engine.yml`'s key step and `scripts/run-local.sh`.
- `scripts/prune-engines.sh` lists the engine releases, reads `main`'s head and the open pull requests, works out each commit's key and deletes what is neither among the 5 newest nor needed. It takes one repository, `GH_REPO`, for all of it.
- `release.yml` calls `engine.yml` as a reusable workflow and grants it `contents: write`, `actions: write`, `checks: read` and `pull-requests: read`.
- The `engine-update` environment holds a GitHub App's key and is limited to `main`. That App can write to `clairbrowser/clair`'s contents and pull requests.
- `engine.yml` is normally started on `main` (`-f ref=<branch>`), and with `--ref <branch>` when the branch changes the workflow itself.
- No file this change touches is an engine input (`scripts/engine-key.sh --manifest`), so the key stays `main`'s.
- GitHub starts no workflow for an event caused by a workflow's own token. An event caused by an App's token does start workflows.
- The `engine` job runs the smoke test (`.github/scripts/smoke-test.sh`) on the Mac. Since the runner moved to its own account's LaunchDaemon (#301), its jobs have no window server session: every window gets the ID 0, and Chromium crashes when it closes them at exit (`remote_cocoa::ScopedCGWindowID`). The page still renders, so only the exit status shows it. Task 3.6's first run found this on 2026-12-01: no engine can be built until the smoke test runs somewhere with a login session.

## Goals / Non-Goals

**Goals:**
- `clairbrowser/clair`'s releases and tags are app releases only.
- No job on the Mac holds a credential that can write to either repository, and the long-lived key this change adds can write only to `clairbrowser/engine`.
- `clairbrowser/clair` reaches into `clairbrowser/engine` in exactly one job: the one that publishes.
- `main` never loses its engine during the move.

**Non-Goals:**
- Changing the engine key, the assets' names, `engine.json`, or the `chromium-engine-<key>` name.
- Changing who starts an engine build or where it compiles.
- Keeping `clairbrowser/clair`'s old engine releases as redirects. They are deleted.

## Approaches

How an engine gets from the Mac into another repository:

- **A. A hosted job publishes with an App's token (chosen).** The Mac uploads the packaged engine as a workflow artifact, and a hosted job downloads it, mints the token and publishes. The key never reaches the Mac. Costs one extra hop of 165 MB, a minute or two.
- **B. The Mac publishes with the App's token.** One job fewer, but the App's private key is sent to a persistent, self-hosted machine on every build.
- **C. `clairbrowser/engine` pulls.** A workflow there finds finished `engine.yml` runs and publishes their artifacts with its own token, so there is no credential at all. Nothing in `clairbrowser/clair` can start that workflow without a credential, so it must poll on a schedule, which GitHub runs late and disables after 60 days without activity in the repository. `recheck` and `release.yml` would have to wait for the engine to appear.
- **D. Stay in one repository, in GitHub Packages.** No second repository and no new credential, but every runner and the development machine would need `oras`, or registry calls written by hand.

The owner chose A on 2026-12-01, with pruning moved into `clairbrowser/engine`.

## Decisions

### D1. The engines repository

`clairbrowser/engine`: public, with issues, wiki and projects off, and workflow runs from every external contributor's pull request needing approval, as in `clairbrowser/clair`. The owner also turned pull requests off there on 2026-12-01: its two files change by a direct push, and contributions belong in `clairbrowser/clair`. The App of D3 is the only GitHub App installed on it. It holds two files:

- `README.md`: what the releases are (build artifacts for Clair's app builds, not for users), that each is built from `clairbrowser/clair` at the commit its `engine.json` names, which is also where its source and licenses are, and that old ones are deleted.
- `.github/workflows/prune.yml` (D5).

An engine is still the prerelease `chromium-engine-<key>` with the same three assets. Its tag points at `clairbrowser/engine`'s default branch, because the source commit doesn't exist there. The release notes link the commit in `clairbrowser/clair`, and `engine.json` already records it.

Each workflow that reads or publishes engines names the repository once, as a workflow-level `ENGINE_REPO: clairbrowser/engine`, and passes it to `gh` with `--repo`. `GH_REPO` keeps meaning `clairbrowser/clair` in those steps, since some share it with other calls (`release.yml`'s publish step runs `publish-release.sh` with it).

### D2. Publishing is relayed through a hosted job

`engine.yml`'s jobs become:

| Job | Runs on | What changes |
|---|---|---|
| `engine` | Mac | Looks for the published engine in `ENGINE_REPO`. It no longer deletes a leftover draft: it can't see one, and has no token that could. |
| `upload` (new) | Mac | Uploads `build/package` as the workflow artifact `engine-<key>` (no compression, kept 3 days), then deletes `build/package`. A job of its own for the reason `publish` is today: it starts with fresh credentials after a compile of any length. |
| `smoke` (new) | hosted Mac (`xcode-27`) | Downloads the artifact, checks the zip against its `.sha256`, unpacks it and runs the smoke test on it. The Mac no longer runs the smoke test: a hosted Mac has the login session it needs. |
| `publish` | hosted, `engine-publish` environment | Runs only after `smoke` passes. Downloads the artifact, checks that it holds exactly the three expected files and that the zip matches its `.sha256`, mints the App's token (D3), deletes a draft left by an earlier run, creates the release as a draft with every asset, then publishes it. If the release is already published, it stops with a notice. |
| `recheck` | hosted | Unchanged. |
| `prune` | | Removed (D5). |

The workflow's permissions drop to `contents: read`, and `release.yml` grants its engine job `contents: read`, `actions: write`, `checks: read` and `pull-requests: read`. The key reaches `publish` as a job output, so `publish` checks it against `^[0-9a-f]{16}$` before using it in a tag or a file name.

The owner chose the hosted smoke test on 2026-12-01 over accepting the crash in the test, patching Chromium, or giving the runner a login session. It also tests the files that get published, where the Mac's smoke test tested the build output before it was zipped.

If `smoke` or `publish` fails, nothing is published, and there are two ways back:

- **Re-run the failed job.** It finds its run's artifact again, for the 3 days the artifact is kept, and never compiles.
- **Start `engine.yml` again.** A new run can't use another run's artifact, so `engine` packages the engine again. While the workspace still holds that key's finished engine, that takes no compile. Once the workspace has moved on to another key, or was cleaned, the run compiles, incrementally when the pin is the same. This is what happens today when a publish fails.

### D3. The credential

A new GitHub App, installed on `clairbrowser/engine` only, with read and write access to contents and nothing else. The existing engine update App isn't reused: its key can write to `clairbrowser/clair`.

Its ID (variable `ENGINE_PUBLISH_APP_ID`) and private key (secret `ENGINE_PUBLISH_APP_PRIVATE_KEY`) live in a new environment in `clairbrowser/clair`, `engine-publish`, that only the `publish` job names. Since #310 the workflows pass the App's client ID instead (variable `ENGINE_PUBLISH_APP_CLIENT_ID`), because the action deprecated its `app-id` input. The token is minted with `actions/create-github-app-token`, limited to the `engine` repository and to `contents: write`.

The environment is open to every branch (the owner's choice on 2026-12-01), so a run started with `--ref <branch>` can publish. Only someone who can push a branch to `clairbrowser/clair` can use it, and pull requests from forks never get environment secrets. The alternative, `main` only, would make such a run build the engine and then need a second run from `main` to publish it.

`release.yml` reaches `publish` through a reusable workflow, and passes `secrets: inherit`. Task 3.8 showed it is needed, with a scratch workflow that called `engine.yml` as `release.yml` does: without it, `publish` got the environment's variable but an empty private key (run 46775850289), and with it the engine was published (run 46776223971). It gives `engine.yml`'s jobs nothing else: the repository has no secrets of its own, and the release secrets are in the `release` environment, which no engine job names.

### D4. Readers

`ci.yml`, `quality.yml`, `release.yml` and `engine.yml`'s key step add `--repo "$ENGINE_REPO"` to each `gh release view` and `gh release download` for an engine. Their logic doesn't change: a draft in another repository reads as "not found", which they already treat as not published.

`scripts/run-local.sh` reads from `clairbrowser/engine`, or from `CLAIR_ENGINE_REPO` when set, which its test uses. With `--repo`, `gh` no longer needs to run from the checkout, so the `gh_repo` wrapper goes.

A fork's quality checks and `run-local.sh` now find upstream's engines, where a fork had none.

### D5. Pruning

`scripts/prune-engines.sh` stays in `clairbrowser/clair`, with its test, and changes in three ways:

- **Two repositories.** `--engine-repo <owner/name>` names where engines are listed and deleted. `GH_REPO` stays the repository whose `main` and pull requests are read. Without the option, the engines are in `GH_REPO`, so the script's first pull request needs no workflow change.
- **Keys from the checkout's own script.** It works out every commit's key by running the working tree's `scripts/engine-key.sh` against that commit's files. `engine-key.sh` only lists and hashes files, so a pull request's commit is read and never run. For every other pull request that changes the engine, that is the key its own build uses. A pull request that changes how the key is computed (which files count, or how they are hashed) gets the key `main` would give it, so the engine built under its own key is protected only while it is among the 5 newest. Finding that key would mean running the pull request's script, or trusting a key the pull request reports. Such pull requests are rare, and the engine is rebuilt by starting `engine.yml` again.
- **Newest by publication time.** It orders engines by when each was published, not by GitHub's creation time. A release's creation time is the date of the commit its tag points at, and in `clairbrowser/engine` every engine's tag points at the same commit (D1). Task 2.4 found this: the four copied engines all reported the same creation time.
- **No prune without `main`'s key.** When the key of `main`'s head can't be worked out, the script fails and deletes nothing, since `main`'s engine could be among the old ones (#312, from the review of the pull request that archived this change). A pull request's key that can't be worked out is only reported. The script also fails when the `engine-key.sh` beside it is not the one `main`'s head has (#313): `prune.yml` checks out `main` before the script reads `main`'s head, and `main` can move in between.
- **Pull requests over REST.** It lists open pull requests with `gh api repos/$GH_REPO/pulls`, as it already reads `main`'s head, so every read of `clairbrowser/clair` uses the API a foreign workflow token is known to be allowed for public data. Task 2.2 verifies it.

`clairbrowser/engine`'s `prune.yml` runs on `release: published` and on `workflow_dispatch` (with a `dry_run` input), one run at a time, with `contents: write`. It checks out `clairbrowser/clair`'s `main` with full history and no stored credentials, and runs `./scripts/prune-engines.sh --keep 5 --engine-repo clairbrowser/engine` with `GH_REPO=clairbrowser/clair`. Its token can write only to `clairbrowser/engine`, and the only code it runs is `main`'s.

The owner raised the count from 5 to 20 on 2026-12-01, after the move. Five was a limit for `clairbrowser/clair`'s Releases page, which engines no longer fill, release assets cost nothing in a public repository, and the count only decides how long an engine nobody needs today stays available for a revert or an older commit. `prune.yml` passes `--keep 20`, and the spec no longer names a number.

The App's token publishes the release, so the `published` event starts `prune.yml`. A release copied by hand (D6) starts it too.

### D6. Order of the move

Three pull requests, with setup between the first two:

1. **The prune script** (tasks 1.x): D5's changes to `scripts/prune-engines.sh`. `engine.yml`'s prune job keeps working unchanged.
2. **Setup** (tasks 2.x): the repository with its README and `prune.yml`, the App, the environment, and a copy of the engines to carry over. Each is downloaded from `clairbrowser/clair`, checked against its SHA-256, and published to `clairbrowser/engine` as the same prerelease, oldest first, because pruning orders engines by publication time (D5). The copy runs once, from the development machine with the owner's `gh` login. The engine for `main`'s key is left out so the new pipeline can publish it: the switch's branch has that key.
3. **The switch** (tasks 3.x): `engine.yml`, the readers, the docs. Before merging, `engine.yml` is started on the branch. The branch's key is `main`'s, which `clairbrowser/engine` doesn't have yet. When the Mac's workspace still holds that engine, the run packages, uploads, publishes and prunes without compiling. When the workspace has moved on to another key, the run compiles incrementally instead. The branch's quality checks then read that engine from `clairbrowser/engine`.
4. **Cleanup** (tasks 4.x), once `main`'s quality checks pass on the merge:
   - Every engine that `main` or an open pull request needs, and that `clairbrowser/engine` doesn't have, is copied there. Until the switch merges, `main`'s `engine.yml` still publishes to `clairbrowser/clair`, and so does a later run started with `--ref` on a branch cut before the switch.
   - Then each open pull request gets a fresh run of the merge gate, by updating its branch from `main`, which also gives the branch the switched workflows for a later `--ref` run. Re-running an older run isn't enough: a re-run keeps the commit and the workflow of the run it repeats, so it would still look in `clairbrowser/clair`. `engine.yml`'s `recheck` job re-runs too, so it can't turn such a pull request green either.
   - Then the engine releases and their tags are deleted from `clairbrowser/clair`.

Until the deletion, `clairbrowser/clair` still holds every engine, so reverting the switch restores the old pipeline. After it, a revert also needs `main`'s engine copied back or rebuilt.

## Risks / Trade-offs

- [A long-lived key exists where there was none] → It can write only to `clairbrowser/engine`, is used by one hosted job, and never reaches the Mac. Rotating it is a new key in the App's settings and one secret.
- [The environment is open to every branch] → Anyone who can push to `clairbrowser/clair` can publish an engine, as they can today by starting `engine.yml`. Fork pull requests can't reach it.
- [The engine passes through artifact storage] → `smoke` and `publish` each check the zip against the SHA-256 the Mac computed, and take the artifact from their own run only.
- [The smoke test no longer gates packaging on the Mac] → A broken engine is uploaded as an artifact, kept 3 days, but never published: `publish` needs `smoke`.
- [An engine's tag no longer points at its source commit] → `engine.json` and the release notes name the commit, and a pull request's head stays fetchable from `clairbrowser/clair` after its branch is deleted.
- [A branch cut before the switch still reads `clairbrowser/clair`] → A pull request's checks run on its merge with `main`, so its next run reads the new repository, and D6's cleanup starts that run for every open pull request before anything is deleted. Quality checks started by hand on such a branch fail with "no engine" after the deletion until it takes `main`.
- [The new repository is public, and the Mac is a self-hosted runner] → The runner is registered on `clairbrowser/clair` only, so `clairbrowser/engine` can't send it jobs. It must never be registered for the organization.
- [`prune.yml` lives outside the repository that tests everything else] → It is a checkout and one command. The logic stays in `scripts/prune-engines.sh`, with its test, and D5 records what the workflow does.
- [Two repositories to look after] → `clairbrowser/engine` has no issues, wiki or branches to manage, and its README points to `clairbrowser/clair`.
