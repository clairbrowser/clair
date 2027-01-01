# The self-hosted runner

Clair's engine builds and releases run on a self-hosted Mac runner with the label `clair-release`: `engine.yml`, the release's `validate`, `engine`, `package` and `publish` jobs, and `runner-check.yml`. It never runs pull request jobs, and the runtime suite doesn't run here. [ADR 001](adrs/001-where-to-build-the-chromium-engine.md) records why the engine is built on a Mac that keeps its workspace between runs.

The runner runs as its own standard account, `clair-runner`, started at boot by a LaunchDaemon. "Your account" below is the admin account you use on that Mac.

- **No access to your files.** The account isn't an admin and isn't in `staff`, so it can't read your home folder, keychain, SSH keys or `gh` token.
- **No login session.** Nobody signs in to `clair-runner`. Under the daemon there is no window server, so Chromium crashes when it closes a window: that is why the engine's smoke test runs on a hosted Mac. The release jobs sign with a keychain they create themselves. The account has no default keychain either, so a `security` command that needs one fails: `security cms -D` can't read a provisioning profile here.
- **You can read the engine workspace,** as a member of the `clair-runner` group, to write patches against it ([Editing patches](building.md#editing-patches)), but not change it.

| | |
|---|---|
| Runner folder | `/Users/clair-runner/actions-runner.noindex` |
| Engine workspace | `/Users/clair-runner/actions-runner.noindex/_work/clair/clair/build` |
| LaunchDaemon | `/Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Service logs | `/Users/clair-runner/Library/Logs/actions-runner/`, plus the runner's own `_diag/` |

## One-time setup

1. **Tools.** Install Xcode, its Metal toolchain, the Command Line Tools' SDK and Homebrew's formulas from your account, as in [System requirements](building.md#system-requirements), and accept Xcode's license with `sudo xcodebuild -runFirstLaunch`. The runner only reads `/opt/homebrew`, so update its formulas from your account.
2. **The runner.** From a checkout, with `gh` signed in as an admin of the repository:

   ```sh
   scripts/self-hosted-runner.sh setup
   ```

   It creates the account, installs and registers the runner, and starts the LaunchDaemon. `-h` lists its options.
3. **Check it.**

   ```sh
   scripts/self-hosted-runner.sh status
   gh workflow run runner-check.yml
   ```

   Before the next real release, start a dry run ([Releasing](releasing.md#start-a-release)), which signs and notarizes under the daemon.

### Moving a runner that's already registered

Stop it and pass its folder. The move keeps its registration and its engine workspace, so the next engine build stays incremental:

```sh
scripts/self-hosted-runner.sh setup --from <old runner folder>
```

A few build actions record absolute paths. The script removes the dependency files that name the old folder, since ninja stops with "Permission denied" on one inside a home folder the runner can't enter. If it says ninja's own records (`.ninja_deps`, `.ninja_log`) name the old folder, compile the first engine from scratch: `gh workflow run engine.yml -f ref=<branch> -f clean=true`, for a branch whose engine isn't published yet.

After a move made by hand, `runner-check.yml` lists the dependency files to delete, but it can't know the old folder. Look for it yourself, from the workspace, and compile from scratch if either file names it:

```sh
grep -a -c -F '<old folder>/' build/src/out/Default/.ninja_deps build/src/out/Default/.ninja_log
```

## Day to day

| To | Run |
|---|---|
| See whether it's running | `scripts/self-hosted-runner.sh status` |
| Restart it | `sudo launchctl kickstart -k system/com.clairbrowser.actions-runner` |
| Stop it until the next boot | `sudo launchctl bootout system/com.clairbrowser.actions-runner` |
| Start it again | `sudo launchctl bootstrap system /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Work in its folder | `sudo -u clair-runner -i` |

Restart or stop it only while `status` shows it isn't busy: either one cancels a running job, and a release cancelled before its cleanup leaves its signing keychain in the account's keychain search list.

The runner updates itself. It's offline while the Mac sleeps, and after a restart until the disk is unlocked.

## Removing the runner

```sh
scripts/self-hosted-runner.sh remove
```

It refuses while the runner is running a job. Deleting the account deletes the engine workspace too, so the next engine build, here or on another Mac, compiles from scratch ([Engine build times](building.md#engine-build-times)).

## Third-party hosted runners

Some hosted macOS jobs run on a third-party provider's Macs ([ADR 003](adrs/003-ci-cd-shaped-by-hosted-macos-runner-limits.md)). They are paid for by the minute and shared by whatever can reach them, so a fork's pull request must never run on them.

- **In the workflow:** a job there either runs only for an event that needs write access, a merge group or a run started by hand, or has a `runs-on` that picks GitHub's `xcode-27` runner for a pull request whose head repository isn't this one. Keep one of the two in any job you move to a third-party runner.
- **In the settings:** a fork's pull request runs its own copy of the workflows, so it can change which runner a job asks for. The provider's runner group can therefore be used only by `clair`, and every run from an outside contributor waits for approval.

### Setting up a provider

1. Install the provider's GitHub App for `clairbrowser/clair` only.
2. Find the runner group its runners join (the organization's settings, Actions, Runner groups). Its runners register afresh for each job, so moving one to another group doesn't last.
3. In that group, set Repository access to selected repositories, with only `clair`, and turn on "Allow public repositories". Leave that off in every other group.
4. Keep the repository's "Approval for running fork pull request workflows from contributors" at "Require approval for all external contributors".

To check, with a token that has the `admin:org` scope:

```sh
gh api orgs/clairbrowser/actions/runner-groups --jq '.runner_groups[] | {id, name, visibility, allows_public_repositories}'
gh api orgs/clairbrowser/actions/runner-groups/<id>/repositories --jq '.repositories[].full_name'
gh api repos/clairbrowser/clair/actions/permissions/fork-pr-contributor-approval
```

### Approving a fork's run

A fork's pull request shows "Approve and run workflows" until you approve it. First check its files: if it changes anything in `.github/`, don't approve it. Check again before approving the runs of each later push.
