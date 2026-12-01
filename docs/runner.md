# The self-hosted runner

Clair's engine builds and releases run on a self-hosted Mac runner with the label `clair-release`: engine builds (`engine.yml`), the release's `validate`, `engine`, `package` and `publish` jobs, `release-secrets-check.yml` and `runner-check.yml`. It never runs pull request jobs.

GitHub's free hosted macOS runners can't build the engine. They have far less memory and disk than a Chromium build needs (see [System requirements](building.md#system-requirements)), a clean build on one would run past GitHub's 6-hour job limit, and each job starts from a fresh machine, so no build would ever be incremental. Use a self-hosted Mac that keeps its workspace between runs instead. This page describes the recommended setup for that Mac. "Your account" below means the admin account you use on it.

These jobs compile third-party code (ungoogled-chromium, its toolchains and downloads) and handle the release secrets, so the runner shouldn't run in your account. Run it as its own standard account, `clair-runner`, started at boot by a LaunchDaemon:

- **No access to your files:** the account isn't an admin, and its primary group is its own `clair-runner` group rather than `staff`, so it can't read your home folder, keychain, SSH keys or `gh` token.
- **No login needed:** a LaunchDaemon starts the runner once the disk is unlocked at boot, whether or not anyone signs in, and nobody ever signs in to `clair-runner`. The jobs don't need a login session: the engine's smoke test launches the app normally as well as headless, and both work under the daemon. The release jobs sign with a keychain they create themselves (`scripts/release-keychain.sh`), and the plist's `SessionCreate` gives them a security session to keep it in.
- **You can still read the engine workspace:** your account is a member of the `clair-runner` group, so it can read the workspace's `build/` folder to write patches (see [Editing patches](building.md#editing-patches)), but not change it.

The runtime suite doesn't run here. It drives the UI, so it needs a real login session, and it deletes the current user's Clair data.

| | |
|---|---|
| Account | `clair-runner`, standard, hidden from the login window |
| Runner folder | `/Users/clair-runner/actions-runner.noindex` |
| Engine workspace | `/Users/clair-runner/actions-runner.noindex/_work/clair/clair/build` |
| LaunchDaemon | `/Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Service logs | `/Users/clair-runner/Library/Logs/actions-runner/`, plus the runner's own `_diag/` |

## One-time setup

Run these from your account. Commands with `sudo` need its password.

### 1. Tools

Xcode, its Metal toolchain, the Command Line Tools' SDK and Homebrew are shared by every account. Install them from your account as in [System requirements](building.md#system-requirements), and accept Xcode's license once with `sudo xcodebuild -runFirstLaunch`. Homebrew stays yours: the runner only reads `/opt/homebrew`, so install and update its formulas from your account.

### 2. The account

```sh
sudo dseditgroup -o create -r "Clair runner" clair-runner
gid="$(dscl . -read /Groups/clair-runner PrimaryGroupID | awk '{print $2}')"
# Nobody signs in to the account, so its password is random and thrown away.
sudo sysadminctl -addUser clair-runner -fullName "Clair runner" -GID "$gid" \
  -shell /bin/bash -home /Users/clair-runner -password "$(openssl rand -base64 32)"
sudo createhomedir -c -u clair-runner
sudo chown clair-runner:clair-runner /Users/clair-runner
sudo chmod 750 /Users/clair-runner
sudo dscl . -create /Users/clair-runner IsHidden 1
# Lets your account read the engine workspace.
sudo dseditgroup -o edit -a "$USER" -t user clair-runner
```

Check that the account can't see your files. This should say "Permission denied":

```sh
sudo -u clair-runner ls ~
```

### 3. The runner

Get a registration token from your account:

```sh
gh api -X POST repos/clairbrowser/clair/actions/runners/registration-token --jq .token
```

Then, as `clair-runner`, download the runner with the commands on GitHub's Settings → Actions → Runners → New self-hosted runner page (macOS, ARM64), in `~/actions-runner.noindex` instead of the page's folder, and configure it:

```sh
sudo -u clair-runner -i
mkdir ~/actions-runner.noindex && cd ~/actions-runner.noindex
# download and unpack the runner here, as the New self-hosted runner page says
./config.sh --url https://github.com/clairbrowser/clair --token <token> \
  --name "$(scutil --get LocalHostName)" --labels clair-release --work _work --unattended
```

To move an existing runner from another account instead, stop it once no job is running, then move its folder. The move keeps its registration and its engine workspace, whose paths are all relative, so the next engine build stays incremental:

```sh
sudo mv <old runner folder> /Users/clair-runner/actions-runner.noindex
sudo chown -R clair-runner:clair-runner /Users/clair-runner/actions-runner.noindex
sudo -u clair-runner -i
cd ~/actions-runner.noindex
```

Either way, still as `clair-runner`, give the runner a fixed environment, since `config.sh` copies the `PATH` and variables of the shell it ran in. The workflows add Homebrew's tools to `PATH` themselves, and `runner-check.yml` looks for `brew` on it:

```sh
echo "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" > .path
echo "LANG=en_US.UTF-8" > .env
cp bin/runsvc.sh .
mkdir -p ~/Library/Logs/actions-runner
exit
```

Keep the folder out of Time Machine. Its `.noindex` name already keeps it out of Spotlight:

```sh
sudo tmutil addexclusion /Users/clair-runner/actions-runner.noindex
```

### 4. The LaunchDaemon

This is the runner's own service template (`bin/actions.runner.plist.template`), loaded into the system domain with `UserName` instead of into a login session the way `svc.sh` would:

```sh
sudo tee /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist >/dev/null <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.clairbrowser.actions-runner</string>
  <key>ProgramArguments</key>
  <array>
    <string>/Users/clair-runner/actions-runner.noindex/runsvc.sh</string>
  </array>
  <key>UserName</key>
  <string>clair-runner</string>
  <key>WorkingDirectory</key>
  <string>/Users/clair-runner/actions-runner.noindex</string>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>/Users/clair-runner/Library/Logs/actions-runner/stdout.log</string>
  <key>StandardErrorPath</key>
  <string>/Users/clair-runner/Library/Logs/actions-runner/stderr.log</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>ACTIONS_RUNNER_SVC</key>
    <string>1</string>
  </dict>
  <key>ProcessType</key>
  <string>Interactive</string>
  <key>SessionCreate</key>
  <true/>
</dict>
</plist>
EOF
sudo launchctl bootstrap system /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist
```

### 5. Check it

```sh
gh api repos/clairbrowser/clair/actions/runners --jq '.runners[] | "\(.name) \(.status) \(.busy)"'
gh workflow run runner-check.yml
gh workflow run release-secrets-check.yml
```

The runner shows as `online`. `runner-check.yml` reports the account as `clair-runner` and fails if it's an admin or in `staff`. Before the next real release, start a dry run (see [Releasing](releasing.md#start-a-release)), which signs and notarizes under the daemon.

## Day to day

| To | Run |
|---|---|
| See whether it's running | `sudo launchctl print system/com.clairbrowser.actions-runner \| grep state` |
| Restart it | `sudo launchctl kickstart -k system/com.clairbrowser.actions-runner` |
| Stop it until the next boot | `sudo launchctl bootout system/com.clairbrowser.actions-runner` |
| Start it again | `sudo launchctl bootstrap system /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist` |
| Read its logs | `ls -t /Users/clair-runner/actions-runner.noindex/_diag/` (job logs are on GitHub) |
| Work in its folder | `sudo -u clair-runner -i` |

The runner updates itself. It's offline while the Mac sleeps, and after a restart until the disk is unlocked.

## Removing the runner

To take the runner off a Mac, wait until no job is running, then undo the setup in this order. Deleting the account also deletes the engine workspace, so the next engine build, here or on another Mac, compiles from scratch (about 4 hours on an M1 Pro, see [Engine build times](building.md#engine-build-times)).

1. Stop the service and remove the LaunchDaemon:

   ```sh
   sudo launchctl bootout system/com.clairbrowser.actions-runner
   sudo rm /Library/LaunchDaemons/com.clairbrowser.actions-runner.plist
   ```

2. Deregister the runner from GitHub, with a removal token from your account:

   ```sh
   gh api -X POST repos/clairbrowser/clair/actions/runners/remove-token --jq .token
   sudo -u clair-runner -i
   cd ~/actions-runner.noindex && ./config.sh remove --token <token>
   exit
   ```

   If the runner's folder is already gone, delete its registration instead, with the ID from the runners list:

   ```sh
   gh api repos/clairbrowser/clair/actions/runners --jq '.runners[] | "\(.id) \(.name)"'
   gh api -X DELETE repos/clairbrowser/clair/actions/runners/<id>
   ```

3. Delete the account with its home folder, which holds the runner and its workspace, then its group:

   ```sh
   sudo sysadminctl -deleteUser clair-runner
   sudo dseditgroup -o delete clair-runner
   ```

The Time Machine exclusion was on the runner's folder, so it goes with it.
