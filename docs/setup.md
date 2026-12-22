# Setting up the project's services

Everything Clair depends on that isn't in this repository: the GitHub organization and its settings, the GitHub Apps, the secrets, and the services outside GitHub. Follow it top to bottom to rebuild them from nothing. Each step ends with a command that shows it's in place, and [Checking everything](#checking-everything) runs them all.

Secrets can't be read back from GitHub, Cloudflare or Crowdin. The author's 1Password holds the only copies: put each one there as you make it.

## What there is

| What | Where | Used for | Details |
|---|---|---|---|
| Organization `clairbrowser` | GitHub | Owns both repositories and the Apps | [1](#1-the-organization) |
| Repository `clairbrowser/clair` | GitHub, public | The source, the app's releases, the appcast | [2](#2-the-repository), [3](#3-mains-ruleset), [4](#4-environments) |
| Repository `clairbrowser/engine` | GitHub, public | The prebuilt engines | [5](#5-the-engines-repository) |
| Four GitHub Apps of our own | The organization | Acting where a workflow's own token can't | [6](#6-our-github-apps) |
| CodeRabbit | GitHub App | The approval `main` requires | [7](#7-coderabbit) |
| GetMac | GitHub App, runner group | The merge group's macOS jobs | [8](#8-getmac) |
| The self-hosted Mac | The author's Mac | Engine builds and releases | [9](#9-the-self-hosted-mac) |
| Apple Developer account | Apple | Signing and notarizing a release | [10](#10-release-secrets) |
| Sparkle's EdDSA key | 1Password | Signing updates | [10](#10-release-secrets) |
| Crowdin project "Clair Browser" | Crowdin | Translations | [11](#11-crowdin) |
| Worker `clair-nightly-quality` | Cloudflare | Starting the nightly quality checks | [12](#12-the-nightly-worker) |

## 1. The organization

In `clairbrowser`'s settings:

- **Two-factor authentication** is required for every member.
- **Base permissions** are "Read".
- **Member privileges → Deploy keys** is enabled. A new organization starts with them disabled, and while they are, the release's deploy key authenticates but its pushes are refused ([Releasing](releasing.md#secrets)).

- **Actions → General:** enabled for all repositories, all actions allowed, and actions must be pinned to a full-length commit SHA. Workflow permissions are read-only, and Actions can't create or approve pull requests. "Approval for running fork pull request workflows" is "first-time contributors" here; each repository sets the stricter "all external contributors" itself ([2](#2-the-repository), [5](#5-the-engines-repository)), and a new repository must too.
- **Actions → Runner groups:** one group, the default, named "GetMac Runners": repository access "Selected repositories" with only `clair`, and "Allow public repositories" on ([8](#8-getmac)). No runner is registered for the organization.

The Actions settings need a token with the `admin:org` scope (`gh auth refresh -h github.com -s admin:org`):

```sh
gh api orgs/clairbrowser --jq '{two_factor_requirement_enabled, default_repository_permission, deploy_keys_enabled_for_repositories}'
gh api orgs/clairbrowser/actions/permissions
gh api orgs/clairbrowser/actions/permissions/workflow
gh api orgs/clairbrowser/actions/runner-groups --jq '.runner_groups[] | {id, name, visibility, allows_public_repositories}'
gh api orgs/clairbrowser/actions/runner-groups/<id>/repositories --jq '.repositories[].full_name'
```

## 2. The repository

`clairbrowser/clair` is public, with the description "Clair is an open-source browser for Mac.", the homepage `https://clairbrowser.com/` and the topics `appkit`, `apple-silicon`, `chromium`, `macos`, `swift` and `web-browser`.

**Settings → General:**

- Features: Issues on; Wikis, Projects and Discussions off.
- Pull Requests: only "Allow squash merging", with the default commit message "Pull request title and commit details", so a pull request's title becomes the commit on `main`. "Allow auto-merge" and "Automatically delete head branches" on; "Always suggest updating pull request branches" off.

**Settings → Actions → General:**

- Allow all actions, and require actions to be pinned to a full-length commit SHA.
- "Approval for running fork pull request workflows from contributors": "Require approval for all external contributors". [Third-party hosted runners](runner.md#third-party-hosted-runners) says why it matters.
- Workflow permissions: "Read repository contents and packages permissions", with "Allow GitHub Actions to create and approve pull requests" off.

**Settings → Advanced Security:** secret scanning and push protection on, private vulnerability reporting on (`SECURITY.md` sends reports there). Dependabot's version updates come from `.github/dependabot.yml`; its security updates are off.

**Labels**, besides GitHub's defaults:

| Label | Colour | Used by |
|---|---|---|
| `ai-review` | `2049d4` | CodeRabbit reviews only a pull request that has it (`.coderabbit.yaml`) |
| `quality-failure` | `D93F0B` | The issue a failed night opens (`.github/scripts/quality/report-quality.sh`) |
| `accessibility` | `f143ab` | Issues |

```sh
gh label create ai-review --color 2049d4 --description "Ask CodeRabbit to review PR"
gh label create quality-failure --color D93F0B --description "A quality run on main failed"
gh label create accessibility --color f143ab --description "Barrier affecting people with disabilities"
```

Check the settings:

```sh
gh api repos/clairbrowser/clair --jq '{visibility, allow_squash_merge, allow_merge_commit, allow_rebase_merge, allow_auto_merge, delete_branch_on_merge, squash_merge_commit_title, squash_merge_commit_message, has_wiki, has_projects, has_discussions}'
gh api repos/clairbrowser/clair/actions/permissions
gh api repos/clairbrowser/clair/actions/permissions/workflow
gh api repos/clairbrowser/clair/actions/permissions/fork-pr-contributor-approval
```

## 3. `main`'s ruleset

One ruleset, `main`, on the default branch. [`setup/main-ruleset.json`](setup/main-ruleset.json) is a copy of it: import it under Settings → Rules → Rulesets → New ruleset → Import a ruleset, or with `gh api repos/clairbrowser/clair/rulesets --input docs/setup/main-ruleset.json`.

| Rule | Setting |
|---|---|
| Bypass list | Deploy keys and organization admins, always. The release's deploy key is why ([Releasing](releasing.md#secrets)) |
| Restrict deletions, block force pushes | On |
| Require status checks | `Merge gate`, from GitHub Actions, and no other: that job passes only when every other job did what it should ([Testing](testing.md#what-runs)). Branches needn't be up to date |
| Require a pull request | One approval; stale approvals dismissed on a new push; conversations resolved; squash only |
| Require merge queue | Squash; build concurrency 1; groups of 1 to 5, waiting 5 minutes; all entries must pass; a check that hasn't reported in 90 minutes fails |

After changing the ruleset on GitHub, export it again, so the copy stays what would be restored:

```sh
gh api repos/clairbrowser/clair/rulesets --jq '.[] | select(.name == "main") | .id'
gh api repos/clairbrowser/clair/rulesets/<id> --jq '{name, target, enforcement, conditions, bypass_actors, rules}' | python3 -m json.tool > docs/setup/main-ruleset.json
```

## 4. Environments

Settings → Environments. Each holds the credentials of one job, and "Deployment branches" decides which branches' workflows can read them.

| Environment | Deployment branches | Variables | Secrets | Used by |
|---|---|---|---|---|
| `release` | `main` only | none | The seven in [Release secrets](#10-release-secrets) | `release.yml`'s `package` and `publish` jobs |
| `engine-update` | `main` only | `ENGINE_UPDATE_APP_CLIENT_ID` | `ENGINE_UPDATE_APP_PRIVATE_KEY` | `engine-update.yml`, `engine-update-status.yml` |
| `engine-publish` | every branch | `ENGINE_PUBLISH_APP_CLIENT_ID` | `ENGINE_PUBLISH_APP_PRIVATE_KEY` | `engine.yml`'s `publish` job |
| `crowdin` | `main` only | `CROWDIN_APP_CLIENT_ID` | `CROWDIN_APP_PRIVATE_KEY`, `CROWDIN_PERSONAL_TOKEN` | `crowdin.yml` |

`engine-publish` is open to every branch so that an engine build started for a branch can publish ([The engine publish App](building.md#the-engine-publish-app)). The repository itself has no secrets or variables: everything is in an environment.

```sh
gh api repos/clairbrowser/clair/environments --jq '.environments[].name'
gh secret list --env release      # and each of the others
gh variable list --env crowdin
```

## 5. The engines repository

`clairbrowser/engine` is public, with Issues and Wikis off and the description "Prebuilt engines for Clair's app builds. Not for users." It holds a README, the licenses, `lint.yml` and `prune.yml`, and the engine prereleases. Its Actions settings match this repository's: read-only workflow permissions, and approval for every external contributor's runs. [The engines repository](building.md#the-engines-repository) describes how engines get there and how they're pruned. Never register the self-hosted Mac for it or for the organization.

## 6. Our GitHub Apps

Four Apps belong to the organization. A workflow's own token can't open a pull request that starts checks, write to another repository, or start a workflow from outside GitHub, so each of these does one of those things and nothing else.

| App | Repository permissions | Installed on | Its credentials | Details |
|---|---|---|---|---|
| `clair-engine-update` | Contents and Pull requests: read and write | `clair` | `engine-update` environment | [The engine update App](building.md#the-engine-update-app) |
| `clair-engine-publish` | Contents: read and write | `engine` | `engine-publish` environment | [The engine publish App](building.md#the-engine-publish-app) |
| `clair-translations` | Contents and Pull requests: read and write | `clair` | `crowdin` environment | [Localization](native-window.md#localization) |
| `clair-nightly-quality` | Actions: read and write | `clair` | The Worker's secrets | [The nightly Worker](../infra/nightly-quality/README.md#set-up) |

To make one:

1. Organization Settings → Developer settings → GitHub Apps → New GitHub App. Name it, give any homepage URL, turn **Webhook → Active** off, set the permissions from the table and no others, and leave "Only on this account" selected.
2. On the App's page, note its **Client ID** and generate a private key. A `.pem` file downloads.
3. **Install App** → `clairbrowser` → "Only select repositories", with the one repository from the table.
4. Store the client ID and the key where the table says, then delete the `.pem`:

   ```sh
   gh variable set ENGINE_UPDATE_APP_CLIENT_ID --env engine-update --body "<client ID>"
   gh secret set ENGINE_UPDATE_APP_PRIVATE_KEY --env engine-update < ~/Downloads/<name>.private-key.pem
   ```

To replace a key, generate a new one on the App's page, update the secret and delete the old key there. An App's key doesn't expire.

```sh
gh api orgs/clairbrowser/installations --jq '.installations[] | "\(.app_slug) \(.repository_selection) \(.permissions)"'
```

## 7. CodeRabbit

`main` requires one approval, and [CodeRabbit](https://coderabbit.ai) gives it. Install its GitHub App on `clairbrowser`, for `clair` only, and sign in to CodeRabbit with the organization. Everything else is `.coderabbit.yaml`: it reviews only a pull request labelled `ai-review`, once, and approves on `@coderabbitai approve`. [Contributing](CONTRIBUTING.md#review) describes how a pull request uses it.

## 8. GetMac

The merge group's two macOS jobs run on [GetMac](https://getmac.io)'s runners, with the label `getmac-golden-gate-rc` (`ci.yml`, and `.github/actionlint.yaml` for the lint). Install its GitHub App for `clair` only, then follow [Setting up a provider](runner.md#setting-up-a-provider): the runner group its runners join, the organization's default group "GetMac Runners" ([1](#1-the-organization)), must be limited to `clair`, or a fork's pull request could run on Macs that are paid for by the minute.

## 9. The self-hosted Mac

Engine builds and releases run on the author's Mac, as the runner labelled `clair-release`, registered on `clairbrowser/clair` only. [The self-hosted runner](runner.md) sets it up with one script and checks it:

```sh
scripts/self-hosted-runner.sh setup
gh workflow run runner-check.yml
```

A new Mac has no engine workspace, so its first engine build compiles Chromium from scratch, in about 4 hours.

## 10. Release secrets

The `release` environment's secrets, which [Releasing](releasing.md#secrets) lists with what each is for. To set them again from 1Password:

| Secret | How to make it |
|---|---|
| `DEVELOPER_ID_CERT_P12_BASE64` | Export the "Developer ID Application" certificate with its private key from Keychain Access as a `.p12`, then `base64 -i <file>.p12 \| gh secret set DEVELOPER_ID_CERT_P12_BASE64 --env release`. A lost certificate is replaced by a new one under the same team |
| `DEVELOPER_ID_CERT_PASSWORD` | The password chosen at that export |
| `AC_API_KEY_P8_BASE64` | An App Store Connect team API key (Users and Access → Integrations) with the Developer role, for notarizing. Apple lets you download the `.p8` once: `base64 -i AuthKey_<id>.p8 \| gh secret set AC_API_KEY_P8_BASE64 --env release` |
| `AC_API_KEY_ID`, `AC_API_ISSUER_ID` | Shown beside the key on that page |
| `SPARKLE_ED_PRIVATE_KEY` | Restore it from 1Password, never generate a new one: installed copies trust only the public half in `.sparkle/public-ed-key.txt` ([Keys](updates.md#keys)) |
| `RELEASE_DEPLOY_KEY` | See below |

The deploy key lets the release push its commit to `main` past the ruleset:

```sh
ssh-keygen -t ed25519 -N "" -C "Clair release" -f clair-release-key
gh repo deploy-key add clair-release-key.pub --title "Clair release" --allow-write
gh secret set RELEASE_DEPLOY_KEY --env release < clair-release-key
```

Store the private half in 1Password and delete both files. It should be the repository's only deploy key with write access, and it works only with the organization's deploy keys enabled ([1](#1-the-organization)) and deploy keys on the ruleset's bypass list ([3](#3-mains-ruleset)).

A dry run uses every secret but the deploy key, so it shows whether the others work: `gh workflow run release.yml -f release-type=auto -f dry-run=true`.

## 11. Crowdin

Translations are made in the Crowdin project [Clair Browser](https://crowdin.com/project/clairbrowser), whose id is `project_id` in `crowdin.yml`. [ADR 004](adrs/004-how-clairs-interface-gets-its-translations.md) records why, and [Localization](native-window.md#localization) how the sync works.

1. The project: source language English, with the target languages translators may work in. `crowdin.yml` describes its one file, and `export_languages` there lists the languages Clair ships. A new project has a new id: put it in `crowdin.yml`.
2. The token: in Crowdin, Account Settings → API → New Token, limited to what the sync does: reading and writing the project's source files and translations. It is the owner's personal access token, so it stops working if that account leaves the project.

   ```sh
   gh secret set CROWDIN_PERSONAL_TOKEN --env crowdin
   ```

3. The `clair-translations` App, from [6](#6-our-github-apps), opens the translation pull request.

Check it with `gh workflow run crowdin.yml`: the run uploads the catalog's English and opens or updates the pull request from `l10n_crowdin`.

## 12. The nightly Worker

GitHub's own schedule started the night's run hours late, so a Cloudflare Worker starts `quality.yml` each night, as the `clair-nightly-quality` App. Its code, its Cloudflare settings and its set-up are in [`infra/nightly-quality`](../infra/nightly-quality/README.md).

## Checking everything

```sh
gh api orgs/clairbrowser --jq '{two_factor_requirement_enabled, deploy_keys_enabled_for_repositories}'
gh api orgs/clairbrowser/installations --jq '.installations[].app_slug'
gh api repos/clairbrowser/clair/rulesets --jq '.[] | "\(.name) \(.enforcement)"'
gh api repos/clairbrowser/clair/environments --jq '.environments[].name'
gh api repos/clairbrowser/clair/keys --jq '.[] | "\(.title) read_only=\(.read_only) enabled=\(.enabled)"'
gh api repos/clairbrowser/clair/actions/runners --jq '.runners[] | "\(.name) \(.status)"'
gh api repos/clairbrowser/clair/actions/permissions/fork-pr-contributor-approval --jq .approval_policy
```

They print: both organization settings `true`; six Apps (`clair-engine-update`, `clair-engine-publish`, `clair-translations`, `clair-nightly-quality`, `coderabbitai`, `getmac-runners`); `main active`; four environments; one deploy key, writable and enabled; the self-hosted Mac, online; and `all_external_contributors`. Then start the workflows that use the credentials, none of which changes `main`: a release dry run, `gh workflow run runner-check.yml`, `gh workflow run crowdin.yml` and `gh workflow run engine-update.yml`.
