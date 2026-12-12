#!/bin/bash
# Sets up, checks and removes the self-hosted Mac runner (docs/runner.md): a
# hidden standard account whose primary group is its own, the GitHub Actions
# runner in its home folder, and a LaunchDaemon that starts it at boot.
#
#   self-hosted-runner.sh setup  [options]   create the account, install the
#                                            runner and start the LaunchDaemon
#   self-hosted-runner.sh status [options]   show the daemon, the runner process
#                                            and GitHub's view of the runner
#   self-hosted-runner.sh remove [options]   stop the daemon, deregister the
#                                            runner, delete the account and group
#
# Options:
#   --account <name>    the runner's account and group (default clair-runner)
#   --name <name>       the runner's name on GitHub (default: this Mac's
#                       LocalHostName)
#   --labels <list>     comma-separated labels besides GitHub's own
#                       (default clair-release)
#   --repo <owner/repo> the repository it runs jobs for (default clairbrowser/clair)
#   --from <folder>     setup only: move this already registered runner, with
#                       its engine workspace, instead of installing a new one.
#                       Stop it first
#   --yes               remove only: don't ask before deleting the account
#   -h, --help          show this help
#
# Run it from an admin account, not with sudo: it uses gh as that account and
# asks for its password once. Removing deletes the engine workspace with the
# account, so the next engine build compiles from scratch.
#
# For tests only: CLAIR_RUNNER_ROOT is prepended to /Users and
# /Library/LaunchDaemons, and CLAIR_RUNNER_WAIT is how many seconds setup waits
# for the runner to come online, and remove for it to stop (default 60).

set -euo pipefail

die() {
  echo "self-hosted-runner: $1" >&2
  exit 1
}

step() {
  printf '\n==> %s\n' "$1"
}

# usage [status]: prints the commands and options, to stdout when asked for with
# --help, otherwise to stderr.
usage() {
  local status="${1:-2}" text
  text="$(sed -n '/^#   self-hosted-runner.sh setup/,/^#   -h, --help/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//')"
  if ((status == 0)); then echo "$text"; else echo "$text" >&2; fi
  exit "$status"
}

(($# >= 1)) || usage
command="$1"
shift
case "$command" in
  setup | status | remove) ;;
  -h | --help) usage 0 ;;
  *) usage ;;
esac

account=clair-runner
name=""
labels=clair-release
repo=clairbrowser/clair
from=""
yes=false
while (($# > 0)); do
  case "$1" in
    --account | --name | --labels | --repo | --from)
      (($# >= 2)) || die "$1 needs a value"
      case "$1" in
        --account) account="$2" ;;
        --name) name="$2" ;;
        --labels) labels="$2" ;;
        --repo) repo="$2" ;;
        --from) from="$2" ;;
      esac
      shift 2
      ;;
    --yes) yes=true; shift ;;
    -h | --help) usage 0 ;;
    *) usage ;;
  esac
done

# Each value ends up in a plist, a jq filter or a command, so allow only plain names.
[[ "$account" =~ ^[a-z][a-z0-9-]{0,30}$ ]] || die "not an account name: $account"
[[ "$labels" =~ ^[A-Za-z0-9._-]+(,[A-Za-z0-9._-]+)*$ ]] || die "not a comma-separated list of labels: $labels"
[[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || die "not a repository: $repo"
[[ -z "$from" || "$command" == setup ]] || die "--from is only for setup"
[[ "$yes" == false || "$command" == remove ]] || die "--yes is only for remove"
if [[ -z "$name" ]]; then
  name="$(scutil --get LocalHostName)" || die "couldn't read this Mac's LocalHostName; pass --name"
fi
[[ "$name" =~ ^[A-Za-z0-9._-]{1,64}$ ]] || die "not a runner name: $name"

owner="$(id -un)"
[[ "$owner" != root ]] || die "run it from an admin account, not with sudo"

root="${CLAIR_RUNNER_ROOT-}"
home="$root/Users/$account"
folder="$home/actions-runner.noindex"
daemon=com.clairbrowser.actions-runner
plist="$root/Library/LaunchDaemons/$daemon.plist"

# Prints "<id> <status> <busy>" for the runner registered under this name, or
# nothing when there is none.
github_runner() {
  gh api "repos/$repo/actions/runners" --paginate \
    --jq ".runners[] | select(.name == \"$name\") | \"\(.id) \(.status) \(.busy)\""
}

refuse_if_busy() {
  local runner
  runner="$(github_runner)" || die "couldn't list $repo's runners (is gh signed in with admin access?)"
  [[ "$runner" != *" true" ]] || die "$name is running a job; try again when it finishes"
}

account_exists() {
  id "$account" >/dev/null 2>&1
}

group_exists() {
  dscl . -read "/Groups/$account" >/dev/null 2>&1
}

# as_account <command>...: runs a command as the account, with its own HOME.
as_account() {
  sudo -H -u "$account" "$@"
}

create_account() {
  step "Creating the $account account"
  group_exists || sudo dseditgroup -o create -r "Clair runner" "$account"
  local gid
  gid="$(dscl . -read "/Groups/$account" PrimaryGroupID | awk '{print $2}')"
  [[ "$gid" =~ ^[0-9]+$ ]] || die "couldn't read the $account group's ID"
  if ! account_exists; then
    # Nobody signs in to the account, so its password is random and thrown away.
    sudo sysadminctl -addUser "$account" -fullName "Clair runner" -GID "$gid" \
      -shell /bin/bash -home "$home" -password "$(openssl rand -base64 32)"
  fi
  # An account left by an interrupted setup is reused, but not one that could
  # read other accounts' files.
  local primary group
  primary="$(dscl . -read "/Users/$account" PrimaryGroupID | awk '{print $2}')"
  [[ "$primary" == "$gid" ]] ||
    die "$account's primary group is $primary, not its own group $gid; pick another --account"
  for group in admin staff; do
    if [[ "$(dsmemberutil checkmembership -U "$account" -G "$group")" != "user is not a member of the group" ]]; then
      die "$account is in the $group group; pick another --account"
    fi
  done
  sudo createhomedir -c -u "$account" >/dev/null
  sudo chown "$account:$account" "$home"
  sudo chmod 750 "$home"
  sudo dscl . -create "/Users/$account" IsHidden 1
  # Lets the admin account read the engine workspace, to write patches.
  sudo dseditgroup -o edit -a "$owner" -t user "$account"
  if as_account /bin/ls "$root/Users/$owner" >/dev/null 2>&1; then
    die "$account can read $root/Users/$owner; its primary group must not be staff"
  fi
  echo "$account can't read $root/Users/$owner"
}

install_runner() {
  step "Downloading the runner"
  local tag body expected work tarball actual token
  tag="$(gh api repos/actions/runner/releases/latest --jq .tag_name)" || die "couldn't find the runner's latest release"
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "unexpected runner release tag: $tag"
  body="$(gh api repos/actions/runner/releases/latest --jq .body)"
  expected="$(sed -n 's/.*<!-- BEGIN SHA osx-arm64 -->\([0-9a-f]\{64\}\)<!-- END SHA osx-arm64 -->.*/\1/p' <<<"$body")"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "the $tag release notes have no osx-arm64 checksum"
  work="$(mktemp -d)"
  # shellcheck disable=SC2064 # The path is fixed now, on purpose.
  trap "rm -rf '$work'" EXIT
  tarball="actions-runner-osx-arm64-${tag#v}.tar.gz"
  gh release download "$tag" --repo actions/runner --pattern "$tarball" --dir "$work"
  actual="$(shasum -a 256 "$work/$tarball" | awk '{print $1}')"
  [[ "$actual" == "$expected" ]] || die "$tarball's checksum doesn't match the release notes"
  echo "$tarball, checksum verified"

  step "Installing and registering the runner"
  as_account mkdir "$folder"
  # The account can't read this account's temporary folder, so the archive goes in on stdin.
  as_account tar -xzf - -C "$folder" <"$work/$tarball"
  token="$(gh api -X POST "repos/$repo/actions/runners/registration-token" --jq .token)" ||
    die "couldn't get a registration token (does gh have admin access to $repo?)"
  as_account /bin/bash -c 'cd "$1" && ./config.sh --unattended --url "$2" --token "$3" --name "$4" --labels "$5" --work _work' \
    _ "$folder" "https://github.com/$repo" "$token" "$name" "$labels"
}

move_runner() {
  step "Moving the runner from $from"
  [[ -f "$from/.runner" && -x "$from/config.sh" ]] || die "$from isn't a configured runner folder"
  ! pgrep -f "$from/bin/Runner" >/dev/null || die "the runner in $from is running; stop it first"
  sudo mv "$from" "$folder"
  echo "moved; ownership changes next, which takes a while for an engine workspace"
  sudo chown -R "$account:$account" "$folder"
  forget_old_folder
}

# ninja reads each action's dependency file from the build output on every run,
# and some actions (V8's inspector protocol generator) write theirs with
# absolute paths, which now name the old folder. When that folder was in a home
# folder the account can't enter, ninja stops with "Permission denied" where a
# missing file would only rerun the action. Without its dependency file ninja
# reruns the action, so the next engine build stays incremental. cargo's
# dependency files under out/ go too; it rebuilds what it can't find.
#
# The workspace holds what third-party build code wrote, and this runs as root,
# so find deletes what it matched itself: no pathname passes through a pipe,
# where one with a newline in it would read as two.
forget_old_folder() {
  local out count dropped=0 records=0
  for out in "$folder"/_work/*/*/build/src/out; do
    [[ -d "$out" ]] || continue
    count="$(sudo find "$out" -type f -name '*.d' -exec grep -qF -- "$from/" {} \; -delete -print0 |
      tr -cd '\0' | wc -c | tr -d ' ')"
    dropped=$((dropped + count))
    # ninja's own records can't be repaired a file at a time.
    count="$(sudo find "$out" -type f \( -name .ninja_deps -o -name .ninja_log \) \
      -exec grep -qF -- "$from/" {} \; -print0 | tr -cd '\0' | wc -c | tr -d ' ')"
    records=$((records + count))
  done
  echo "removed $dropped dependency file(s) that named $from; ninja reruns their actions"
  if ((records > 0)); then
    echo "ninja's own records (.ninja_deps, .ninja_log) name the old folder too"
    echo "compile the first engine from scratch: gh workflow run engine.yml -f ref=<branch> -f clean=true (docs/runner.md)"
  fi
}

configure_runner() {
  step "Setting the runner's environment"
  # config.sh copies the PATH and variables of the shell it ran in, so set them
  # here. The workflows add Homebrew's tools themselves; runner-check.yml looks
  # for brew on PATH.
  as_account /bin/bash -c '
    set -euo pipefail
    cd "$1"
    echo "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" >.path
    echo "LANG=en_US.UTF-8" >.env
    cp bin/runsvc.sh .
    mkdir -p "$2/Library/Logs/actions-runner"
  ' _ "$folder" "$home"
  # The .noindex name keeps it out of Spotlight.
  sudo tmutil addexclusion "$folder"
}

install_daemon() {
  step "Installing and starting the LaunchDaemon"
  local work
  work="$(mktemp -d)"
  # The runner's own service template (bin/actions.runner.plist.template),
  # loaded into the system domain with UserName instead of into a login session
  # the way svc.sh would. SessionCreate gives the release jobs a security
  # session for the keychain they create.
  cat >"$work/$daemon.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$daemon</string>
  <key>ProgramArguments</key>
  <array>
    <string>$folder/runsvc.sh</string>
  </array>
  <key>UserName</key>
  <string>$account</string>
  <key>WorkingDirectory</key>
  <string>$folder</string>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>$home/Library/Logs/actions-runner/stdout.log</string>
  <key>StandardErrorPath</key>
  <string>$home/Library/Logs/actions-runner/stderr.log</string>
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
  plutil -lint "$work/$daemon.plist" >/dev/null || die "the LaunchDaemon's plist isn't valid"
  sudo install -o root -g wheel -m 644 "$work/$daemon.plist" "$plist"
  rm -rf "$work"
  sudo launchctl bootstrap system "$plist"

  step "Waiting for the runner to come online"
  local runner="" waited=0 limit="${CLAIR_RUNNER_WAIT-60}"
  while :; do
    runner="$(github_runner || true)"
    [[ "$runner" != *" online "* ]] || break
    ((waited < limit)) || die "$name isn't online after ${limit}s; see $home/Library/Logs/actions-runner and $folder/_diag"
    sleep 2
    waited=$((waited + 2))
  done
  echo "$name is online. Check it with: gh workflow run runner-check.yml"
}

setup() {
  [[ ! -e "$folder" ]] || die "$folder already exists"
  [[ ! -e "$plist" ]] || die "$plist already exists; remove the runner first"
  local runner
  runner="$(github_runner)" || die "couldn't list $repo's runners (is gh signed in with admin access?)"
  if [[ -n "$from" ]]; then
    from="$(cd "$from" 2>/dev/null && pwd -P)" || die "no folder at $from"
    # Moving keeps the registration, so the name must be the one it has.
    local registered
    registered="$(sed -n 's/.*"agentName": *"\([^"]*\)".*/\1/p' "$from/.runner" 2>/dev/null | head -1)"
    [[ -n "$registered" ]] || die "$from isn't a configured runner folder"
    [[ "$registered" == "$name" ]] || die "$from is registered as $registered; pass --name $registered"
    [[ "$runner" != *" true" ]] || die "$name is running a job; try again when it finishes"
  elif [[ -n "$runner" ]]; then
    die "a runner named $name is already registered; pass --from to move it, or --name to pick another name"
  fi
  sudo -v
  create_account
  if [[ -n "$from" ]]; then
    move_runner
  else
    install_runner
  fi
  configure_runner
  install_daemon
}

status() {
  local runner
  if [[ -e "$plist" ]]; then echo "LaunchDaemon: installed ($plist)"; else echo "LaunchDaemon: not installed"; fi
  if pgrep -u "$account" -f Runner.Listener >/dev/null 2>&1; then echo "Runner process: running as $account"; else echo "Runner process: not running"; fi
  runner="$(github_runner)" || die "couldn't list $repo's runners"
  if [[ -n "$runner" ]]; then
    read -r _ runner_status runner_busy <<<"$runner"
    echo "GitHub: $name is $runner_status, busy: $runner_busy"
  else
    echo "GitHub: no runner named $name"
  fi
}

remove() {
  if [[ "$yes" != true ]]; then
    printf 'This stops the runner, deregisters %s and deletes the %s account with %s, including the engine workspace. Type "remove" to go on: ' "$name" "$account" "$home"
    local answer=""
    read -r answer || true
    [[ "$answer" == remove ]] || die "nothing removed"
  fi
  refuse_if_busy
  sudo -v

  step "Stopping the runner"
  if [[ -e "$plist" ]]; then
    sudo launchctl bootout "system/$daemon" 2>/dev/null || true
    sudo rm -f "$plist"
    echo "removed $plist"
  else
    echo "no LaunchDaemon"
  fi
  local waited=0
  while pgrep -u "$account" -f Runner.Listener >/dev/null 2>&1; do
    ((waited < ${CLAIR_RUNNER_WAIT-60})) || die "the runner is still running as $account; stop it, then run remove again"
    sleep 1
    waited=$((waited + 1))
  done

  step "Deregistering $name"
  local token removed=false runner
  if [[ -f "$folder/.runner" ]]; then
    token="$(gh api -X POST "repos/$repo/actions/runners/remove-token" --jq .token)" || die "couldn't get a removal token"
    if as_account /bin/bash -c 'cd "$1" && ./config.sh remove --token "$2"' _ "$folder" "$token"; then
      removed=true
    fi
  fi
  if [[ "$removed" == false ]]; then
    runner="$(github_runner)" || die "couldn't list $repo's runners"
    if [[ -n "$runner" ]]; then
      gh api -X DELETE "repos/$repo/actions/runners/${runner%% *}" >/dev/null
      echo "deleted $name's registration"
    else
      echo "no runner named $name is registered"
    fi
  fi

  step "Deleting the $account account and group"
  if account_exists; then
    sudo sysadminctl -deleteUser "$account"
  fi
  if group_exists; then
    sudo dseditgroup -o delete "$account"
  fi
  [[ ! -e "$home" ]] || die "$home is still there"
  echo "removed"
}

"$command"
