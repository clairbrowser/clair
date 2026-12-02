#!/bin/bash
# Tests for self-hosted-runner.sh. Run directly: scripts/self-hosted-runner.test.sh
#
# Stand-ins replace sudo (it runs the command as the current user), the account
# tools (dscl, dseditgroup, sysadminctl, createhomedir, id), chown, install,
# tmutil, launchctl, scutil and gh, keeping their state in files under a scratch
# root that CLAIR_RUNNER_ROOT points /Users and /Library/LaunchDaemons at. A
# fake runner archive has a config.sh that registers and deregisters itself with
# the fake gh. Setting up the real runner (docs/runner.md) covers the real tools.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/self-hosted-runner.sh"
work="$(mktemp -d)"
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

check() {
  local description="$1" condition="$2"
  if [[ "$condition" == "pass" ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    failures=$((failures + 1))
    sed 's/^/         /' "$work/out" | tail -15
  fi
}

# expect <description> <command>...: passes when the command succeeds.
expect() {
  local description="$1"
  shift
  if "$@"; then check "$description" pass; else check "$description" fail; fi
}

root="$work/root"
state="$work/state"
stubs="$work/stubs"
mkdir -p "$stubs" "$state"

# The fake runner archive: config.sh registers the runner as offline, or removes
# it, in the fake gh's runner list.
make_archive() {
  local dir="$work/archive"
  rm -rf "$dir"
  mkdir -p "$dir/bin"
  cat >"$dir/config.sh" <<EOF
#!/bin/bash
echo "config.sh \$*" >>"$state/log"
if [[ "\$1" == remove ]]; then
  [[ -z "\${FAKE_REMOVE_FAILS-}" ]] || exit 1
  echo '{"runners":[]}' >"$state/runners.json"
  rm -f .runner
else
  echo '{"runners":[{"id":7,"name":"test-mac","status":"offline","busy":false}]}' >"$state/runners.json"
  echo '{"agentName":"test-mac"}' >.runner
fi
EOF
  echo '#!/bin/bash' >"$dir/bin/runsvc.sh"
  chmod +x "$dir/config.sh" "$dir/bin/runsvc.sh"
  tar -czf "$work/actions-runner-osx-arm64-2.400.0.tar.gz" -C "$dir" .
}
make_archive
sha="$(shasum -a 256 "$work/actions-runner-osx-arm64-2.400.0.tar.gz" | awk '{print $1}')"

stub() {
  cat >"$stubs/$1"
  chmod +x "$stubs/$1"
}

stub sudo <<EOF
#!/bin/bash
echo "sudo \$*" >>"$state/log"
[[ "\$1" != -v ]] || exit 0
while [[ "\$1" == -* ]]; do
  case "\$1" in
    -u) echo "\$2" >"$state/sudo-user"; shift 2 ;;
    *) shift ;;
  esac
done
exec "\$@"
EOF
stub id <<EOF
#!/bin/bash
if [[ "\$1" == -un ]]; then echo "\${FAKE_OWNER-owner}"; exit 0; fi
grep -qx "\$1" "$state/accounts" 2>/dev/null
EOF
stub dscl <<EOF
#!/bin/bash
echo "dscl \$*" >>"$state/log"
case "\$2 \$3" in
  "-read /Groups/"*)
    grep -qx "\${3#/Groups/}" "$state/groups" 2>/dev/null || exit 56
    [[ \$# -lt 4 ]] || echo "PrimaryGroupID: 610"
    ;;
  "-read /Users/"*)
    gid="\$(cat "$state/gid-\${3#/Users/}" 2>/dev/null)" || exit 56
    echo "PrimaryGroupID: \$gid"
    ;;
  "-create "*) ;;
  *) exit 64 ;;
esac
EOF
stub dsmemberutil <<EOF
#!/bin/bash
# checkmembership -U <user> -G <group>; memberships are "<user> <group>" lines.
if grep -qx "\$3 \$5" "$state/memberships" 2>/dev/null; then
  echo "user is a member of the group"
else
  echo "user is not a member of the group"
fi
EOF
stub dseditgroup <<EOF
#!/bin/bash
echo "dseditgroup \$*" >>"$state/log"
name="\${@: -1}"
case "\$2" in
  create) echo "\$name" >>"$state/groups" ;;
  delete) grep -vx "\$name" "$state/groups" >"$state/groups.new"; mv "$state/groups.new" "$state/groups" ;;
esac
EOF
stub sysadminctl <<EOF
#!/bin/bash
echo "sysadminctl \$*" >>"$state/log"
case "\$1" in
  -addUser)
    echo "\$2" >>"$state/accounts"
    while ((\$# > 0)); do [[ "\$1" != -GID ]] || echo "\$2" >"$state/gid-clair-runner"; shift; done
    ;;
  -deleteUser)
    grep -vx "\$2" "$state/accounts" >"$state/accounts.new"; mv "$state/accounts.new" "$state/accounts"
    rm -rf "$root/Users/\$2"
    ;;
esac
EOF
stub createhomedir <<EOF
#!/bin/bash
mkdir -p "$root/Users/\$3"
EOF
for tool in chown tmutil; do
  stub "$tool" <<EOF
#!/bin/bash
echo "$tool \$*" >>"$state/log"
EOF
done
stub install <<EOF
#!/bin/bash
echo "install \$*" >>"$state/log"
cp "\${@: -2:1}" "\${@: -1}"
EOF
stub launchctl <<EOF
#!/bin/bash
echo "launchctl \$*" >>"$state/log"
# Starting the daemon brings the registered runner online.
[[ "\$1" != bootstrap ]] || sed -i '' 's/"offline"/"online"/' "$state/runners.json"
EOF
# No runner process: the Mac running the tests may have a real one.
stub pgrep <<EOF
#!/bin/bash
[[ -n "\${FAKE_RUNNING-}" ]]
EOF
stub scutil <<'EOF'
#!/bin/bash
echo test-mac
EOF
stub gh <<EOF
#!/bin/bash
echo "gh \$*" >>"$state/log"
jq_arg() { while ((\$# > 0)); do [[ "\$1" == --jq ]] && { echo "\$2"; return; }; shift; done; }
case "\$*" in
  "api repos/o/r/actions/runners --paginate --jq "*) jq -r "\$(jq_arg "\$@")" "$state/runners.json" ;;
  "api repos/actions/runner/releases/latest --jq "*) jq -r "\$(jq_arg "\$@")" "$state/release.json" ;;
  "release download v2.400.0 --repo actions/runner --pattern actions-runner-osx-arm64-2.400.0.tar.gz --dir "*)
    cp "$work/actions-runner-osx-arm64-2.400.0.tar.gz" "\${@: -1}/" ;;
  "api -X POST repos/o/r/actions/runners/registration-token --jq .token") echo REGTOKEN ;;
  "api -X POST repos/o/r/actions/runners/remove-token --jq .token") echo REMOVETOKEN ;;
  "api -X DELETE repos/o/r/actions/runners/7") echo '{"runners":[]}' >"$state/runners.json" ;;
  *) exit 1 ;;
esac
EOF

# fresh: an empty Mac with an owner whose home the runner's account can't read.
fresh() {
  rm -rf "$root" "$state"
  mkdir -p "$state" "$root/Users/owner" "$root/Library/LaunchDaemons"
  chmod 000 "$root/Users/owner"
  echo '{"runners":[]}' >"$state/runners.json"
  jq -n --arg sha "$sha" '{tag_name: "v2.400.0", body: "- actions-runner-osx-arm64-2.400.0.tar.gz <!-- BEGIN SHA osx-arm64 -->\($sha)<!-- END SHA osx-arm64 -->"}' >"$state/release.json"
}

run() {
  PATH="$stubs:$PATH" CLAIR_RUNNER_ROOT="$root" CLAIR_RUNNER_WAIT=4 "$script" "$@" --repo o/r >"$work/out" 2>&1 </dev/null
}

folder="$root/Users/clair-runner/actions-runner.noindex"
plist="$root/Library/LaunchDaemons/com.clairbrowser.actions-runner.plist"

# A new runner.
fresh
expect "setup installs a new runner" run setup
expect "creates the account with its own group as its primary group" \
  grep -q -- '^sysadminctl -addUser clair-runner -fullName Clair runner -GID 610 -shell /bin/bash -home '"$root"'/Users/clair-runner -password ' "$state/log"
expect "hides the account" grep -qx 'dscl . -create /Users/clair-runner IsHidden 1' "$state/log"
expect "adds the owner to the account's group" grep -qx 'dseditgroup -o edit -a owner -t user clair-runner' "$state/log"
expect "registers the runner with its name, labels and work folder" \
  grep -qx 'config.sh --unattended --url https://github.com/o/r --token REGTOKEN --name test-mac --labels clair-release --work _work' "$state/log"
expect "gives the runner a fixed PATH" \
  grep -qx '/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin' "$folder/.path"
expect "copies the service script and makes the log folder" \
  test -x "$folder/runsvc.sh" -a -d "$root/Users/clair-runner/Library/Logs/actions-runner"
expect "excludes the runner from Time Machine" grep -qx "tmutil addexclusion $folder" "$state/log"
expect "installs the LaunchDaemon as root" grep -q "^install -o root -g wheel -m 644 .* $plist\$" "$state/log"
expect "the LaunchDaemon is a valid plist" plutil -lint -s "$plist"
expect "the LaunchDaemon runs the service script as the account, in a security session" \
  test "$(plutil -extract UserName raw "$plist")/$(plutil -extract ProgramArguments.0 raw "$plist")/$(plutil -extract SessionCreate raw "$plist")" \
  = "clair-runner/$folder/runsvc.sh/true"
expect "starts the LaunchDaemon" grep -qx "launchctl bootstrap system $plist" "$state/log"
expect "waits until the runner is online" grep -q 'test-mac is online' "$work/out"

if run setup; then check "refuses a second setup" fail; else
  grep -q 'already exists' "$work/out" && check "refuses a second setup" pass || check "refuses a second setup" fail
fi

run status
if grep -q 'LaunchDaemon: installed' "$work/out" && grep -q 'GitHub: test-mac is online, busy: false' "$work/out"; then
  check "status reports the daemon and the runner's state on GitHub" pass
else
  check "status reports the daemon and the runner's state on GitHub" fail
fi

# Removing it.
: >"$state/log"
expect "remove takes it all away" run remove --yes
expect "stops the LaunchDaemon and deletes it" \
  test "$(grep -cx "launchctl bootout system/com.clairbrowser.actions-runner" "$state/log")" = 1 -a ! -e "$plist"
expect "deregisters the runner with a removal token" grep -qx 'config.sh remove --token REMOVETOKEN' "$state/log"
expect "deletes the account and its home folder" test ! -e "$root/Users/clair-runner" -a ! -s "$state/accounts"
expect "deletes the group" test ! -s "$state/groups"

# Removing when the runner's folder is gone: the registration goes through the API.
fresh
run setup
rm -rf "$folder"
expect "remove deletes the registration through the API when the folder is gone" run remove --yes
expect "uses the runner's ID" grep -qx 'gh api -X DELETE repos/o/r/actions/runners/7' "$state/log"

fresh
run setup
FAKE_REMOVE_FAILS=1 run remove --yes
expect "falls back to the API when config.sh remove fails" grep -qx 'gh api -X DELETE repos/o/r/actions/runners/7' "$state/log"

# Asking first.
fresh
run setup
if run remove; then check "remove asks first and stops without a yes" fail; else
  if grep -q 'nothing removed' "$work/out" && test -e "$plist"; then
    check "remove asks first and stops without a yes" pass
  else
    check "remove asks first and stops without a yes" fail
  fi
fi

# A busy runner.
sed -i '' 's/"busy":false/"busy":true/' "$state/runners.json"
if run remove --yes; then check "refuses to remove a runner that is running a job" fail; else
  grep -q 'running a job' "$work/out" && check "refuses to remove a runner that is running a job" pass ||
    check "refuses to remove a runner that is running a job" fail
fi

fresh
run setup
if FAKE_RUNNING=1 run remove --yes; then check "remove stops when the runner doesn't stop" fail; else
  if grep -q 'still running as clair-runner' "$work/out" && [[ -e "$root/Users/clair-runner" ]] && ! grep -q 'config.sh remove' "$state/log"; then
    check "remove stops when the runner doesn't stop, before deregistering it" pass
  else
    check "remove stops when the runner doesn't stop, before deregistering it" fail
  fi
fi

# Moving an existing runner.
fresh
old="$work/old-runner"
rm -rf "$old"
mkdir -p "$old/bin" "$old/_work/clair/clair/build"
echo '{"agentName":"test-mac"}' >"$old/.runner"
printf '#!/bin/bash\necho "config.sh $*" >>"%s/log"\n' "$state" >"$old/config.sh"
echo '#!/bin/bash' >"$old/bin/runsvc.sh"
chmod +x "$old/config.sh" "$old/bin/runsvc.sh"
echo workspace >"$old/_work/clair/clair/build/engine_key"
# Dependency files in the build output: one names the old folder, as V8's
# inspector generator writes its own, and one has only relative paths.
old_path="$(cd "$old" && pwd -P)"
gen="_work/clair/clair/build/src/out/Default/gen"
mkdir -p "$old/$gen"
echo "gen/protocol.h: $old_path/_work/clair/clair/build/src/v8/Forward_h.template" >"$old/$gen/absolute.d"
echo "gen/other.h: ../../third_party/other.template" >"$old/$gen/relative.d"
echo "$old_path/elsewhere.txt" >"$old/$gen/not-a-depfile.txt"
# A planted pathname with a newline in it, which read line by line would name a
# file outside the workspace.
victim="$work/victim"
mkdir -p "$victim"
echo keep >"$victim/notes.d"
planted="$old/$gen/missing"$'\n'"$victim"
mkdir -p "$planted"
echo "x: $old_path/y" >"$planted/notes.d"
echo '{"runners":[{"id":7,"name":"test-mac","status":"offline","busy":false}]}' >"$state/runners.json"
expect "setup --from moves a registered runner" run setup --from "$old"
expect "keeps the engine workspace" test "$(cat "$folder/_work/clair/clair/build/engine_key" 2>/dev/null)" = workspace
expect "removes the dependency files that name the old folder" test ! -e "$folder/$gen/absolute.d"
expect "keeps the other dependency files and build output" test -f "$folder/$gen/relative.d" -a -f "$folder/$gen/not-a-depfile.txt"
expect "says how many it removed" grep -q "removed 2 dependency file(s) that named $old_path" "$work/out"
expect "removes a matching file whose pathname has a newline in it" test ! -e "$folder/$gen/missing"$'\n'"$victim/notes.d"
expect "and deletes nothing outside the workspace through that name" test "$(cat "$victim/notes.d" 2>/dev/null)" = keep
expect "asks for no clean build when ninja's own records don't name the old folder" bash -c "! grep -q 'clean=true' '$work/out'"
expect "neither downloads nor registers a runner" bash -c "! grep -qE 'release download|registration-token|^config.sh' '$state/log'"
expect "hands the folder to the account" grep -qx "chown -R clair-runner:clair-runner $folder" "$state/log"

fresh
rm -rf "$old"
mkdir -p "$old/bin" "$old/_work/clair/clair/build/src/out/Default"
echo '{"agentName":"test-mac"}' >"$old/.runner"
printf '#!/bin/bash\n' >"$old/config.sh"
echo '#!/bin/bash' >"$old/bin/runsvc.sh"
chmod +x "$old/config.sh" "$old/bin/runsvc.sh"
echo "$old_path/_work/clair/clair/build/src/a.h" >"$old/_work/clair/clair/build/src/out/Default/.ninja_deps"
echo '{"runners":[{"id":7,"name":"test-mac","status":"offline","busy":false}]}' >"$state/runners.json"
expect "setup --from moves a runner whose ninja records name the old folder" run setup --from "$old"
expect "then asks for the first engine to be compiled from scratch" grep -q "name the old folder too" "$work/out"
expect "and gives the command" grep -q 'engine.yml -f ref=<branch> -f clean=true' "$work/out"
expect "leaves ninja's records in place" test -f "$folder/_work/clair/clair/build/src/out/Default/.ninja_deps"

fresh
rm -rf "$old"
mkdir -p "$old"
echo '{"agentName": "other-mac"}' >"$old/.runner"
if run setup --from "$old"; then
  check "refuses to move a runner registered under another name, before changing anything" fail
elif grep -q "registered as other-mac; pass --name other-mac" "$work/out" && [[ -e "$old/.runner" ]] && ! grep -q '^sudo' "$state/log"; then
  check "refuses to move a runner registered under another name, before changing anything" pass
else
  check "refuses to move a runner registered under another name, before changing anything" fail
fi

fresh
echo '{"runners":[{"id":7,"name":"test-mac","status":"offline","busy":false}]}' >"$state/runners.json"
if run setup; then check "refuses a new runner under a name that is already registered" fail; else
  grep -q 'already registered' "$work/out" && check "refuses a new runner under a name that is already registered" pass ||
    check "refuses a new runner under a name that is already registered" fail
fi

# Safety checks.
fresh
chmod 755 "$root/Users/owner"
if run setup; then check "stops when the account can read the owner's home" fail; else
  grep -q "can read $root/Users/owner" "$work/out" && check "stops when the account can read the owner's home" pass ||
    check "stops when the account can read the owner's home" fail
fi

fresh
jq '.body = "- actions-runner-osx-arm64-2.400.0.tar.gz <!-- BEGIN SHA osx-arm64 -->'"$(printf '0%.0s' {1..64})"'<!-- END SHA osx-arm64 -->"' \
  "$state/release.json" >"$state/release.new" && mv "$state/release.new" "$state/release.json"
if run setup; then check "refuses a runner archive whose checksum doesn't match" fail; else
  if grep -q "checksum doesn't match" "$work/out" && ! grep -q '^config.sh' "$state/log"; then
    check "refuses a runner archive whose checksum doesn't match" pass
  else
    check "refuses a runner archive whose checksum doesn't match" fail
  fi
fi

# An existing account is reused only when it can't read other accounts' files.
fresh
echo clair-runner >"$state/accounts"
echo clair-runner >"$state/groups"
echo 610 >"$state/gid-clair-runner"
expect "setup reuses an account an interrupted setup left" run setup
expect "without creating it again" bash -c "! grep -q 'sysadminctl -addUser' '$state/log'"

fresh
echo clair-runner >"$state/accounts"
echo 20 >"$state/gid-clair-runner"
if run setup; then check "refuses an existing account whose primary group isn't its own" fail; else
  if grep -q "primary group is 20" "$work/out" && ! grep -qE '^(tmutil|launchctl)' "$state/log"; then
    check "refuses an existing account whose primary group isn't its own" pass
  else
    check "refuses an existing account whose primary group isn't its own" fail
  fi
fi

for group in admin staff; do
  fresh
  echo clair-runner >"$state/accounts"
  echo 610 >"$state/gid-clair-runner"
  echo "clair-runner $group" >"$state/memberships"
  if run setup; then check "refuses an existing account in $group" fail; else
    grep -q "is in the $group group" "$work/out" && check "refuses an existing account in $group" pass ||
      check "refuses an existing account in $group" fail
  fi
done

fresh
if FAKE_OWNER=root run setup; then check "refuses to run as root" fail; else check "refuses to run as root" pass; fi

for args in --help -h "remove --help"; do
  fresh
  # shellcheck disable=SC2086 # Each case is several words on purpose.
  if PATH="$stubs:$PATH" CLAIR_RUNNER_ROOT="$root" "$script" $args >"$work/out" 2>"$work/err" &&
    grep -q 'self-hosted-runner.sh setup' "$work/out" && [[ ! -s "$work/err" && ! -s "$state/log" ]]; then
    check "$args prints the usage to stdout and succeeds" pass
  else
    check "$args prints the usage to stdout and succeeds" fail
  fi
done

if PATH="$stubs:$PATH" "$script" >"$work/out" 2>"$work/err"; then
  check "no arguments prints the usage to stderr and fails" fail
elif [[ $? -eq 2 ]] && grep -q 'self-hosted-runner.sh setup' "$work/err" && [[ ! -s "$work/out" ]]; then
  check "no arguments prints the usage to stderr and fails" pass
else
  check "no arguments prints the usage to stderr and fails" fail
fi

for args in "setup --account Bad" "setup --account a/b" "setup --labels a,,b" "setup --name a<b" "remove --from x" "setup --yes" "frobnicate"; do
  fresh
  # shellcheck disable=SC2086 # Each case is several words on purpose.
  if run $args; then check "refuses: $args" fail; else
    if [[ ! -s "$state/log" ]]; then check "refuses: $args" pass; else check "refuses: $args" fail; fi
  fi
done

echo
if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
