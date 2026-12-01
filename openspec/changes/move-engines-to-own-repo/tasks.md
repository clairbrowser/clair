# Tasks

Two pull requests implement this change (design D6): tasks 1.x, then tasks 3.x. Tasks 2.x are setup between them, and tasks 4.x run after the second merges.

## 1. Pruning reads pull requests as data

- [ ] 1.1 Change `scripts/prune-engines.sh` as design D5 describes: `--engine-repo`, keys from the working tree's `scripts/engine-key.sh`, and open pull requests over REST. Extend `scripts/prune-engines.test.sh`. Verify that the test covers: a pull request commit whose own `engine-key.sh` prints another key and writes a marker file, where the key comes from the checkout's script and the marker is never written; `--engine-repo` sending the release list and each delete to that repository while `main` and the pull requests are read from `GH_REPO`; no `--engine-repo` using `GH_REPO` for both; an `--engine-repo` that isn't `owner/name` being refused; a failed pull request listing deleting nothing; and every case the test already has. Verify that `shellcheck -S warning` passes.
- [ ] 1.2 Update the script's description in `docs/building.md` where it says how a needed key is worked out. Verify that the merge gate passes on the pull request, that its engine key equals `main`'s, and, after merging, that `GH_REPO=clairbrowser/clair scripts/prune-engines.sh --dry-run` keeps every current engine and names the one `main` needs.

## 2. The engines repository and its credential

- [ ] 2.1 Create `clairbrowser/engine`: public, issues, wiki and projects off, with the `README.md` of design D1. Verify with `gh repo view clairbrowser/engine --json visibility,hasIssuesEnabled,hasWikiEnabled` and that the README links `clairbrowser/clair`.
- [ ] 2.2 Add `.github/workflows/prune.yml` to it (design D5). Verify that `actionlint` passes on the file, and that `gh workflow run prune.yml --repo clairbrowser/engine -f dry_run=true` succeeds: its log names `main`'s head and each open pull request of `clairbrowser/clair`, and deletes nothing.
- [ ] 2.3 Owner: create the GitHub App with read and write access to contents only, install it on `clairbrowser/engine` only, and create the `engine-publish` environment in `clairbrowser/clair`, open to every branch, with `ENGINE_PUBLISH_APP_ID` and `ENGINE_PUBLISH_APP_PRIVATE_KEY` (design D3). Verify that `gh api repos/clairbrowser/clair/environments/engine-publish` shows no branch policy, that the variable and the secret are listed, and that the App's installation covers one repository.
- [ ] 2.4 Copy the engines to carry over from `clairbrowser/clair` to `clairbrowser/engine`, oldest first, leaving out the newest (design D6). Verify that each zip matches its `.sha256` before it's uploaded; that `gh release list --repo clairbrowser/engine` shows them as prereleases in the same order as `clairbrowser/clair`; that, for one of them, `curl -s -o /dev/null -w '%{http_code}' https://api.github.com/repos/clairbrowser/engine/releases/tags/<tag>` answers 404 while it is a draft and 200 once published; and that each publish started a `prune.yml` run that deleted nothing.

## 3. Publish to and read from the engines repository

- [ ] 3.1 Change `engine.yml` as design D2 describes: `ENGINE_REPO`, the key step, the `upload` job, the hosted `publish` job in the `engine-publish` environment, no `prune` job, `contents: read`, and the header comment and the `clean` input's description. Verify that `actionlint` passes, that no job on `clair-release` names the environment or holds more than `contents: read`, and that the App's token is passed only to the steps that call `gh` for `clairbrowser/engine`.
- [ ] 3.2 Point the readers at `ENGINE_REPO` (design D4): `ci.yml`'s two lookups, `quality.yml`'s download, and `release.yml`'s lookup and two downloads. Reduce the permissions `release.yml` grants its engine job to `contents: read`, `actions: write`, `checks: read` and `pull-requests: read`. Verify that `actionlint` passes and that `grep -n 'gh release' .github/workflows/*.yml` shows `--repo "$ENGINE_REPO"` on every engine call and on no app release call.
- [ ] 3.3 Make `scripts/run-local.sh` read from `clairbrowser/engine`, or `CLAIR_ENGINE_REPO` when set, and drop its `gh_repo` wrapper. Update `scripts/run-local.test.sh`. Verify that the test covers the repository being passed to both the lookup and the download, the override, and every case it already has, and that `shellcheck -S warning` passes.
- [ ] 3.4 Update the docs for the new repository: `docs/building.md` (where engines are published and read, the download commands, pruning in `clairbrowser/engine`, how to delete an engine to rebuild it, and the App and its environment under the repository's settings), `docs/releasing.md`, `docs/updates.md` and `CLAUDE.md`. Verify that every `gh release download chromium-engine-…` command in them names `clairbrowser/engine` and that `grep -rn 'chromium-engine' docs CLAUDE.md` shows no line that still places engines in `clairbrowser/clair`.
- [ ] 3.5 Start the engine build on the branch: `gh workflow run engine.yml --ref <branch> -f ref=<branch>`. Verify that its log says the workspace already holds a finished engine (or that it compiled incrementally); that `upload` ran on the Mac and `publish` on a hosted runner; that `chromium-engine-<key>` in `clairbrowser/engine` is a published prerelease with the three assets, and the downloaded zip matches its `.sha256`; that a `prune.yml` run followed and kept every engine; and that `clairbrowser/clair` gained no release and no tag.
- [ ] 3.6 Verify the failure path: delete that release (`gh release delete chromium-engine-<key> --repo clairbrowser/engine --cleanup-tag --yes`), start the engine build again, and check that it publishes the engine again without compiling.
- [ ] 3.7 Verify the release's path to `publish`: delete the release again, add a scratch workflow on the branch that calls `engine.yml` as `release.yml` does, with the permissions of 3.2, and start it. Verify that it publishes the engine. Add `secrets: inherit` to `release.yml`'s call only if the App's token couldn't be minted without it, record the result in design D3, and delete the scratch workflow.
- [ ] 3.8 Verify the readers on the last push: the merge gate passes with the engine key equal to `main`'s; the quality checks started on the branch (`gh workflow run quality.yml --ref <branch>`) pass, and each job's log shows it downloading from `clairbrowser/engine`; and `scripts/run-local.sh`, with its cached copy of that key moved aside, downloads the engine and launches Clair.

## 4. After merging

- [ ] 4.1 Verify that the quality run for the merge commit on `main` passes or reuses the branch's pass.
- [ ] 4.2 With the owner's go-ahead, delete every `chromium-engine-*` release from `clairbrowser/clair` with its tag. Verify that `gh release list --repo clairbrowser/clair` and `git ls-remote --tags origin` show only `v*`, and that `v0.2.0` is still the latest release.
- [ ] 4.3 Re-run the engine check of each open pull request. Verify that each reports what it did before the deletion.

## Workflow follow-up

- One docs-only pull request ticks the tasks the second pull request's last checks verified, syncs the delta spec and archives this change.
