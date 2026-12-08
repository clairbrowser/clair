# The self-hosted runner

Clair's engine builds and releases run on a self-hosted Mac runner with the label `clair-release`: engine builds (`engine.yml`), the release's `validate`, `engine`, `package` and `publish` jobs, and `runner-check.yml`. It never runs pull request jobs.

[ADR 0001](adr/0001-where-to-build-the-chromium-engine.md) records why the engine is built on a self-hosted Mac that keeps its workspace between runs, and not on GitHub's hosted runners. This page describes the recommended setup for that Mac. "Your account" below means the admin account you use on it.

The runner doesn't run in your account. Run it as its own standard account, `clair-runner`, started at boot by a LaunchDaemon:

- **No access to your files:** the account isn't an admin, and its primary group is its own `clair-runner` group rather than `staff`, so it can't read your home folder, keychain, SSH keys or `gh` token.
- **No login needed:** a LaunchDaemon starts the runner once the disk is unlocked at boot, whether or not anyone signs in, and nobody ever signs in to `clair-runner`. The jobs that run here don't need a login session. The engine's smoke test does, so it runs on a hosted Mac instead (`engine.yml`'s `smoke` job): under the daemon there is no window server, every window Chromium creates gets the ID 0, and Chromium crashes when it closes them. The release jobs sign with a keychain they create themselves (`scripts/release/release-keychain.sh`), and the plist's `SessionCreate` gives them a security session to keep it in.
- **You can still read the engine workspace:** your account is a member of the `clair-runner` group, so it can read the workspace's `build/` folder to write patches (see [Editing patches](building.md#editing-patches)), but not change it.

The runtime suite doesn't run here ([ADR 0003](adr/0003-ci-cd-shaped-by-hosted-macos-runner-limits.md)). It runs on GitHub's hosted Macs, with the native build and tests and the engine smoke test. The script tests and the patch check run on a third-party provider's Macs, locked down as in [Third-party hosted runners](#third-party-hosted-runners).

| | |
|---|---|
| Account | `clair-runner`, standard, hidden from the login window |
| Runner folder | `/Users/clair-runner/actions-runner.noindex` |
| Engine workspace | `/Users/clair-runner/actions-runner.noindex/_work/clair/clair/build` |
| LaunchDaemon | `/Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Service logs | `/Users/clair-runner/Library/Logs/actions-runner/`, plus the runner's own `_diag/` |

The engine workspace's checkout also holds two folders that aren't part of the engine: `release/`, where the release jobs check out, and `ci-scripts/`, where `engine.yml` and `runner-check.yml` check out the scripts they run from their own commit. Neither checkout touches `build/`.

## One-time setup

### 1. Tools

Xcode, its Metal toolchain, the Command Line Tools' SDK and Homebrew are shared by every account. Install them from your account as in [System requirements](building.md#system-requirements), and accept Xcode's license once with `sudo xcodebuild -runFirstLaunch`. Homebrew stays yours: the runner only reads `/opt/homebrew`, so install and update its formulas from your account.

### 2. The runner

`scripts/self-hosted-runner.sh` does the rest. Run it from your account in a checkout of the repository, with `gh` signed in as someone with admin access to it. It asks for your account's password once:

```sh
scripts/self-hosted-runner.sh setup
```

It:

1. Creates the `clair-runner` group and a hidden standard account with that group as its primary group and a random password nobody knows, adds your account to the group, and checks that the account can't read your home folder.
2. Downloads the latest runner from `actions/runner`, checks it against the checksum in its release notes, unpacks it into `/Users/clair-runner/actions-runner.noindex` and registers it with a registration token from `gh`.
3. Gives the runner a fixed `PATH` and environment, since `config.sh` copies those of the shell it ran in, and keeps its folder out of Time Machine. Its `.noindex` name keeps it out of Spotlight.
4. Installs the LaunchDaemon, which is the runner's own service template (`bin/actions.runner.plist.template`) loaded into the system domain with `UserName`, instead of into a login session the way `svc.sh` would. Then it starts it and waits for the runner to come online.

To move a runner that's already registered, for example one that ran in your own account, stop it and pass its folder. The move keeps its registration and its engine workspace, so the next engine build stays incremental:

```sh
scripts/self-hosted-runner.sh setup --from <old runner folder>
```

The workspace's own paths are relative, with one exception that the move takes care of. ninja reads each build action's dependency file from `out/Default` on every run, and a few actions (V8's inspector protocol generator) write theirs with absolute paths, which would still name the old folder. If that folder was in your home folder, which the runner can't enter, ninja stops there with "Permission denied", where a missing file would only make it rerun the action. So the script removes the dependency files that name the old folder, and ninja reruns their actions in the next build.

If ninja's own records (`.ninja_deps`, `.ninja_log`) name the old folder, the script says so. Only then compile the first engine from scratch, with `gh workflow run engine.yml -f ref=<branch> -f clean=true` (about 4 hours), for a branch whose engine isn't published yet: a run whose key is published stops before building, `clean` or not (see "Rebuilding a published engine" in [building.md](building.md#the-engines-repository)).

After a runner was moved by hand, `runner-check.yml` lists the dependency files that name a path outside the workspace the runner can't reach; delete them. It can't know the old folder, so look for it in ninja's records yourself, from the workspace: `grep -a -c -F '<old folder>/' build/src/out/Default/.ninja_deps build/src/out/Default/.ninja_log`. If either names it, compile the first engine from scratch as above.

| Option | Default | |
|---|---|---|
| `--account <name>` | `clair-runner` | The account and its group. The paths on this page change with it |
| `--name <name>` | the Mac's `LocalHostName` | The runner's name on GitHub |
| `--labels <list>` | `clair-release` | Comma-separated labels, besides GitHub's own `self-hosted`, `macOS` and `ARM64` |
| `--repo <owner/repo>` | `clairbrowser/clair` | The repository it runs jobs for |

Pass the same `--account`, `--name` and `--repo` to `status` and `remove` when you change them.

### 3. Check it

```sh
scripts/self-hosted-runner.sh status
gh workflow run runner-check.yml
```

`status` shows the LaunchDaemon, the runner's process and whether GitHub sees it online. `runner-check.yml` runs `.github/scripts/runner/runner-check.sh`, which only reads, and reports the account as `clair-runner` and fails if it's an admin or in `staff`, if a command the jobs call isn't on the runner's `PATH`, or if the engine workspace's Node doesn't run or its build output names another folder. Before the next real release, start a dry run (see [Releasing](releasing.md#start-a-release)), which signs and notarizes under the daemon.

## Day to day

| To | Run |
|---|---|
| See whether it's running | `scripts/self-hosted-runner.sh status` |
| Restart it | `sudo launchctl kickstart -k system/com.clairbrowser.actions-runner` |
| Stop it until the next boot | `sudo launchctl bootout system/com.clairbrowser.actions-runner` |
| Start it again | `sudo launchctl bootstrap system /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Read its logs | `ls -t /Users/clair-runner/actions-runner.noindex/_diag/` (job logs are on GitHub) |
| Work in its folder | `sudo -u clair-runner -i` |

Restart or stop it only while `status` shows it isn't busy: either one cancels a running job, and a release cancelled before its cleanup leaves its signing keychain in the account's keychain search list. The runner empties its temporary folder, where release jobs keep their decoded keys, before it starts the next job.

The runner updates itself. It's offline while the Mac sleeps, and after a restart until the disk is unlocked.

## Removing the runner

```sh
scripts/self-hosted-runner.sh remove
```

It asks you to type `remove` first (`--yes` skips that), and refuses while the runner is running a job. Then it stops and deletes the LaunchDaemon, deregisters the runner with a removal token (or deletes its registration through the API when its folder is already gone), and deletes the account, with its home folder, and its group. The Time Machine exclusion was on the runner's folder, so it goes with it.

Deleting the account also deletes the engine workspace, so the next engine build, here or on another Mac, compiles from scratch (about 4 hours on an M1 Pro, see [Engine build times](building.md#engine-build-times)).

## Third-party hosted runners

The script tests and the patch check run on a third-party provider's Macs instead of GitHub's. The jobs that open windows don't: on 2026-12-08 some of the provider's Macs couldn't bring Clair to the foreground (XCUITest's "Failed to activate application … (current state: Running Background)") or finish an `NSPopover`'s closing animation, while others could, so those jobs failed depending on the Mac they got. The native build and tests, the engine smoke test and the runtime suite run on GitHub's `xcode-27` runner. Move a job to the provider only if it opens no window. The provider's runners are deleted when their job ends, but they are paid for by the minute and shared by whatever can reach them, so a fork's pull request never runs on them. Each such job's `runs-on` picks GitHub's `xcode-27` runner for a pull request whose head repository isn't this one; keep that check in any job you move to a third-party runner.

The check alone isn't enough: a fork's pull request runs its own copy of the workflows, so it can remove it. Two settings close that gap. The runner group the provider's runners join can only be used by `clair`, and every workflow run from an outside contributor waits for approval, which you give only after checking that the pull request changes nothing in `.github/`.

### Setting up a provider

1. Install the provider's GitHub App for `clairbrowser/clair` only.
2. Find where its runners register: the organization's settings, Actions, Runner groups. Its runners register afresh for each job, so moving one to another group doesn't last. If the provider lets you choose a group, create one for it and choose that; otherwise its runners join `Default`.
3. In that group, set Repository access to selected repositories, with only `clair`, and turn on "Allow public repositories". Leave that setting off in every other group.
4. Keep the repository's setting under Settings, Actions, General, "Approval for running fork pull request workflows from contributors", at "Require approval for all external contributors".

### Checking it

```sh
gh api orgs/clairbrowser/actions/runner-groups --jq '.runner_groups[] | {name, visibility, allows_public_repositories}'
gh api repos/clairbrowser/clair/actions/permissions/fork-pr-contributor-approval
```

The provider's group shows `"visibility": "selected"` and `"allows_public_repositories": true`, and no other group allows public repositories. The second command prints `"approval_policy": "all_external_contributors"`. Then check which repositories the provider's group allows, with the group's `id` from the first command: `gh api orgs/clairbrowser/actions/runner-groups/<id>/repositories --jq '.repositories[].full_name'` prints only `clairbrowser/clair`. To list the runners in a group, `gh api orgs/clairbrowser/actions/runner-groups/<id>/runners --jq '.runners[].name'`.

### Approving a fork's run

A fork's pull request shows "Approve and run workflows" until you approve it. First check its files: if it changes anything in `.github/`, don't approve it. Check again before approving the runs of each later push.
