# Setting up the project's services

What Clair depends on outside this repository, and what to get right when setting any of it up again. GitHub's, Apple's, Crowdin's and Cloudflare's own documentation covers the steps; this page holds what they don't.

Secrets can't be read back from GitHub, Cloudflare or Crowdin. The author's 1Password holds the only copies.

## What there is

| What | Used for | More |
|---|---|---|
| GitHub organization `clairbrowser` | Owns the repositories and the Apps | [GitHub](#github) |
| Repository `clairbrowser/clair`, public | The source, the app's releases, the appcast | [GitHub](#github) |
| Repository `clairbrowser/engine`, public | The prebuilt engines | [The engines repository](building.md#the-engines-repository) |
| Four GitHub Apps of our own | Acting where a workflow's own token can't | [GitHub Apps](#github-apps) |
| CodeRabbit, a GitHub App | The approval `main` requires | [Review](CONTRIBUTING.md#review), `.coderabbit.yaml` |
| GetMac, a GitHub App and runner group | The merge group's macOS jobs and the engine's smoke test | [Third-party hosted runners](runner.md#third-party-hosted-runners) |
| The self-hosted Mac | Engine builds and releases | [The self-hosted runner](runner.md) |
| Apple Developer account | Signing and notarizing a release | [Secrets](releasing.md#secrets) |
| Sparkle's EdDSA key | Signing updates | [Keys](updates.md#keys) |
| Crowdin project "Clair Browser" | Translations | [Crowdin](#crowdin) |
| Cloudflare Worker `clair-nightly-quality` | Starting the nightly quality checks | [`infra/nightly-quality`](../infra/nightly-quality/README.md) |

## GitHub

- **Deploy keys are enabled for the organization** (Member privileges → Deploy keys). While they're disabled, the release's deploy key authenticates but its pushes are refused.
- **Only squash merging,** with "Pull request title and commit details" as the commit message, so a pull request's title becomes the commit on `main`.
- **Fork pull requests need approval** to run workflows, on both repositories: "Require approval for all external contributors". Without it a fork's pull request can run on the paid Macs.
- **GetMac's runner group is limited to `clair`,** with "Allow public repositories" on. Never register the self-hosted Mac for the organization or for `clairbrowser/engine`.
- **Private vulnerability reporting is on:** `SECURITY.md` sends reports there.
- **The labels `ai-review` and `quality-failure` exist.** CodeRabbit reviews only a pull request with the first, and a failed night's issue takes the second.

### `clairbrowser/engine`

Its own files exist only in that repository, so losing it loses them:

- **`prune.yml`** runs on `release: published` and on `workflow_dispatch` with a boolean `dry_run` input, with `permissions: contents: write` and the concurrency group `prune`, never cancelled. Its one `ubuntu-latest` job checks out `clairbrowser/clair`'s `main` with `fetch-depth: 0` and `persist-credentials: false`, then runs `./scripts/engine/prune-engines.sh --keep 20 --engine-repo clairbrowser/engine`, with `--dry-run` when asked, `GH_TOKEN` the workflow's own token and `GH_REPO=clairbrowser/clair`.
- **Its README** says the releases are build artifacts for Clair's app builds and not for users, that each was built from `clairbrowser/clair` at the commit its `engine.json` names, where its source and licenses are, and that old ones are deleted.
- **Issues, Projects and the wiki are off,** and the engine publish App is the only App installed.

### `main`'s ruleset

[`setup/main-ruleset.json`](setup/main-ruleset.json) is a copy of it. Import it under Settings → Rules → Rulesets, and export it again after changing it:

```sh
gh api repos/clairbrowser/clair/rulesets/<id> --jq '{name, target, enforcement, conditions, bypass_actors, rules}' | python3 -m json.tool > docs/setup/main-ruleset.json
```

- **It requires one check, `Merge gate`,** which passes only when every other job did what it should ([What runs](testing.md#what-runs)).
- **Deploy keys are on its bypass list,** so the release can push its commit to `main`.
- **Changing the required check:** a required check that nothing reports blocks every pull request and stalls the queue. Merge the workflow that reports the new name first, change the ruleset right after, and only then remove the old job. To go back, change the ruleset first.

### Environments

Each environment holds one workflow's credentials, under the names that workflow reads. All are limited to `main` but `engine-publish`, which is open to every branch so that a branch's engine build can publish.

## GitHub Apps

Each belongs to the organization, has its webhook off, and is installed on one repository only.

| App | Repository permissions | Installed on | Its credentials |
|---|---|---|---|
| `clair-engine-update`, for the engine's and the bundled lists' pull requests | Contents, Pull requests: write | `clair` | `engine-update` environment ([more](building.md#the-engine-update-app)) |
| `clair-engine-publish` | Contents: write | `engine` | `engine-publish` environment ([more](building.md#the-engine-publish-app)) |
| `clair-translations` | Contents, Pull requests: write | `clair` | `crowdin` environment |
| `clair-nightly-quality` | Actions: write | `clair` | The Worker's secrets ([more](../infra/nightly-quality/README.md#set-up)) |

An App's key doesn't expire. To replace one, generate a new key on the App's page, update the secret and delete the old key there.

## Apple's developer account

- **The App ID** `com.clairbrowser.clair` has iCloud with CloudKit, and Push Notifications, turned on.
- **The iCloud container** `iCloud.com.clairbrowser.clair` is assigned to it. A container can't be renamed or deleted. Its schema is in the repository ([CloudKit's schema](releasing.md#cloudkits-schema)).
- **The Developer ID profile,** `Clair Developer ID <year>`, signs releases ([Renewing the certificate](releasing.md#renewing-the-certificate)).
- **A development profile,** of the type macOS App Development, lets a local Clair use iCloud, in CloudKit's Development environment. It lists the Macs that may run it, by the "Provisioning UDID" that `system_profiler SPHardwareDataType` prints, and your Apple Development certificate. Keep it outside the repository, since it names those Macs, and package with it:

  ```sh
  ./package.sh --no-dmg --identity "Apple Development: <name> (<ID>)" --profile <profile> <engine> <folder>
  ```

## Release secrets

[Secrets](releasing.md#secrets) lists them. A dry run (`gh workflow run release.yml -f release-type=auto -f dry-run=true`) uses every one but the deploy key, so it shows whether the others work.

- **Never generate a new Sparkle key.** Installed copies trust only the public half in `.sparkle/public-ed-key.txt`: restore the private key from 1Password.
- **Apple lets you download the App Store Connect key's `.p8` once.**
- **The deploy key** is the repository's only one with write access. It works only with deploy keys enabled for the organization and on the ruleset's bypass list.

## Crowdin

Translations are made in the Crowdin project [Clair Browser](https://crowdin.com/project/clairbrowser), whose id is `project_id` in `crowdin.yml` ([ADR 004](adrs/004-how-clairs-interface-gets-its-translations.md)).

- **The token** (`CROWDIN_PERSONAL_TOKEN`) is the owner's personal access token with the scopes Projects, Source files & strings, Translations and Translation Status. The token `crowdin login` stores expires after 30 days: don't use it.
- **The project is file-based,** with English as its source and the targets in [the languages table](native-window.md#localization). It needs no language mapping: Crowdin writes Xcode's ids into the catalog, `pt-BR` included.
- **"Import translations" stays off** in the project's String Catalog parser settings. The catalog the workflow uploads holds the shipped translations, and importing them would write over a translator's work.
- **The first upload is by hand,** before the workflow's first run, after `crowdin login`: `crowdin config lint`, `crowdin config sources`, `crowdin config translations`, `crowdin upload sources --dryrun`, then `crowdin upload sources`. The workflow then only updates the file.
