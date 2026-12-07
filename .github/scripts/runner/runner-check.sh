#!/bin/bash
# Checks the author's self-hosted Mac (task 7.0): its account, toolchain
# versions, the engine workspace, free disk space, and that the runner's folder
# is kept out of Time Machine and Spotlight. runner-check.yml runs it there:
# start it by hand with `gh workflow run runner-check.yml`.
#
#   runner-check.sh
#
# Prints each check in a log group, and an ::error:: line for each that fails.
# Exits 0 when every check passed and 1 when any failed; a command that fails
# unexpectedly stops it, with that command's status. It only reads: it changes
# nothing on the Mac, and only reads the engine workspace. It reads the SDK's
# major version from engine/macos-sdk-major in its own checkout, and finds the
# SDK with that checkout's scripts/engine/macos-sdk.sh.
#
# Environment, as GitHub Actions sets it:
#   GITHUB_WORKSPACE  the checkout whose build/ folder is the engine workspace
#   RUNNER_WORKSPACE  its parent, two levels below the runner's folder
#   RUNNER_TEMP       a folder for the list of dependency files
#   GITHUB_SHA        the commit it checks against, named in a message
#
# For tests only: RUNNER_CHECK_PYTHON replaces Homebrew's Python 3.13.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
sdk_major_file="$root/engine/macos-sdk-major"

if (( $# > 0 )); then
  echo "runner-check: takes no arguments" >&2
  exit 2
fi
for name in GITHUB_WORKSPACE RUNNER_WORKSPACE RUNNER_TEMP GITHUB_SHA; do
  if [[ -z "${!name-}" ]]; then
    echo "runner-check: $name is not set; run it in a GitHub Actions job" >&2
    exit 2
  fi
done

failures=0
fail() { echo "::error::$*"; failures=$((failures + 1)); }
# Succeeds when dotted version $1 is at least $2.
version_at_least() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 0
  }'
}

echo "::group::Machine"
sw_vers
echo "Architecture: $(uname -m)"
echo "CPU: $(sysctl -n machdep.cpu.brand_string)"
echo "Memory: $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"
echo "User: $(whoami)"
# The runner runs as its own standard account, whose primary group
# isn't staff, so jobs can't read the author's files (docs/runner.md).
groups="$(id -Gn)"
echo "Groups: $groups"
for group in admin staff; do
  [[ " $groups " != *" $group "* ]] ||
    fail "The runner's account is in the $group group (docs/runner.md)"
done
echo "::endgroup::"

echo "::group::Xcode"
xcode-select -p
if xcodebuild -version; then
  xcode_version="$(xcodebuild -version | awk 'NR == 1 { print $2 }')"
  version_at_least "$xcode_version" 27.2 || fail "Xcode $xcode_version is older than 27.2"
else
  fail "xcodebuild is not available"
fi
metal="$(xcodebuild -showComponent MetalToolchain 2>&1)"
echo "$metal"
grep -q "Status: installed" <<<"$metal" ||
  fail "The Metal toolchain is not installed (xcodebuild -downloadComponent MetalToolchain)"
echo "::endgroup::"

# The engine builds with the newest released SDK of the major version in
# engine/macos-sdk-major, as engine.yml picks it with macos-sdk.sh. Read from
# this script's own checkout of $GITHUB_SHA, which isn't the engine workspace.
sdk_major="$(tr -d '[:space:]' 2>/dev/null <"$sdk_major_file")" || sdk_major=""
[[ "$sdk_major" =~ ^[0-9]+$ ]] || fail "Can't read engine/macos-sdk-major at $GITHUB_SHA"
echo "::group::macOS SDKs"
# It lists every SDK it finds, in order with this script's own output.
if { found_sdk="$("$root/scripts/engine/macos-sdk.sh" --list "$sdk_major")"; } 2>&1; then
  echo "Engine SDK: $found_sdk"
else
  fail "No macOS $sdk_major SDK found"
fi
echo "::endgroup::"

echo "::group::Python and Homebrew"
# engine.yml builds with Homebrew's Python 3.13: gsutil, which gclient
# runs, supports only Python 3.9 to 3.14 (design Risks).
python="${RUNNER_CHECK_PYTHON:-/opt/homebrew/opt/python@3.13/libexec/bin/python3}"
if [[ -x "$python" ]]; then
  echo "Python $("$python" -c 'import platform; print(platform.python_version())'): $python"
  "$python" -c 'import socks, httplib2' 2>/dev/null ||
    fail "Python 3.13 lacks PySocks or httplib2 ($python -m pip install --break-system-packages PySocks httplib2)"
else
  fail "Python 3.13 is not installed (brew install python@3.13)"
fi
if command -v brew >/dev/null; then
  brew --version | head -1
  # go: the prepare stage needs it to unpack the platform toolchains.
  # cmark-gfm: a release renders its notes with it.
  for formula in go ninja esbuild typescript cmark-gfm; do
    brew list --versions "$formula" || fail "Homebrew formula $formula is not installed"
  done
else
  fail "brew is not on PATH"
fi
# The commands the engine and release jobs call by name. The runner's
# PATH is fixed (scripts/self-hosted-runner.sh), so a tool that only
# the author's own PATH has isn't found here.
for tool in gh jq go ninja esbuild cmark-gfm; do
  command -v "$tool" || fail "$tool is not on the runner's PATH ($PATH)"
done
echo "::endgroup::"

# The engine workspace is the checkout's build/ folder, which outlives
# every job. Only read here.
src="$GITHUB_WORKSPACE/build/src"
echo "::group::Engine workspace"
if [[ -e "$src/.clair_prepared" ]]; then
  # build.sh's configure stage reads and installs esbuild's module
  # with the tree's own Node and npm, so no Node is needed on PATH.
  node_bin="$src/third_party/node/mac_arm64/node-darwin-arm64/bin"
  if node_version="$("$node_bin/node" --version)" &&
      npm_version="$(PATH="$node_bin:$PATH" "$node_bin/npm" --version)"; then
    echo "Tree's Node $node_version, npm $npm_version: $node_bin"
  else
    fail "The tree's Node or npm doesn't run ($node_bin); build.sh's configure stage needs both"
  fi
  # ninja reads the dependency files in the build output on every run,
  # and stops with "Permission denied" when one names a path this
  # account can't enter, as after a runner was moved out of a home
  # folder by hand (docs/runner.md). Without the file, ninja reruns
  # the action that wrote it. A path outside the workspace that
  # exists, such as the SDK's, is fine.
  stale=0
  # Stands in for an escaped space while a file is split into paths.
  # A literal byte, since not every sed reads \x01 in a replacement.
  escaped_space=$'\001'
  if [[ -d "$src/out" ]]; then
    # A scan that fails must not read as "none found".
    list="$RUNNER_TEMP/depfiles"
    find "$src/out" -type f -name '*.d' -print0 >"$list" 2>"$list.errors" ||
      fail "Couldn't list the dependency files in $src/out: $(head -3 "$list.errors")"
    while IFS= read -r -d '' depfile; do
      # Read once, so the read that is checked is the one scanned.
      if ! content="$(cat "$depfile" 2>/dev/null)"; then
        fail "Can't read $depfile"
        continue
      fi
      outside=0
      # One path a line: a space ends a path unless a backslash
      # escapes it, and a target ends in a colon.
      while IFS= read -r named; do
        [[ "$named" == "$GITHUB_WORKSPACE"/* || -e "$named" ]] || outside=$((outside + 1))
      done < <(printf '%s\n' "$content" | sed -e "s/\\\\ /$escaped_space/g" | tr '[:blank:]' '\n' | grep -a '^/' |
               sed -e 's/:$//' | tr "$escaped_space" ' ' | sort -u)
      if (( outside > 0 )); then
        printf '%s\n' "$depfile"
        stale=$((stale + 1))
      fi
    done <"$list"
  fi
  (( stale == 0 )) ||
    fail "$stale dependency file(s) in the build output name a path outside the workspace that isn't reachable; delete them (docs/runner.md)"
  echo "Dependency files naming an unreachable path outside the workspace: $stale"
else
  echo "No prepared engine tree at $src"
fi
echo "::endgroup::"

work_folder="$(dirname "$RUNNER_WORKSPACE")"
runner_folder="$(dirname "$work_folder")"
echo "::group::Disk"
df -h "$work_folder"
free_gb="$(df -g "$work_folder" | awk 'NR == 2 { print $4 }')"
# Warns when engine.yml's free-space check would warn for the next build, with
# the same calculation and values: keep these two in step with its
# FRESH_TREE_GB and RESERVE_GB. A fresh tree grows the workspace to about
# fresh_tree_gb, and reserve_gb should stay free (D11). build/base is an APFS
# clone of build/src and shares its disk space, so it isn't counted.
fresh_tree_gb=50
reserve_gb=30
existing_gb=0
for dir in "$GITHUB_WORKSPACE/build/src" "$GITHUB_WORKSPACE/build/download_cache"; do
  if [[ -d "$dir" ]]; then
    existing_gb=$(( existing_gb + $(du -sg "$dir" | cut -f 1) ))
  fi
done
growth=$(( fresh_tree_gb - existing_gb ))
(( growth > 0 )) || growth=0
echo "Free: $free_gb GB. Workspace: $existing_gb GB. Expected growth: $growth GB. Reserve: $reserve_gb GB."
if (( free_gb - growth < reserve_gb )); then
  echo "::warning::The next engine build would leave about $(( free_gb - growth )) GB free, below the $reserve_gb GB reserve; engine.yml stops a build that falls below 10 GB"
fi
echo "::endgroup::"

echo "::group::Time Machine and Spotlight"
echo "Runner folder: $runner_folder"
tm="$(tmutil isexcluded "$runner_folder")"
echo "$tm"
[[ "$tm" == "[Excluded]"* ]] ||
  fail "Time Machine backs up $runner_folder (tmutil addexclusion $runner_folder)"
# An excluded folder returns no Spotlight results.
indexed="$(mdfind -onlyin "$runner_folder" -count "kMDItemDisplayName == '*'" 2>/dev/null || echo 0)"
echo "Spotlight items: $indexed"
(( indexed == 0 )) ||
  fail "Spotlight indexes $runner_folder (System Settings > Spotlight > Search Privacy)"
echo "::endgroup::"

echo "$failures check(s) failed"
(( failures == 0 )) || exit 1
