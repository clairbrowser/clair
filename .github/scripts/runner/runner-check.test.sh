#!/bin/bash
# Tests for runner-check.sh. It runs from a copy of its checkout (with
# macos-sdk.sh and engine/macos-sdk-major), against a scratch runner folder
# with an engine workspace, and fake commands for everything it asks the Mac:
# sw_vers, uname, sysctl, whoami, id, xcode-select, xcodebuild, brew, df,
# tmutil, mdfind, and the tools it looks for on PATH. SDKs are real folders with
# SDKSettings.plist files, read with PlistBuddy. Each fake records how it was
# called, so the tests can check that the script only reads.

set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
work="$(mktemp -d)"
work="$(cd "$work" && pwd -P)"
trap 'chmod -R u+rwX "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

# The checkout runner-check.yml makes: just these files.
checkout="$work/checkout"
mkdir -p "$checkout/.github/scripts/runner" "$checkout/scripts/engine" "$checkout/engine"
cp "$root/.github/scripts/runner/runner-check.sh" "$checkout/.github/scripts/runner/"
cp "$root/scripts/engine/macos-sdk.sh" "$checkout/scripts/engine/"
echo 26 >"$checkout/engine/macos-sdk-major"
script="$checkout/.github/scripts/runner/runner-check.sh"

# The runner's folders, as GitHub Actions lays them out.
runner="$work/runner.noindex"
runner_workspace="$runner/_work/clair"
workspace="$runner_workspace/clair"
src="$workspace/build/src"
temp="$runner/_work/_temp"
mkdir -p "$temp"
sha=0123456789abcdef0123456789abcdef01234567

# SDKs: Xcode's 27.2, and the Command Line Tools' 26.5 and 27.2.
developer="$work/Xcode.app/Contents/Developer"
xcode_sdks="$developer/Platforms/MacOSX.platform/Developer/SDKs"
clt="$work/CommandLineTools"
sdk() {
  mkdir -p "$1/$2"
  /usr/libexec/PlistBuddy -c "Add :Version string $3" "$1/$2/SDKSettings.plist" >/dev/null
}
sdk "$xcode_sdks" MacOSX.sdk 27.2
sdk "$clt/SDKs" MacOSX26.5.sdk 26.5
sdk "$clt/SDKs" MacOSX27.2.sdk 27.2

# A prepared tree, with its own Node and npm, and build output whose
# dependency files name paths inside the workspace, an escaped space, and
# paths outside it that exist.
node_bin="$src/third_party/node/mac_arm64/node-darwin-arm64/bin"
mkdir -p "$node_bin" "$src/out/Default/obj" "$src/out/Default/gen" "$workspace/build/download_cache"
touch "$src/.clair_prepared"
cat >"$node_bin/node" <<'FAKE'
#!/bin/bash
[[ "${FAKE_NODE-}" != broken ]] || { echo "dyld: Library not loaded" >&2; exit 1; }
echo v24.12.0
FAKE
# npm is a Node script: it needs the tree's node first on PATH.
cat >"$node_bin/npm" <<'FAKE'
#!/bin/bash
[[ "$(command -v node)" == "$(dirname "$0")/node" ]] || { echo "env: node: No such file or directory" >&2; exit 127; }
echo 11.6.2
FAKE
chmod +x "$node_bin/node" "$node_bin/npm"
printf '%s\n' "obj/a.o: $src/a.h $src/with\\ space/b.h /usr/bin/true \\" "  ../../c.h /bin/sh" >"$src/out/Default/obj/a.d"
printf '%s\n' "gen/x.json: $workspace/build/src/tools/x.py" >"$src/out/Default/gen/x.d"

python="$work/python3"
cat >"$python" <<'FAKE'
#!/bin/bash
printf 'python %s\n' "$*" >>"$FAKE_LOG"
case "$2" in
  *platform*) echo 3.13.18 ;;
  *socks*) [[ "${FAKE_PY_MODULES-yes}" == yes ]] || { echo "ModuleNotFoundError: No module named 'socks'" >&2; exit 1; } ;;
  *) exit 9 ;;
esac
FAKE
chmod +x "$python"

bin="$work/bin"
mkdir "$bin"
# fake <name> <body>: a command that records its arguments, then runs <body>.
fake() {
  printf '#!/bin/bash\nprintf "%%s\\n" %q"${*:+ $*}" >>"$FAKE_LOG"\n%s\n' "$1" "$2" >"$bin/$1"
  chmod +x "$bin/$1"
}
fake sw_vers 'printf "ProductName:\t\tmacOS\nProductVersion:\t\t27.2.1\nBuildVersion:\t\t26B131\n"'
fake uname '[[ "$*" == -m ]] || exit 9; echo arm64'
fake sysctl 'case "$*" in
  "-n machdep.cpu.brand_string") echo "Apple M1 Pro" ;;
  "-n hw.memsize") echo 34359738368 ;;
  *) exit 9 ;;
esac'
fake whoami 'echo clair-runner'
fake id '[[ "$*" == -Gn ]] || exit 9; echo "${FAKE_GROUPS:-clair-runner everyone localaccounts}"'
fake xcode-select '[[ "$*" == -p ]] || exit 9; echo "$FAKE_DEVELOPER"'
fake xcodebuild 'case "$*" in
  -version)
    [[ "${FAKE_XCODE-}" != missing ]] || { echo "xcode-select: error: tool xcodebuild requires Xcode" >&2; exit 1; }
    printf "Xcode %s\nBuild version 27B52\n" "${FAKE_XCODE:-27.2}" ;;
  "-showComponent MetalToolchain")
    printf "Build Version: 27B47\nStatus: %s\n" "${FAKE_METAL:-installed}" ;;
  *) exit 9 ;;
esac'
fake brew 'case "$*" in
  --version) printf "Homebrew 7.0.16\nHomebrew/homebrew-core (git revision 1)\n" ;;
  "list --versions "*)
    [[ " ${FAKE_BREW_MISSING-} " != *" $3 "* ]] || exit 1
    echo "$3 1.0" ;;
  *) exit 9 ;;
esac'
fake df 'case "$1" in
  -h) printf "Filesystem      Size    Used   Avail Capacity  Mounted on\n/dev/disk3s1   460Gi   384Gi    %sGi    90%%   /System/Volumes/Data\n" "${FAKE_FREE_GB:-100}" ;;
  -g) printf "Filesystem 1G-blocks Used Available Capacity  Mounted on\n/dev/disk3s1 460 384 %s 90%%   /System/Volumes/Data\n" "${FAKE_FREE_GB:-100}" ;;
  *) exit 9 ;;
esac'
# du -sg: the tree takes FAKE_SRC_GB and the downloads cache FAKE_CACHE_GB.
fake du '[[ "$1" == -sg && $# == 2 ]] || exit 9
case "$2" in
  */build/src) printf "%s\t%s\n" "${FAKE_SRC_GB:-40}" "$2" ;;
  */build/download_cache) printf "%s\t%s\n" "${FAKE_CACHE_GB:-5}" "$2" ;;
  *) exit 9 ;;
esac'
fake tmutil '[[ "$1" == isexcluded && $# == 2 ]] || exit 9
if [[ "${FAKE_TM:-excluded}" == excluded ]]; then echo "[Excluded]  $2"; else echo "[Included]  $2"; fi'
fake mdfind '[[ "$1 $3 $4" == "-onlyin -count kMDItemDisplayName == '"'"'*'"'"'" ]] || exit 9
[[ "${FAKE_SPOTLIGHT-0}" != fail ]] || exit 1
echo "${FAKE_SPOTLIGHT:-0}"'
for tool in gh jq go ninja esbuild cmark-gfm; do
  fake "$tool" 'exit 9'
done

# run [VAR=value...] [-- <argument>...]: runs the script as the runner would,
# keeping its exit status in $status and its output in out, which has stdout
# and stderr together, as the job's log does.
run() {
  local vars=()
  while (( $# > 0 )) && [[ "$1" != -- ]]; do vars+=("$1"); shift; done
  [[ "${1-}" != -- ]] || shift
  : >"$work/log"
  status=0
  env -i HOME="$HOME" PATH="$bin:/usr/bin:/bin:/usr/sbin:/sbin" FAKE_LOG="$work/log" \
    FAKE_DEVELOPER="$developer" MACOS_SDK_CLT_DIR="$clt" RUNNER_CHECK_PYTHON="$python" \
    GITHUB_WORKSPACE="$workspace" RUNNER_WORKSPACE="$runner_workspace" RUNNER_TEMP="$temp" GITHUB_SHA="$sha" \
    ${vars[@]+"${vars[@]}"} "$script" "$@" >"$work/out" 2>&1 || status=$?
}

check() {
  local name="$1" expected="$2"
  if [[ "$status" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $status, expected $expected"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

# check_line <name> <line>: the output has exactly this line.
check_line() {
  local name="$1" line="$2"
  if grep -qxF -- "$line" "$work/out"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: no line '$line' in:"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

check_no_line() {
  local name="$1" pattern="$2"
  if ! grep -qF -- "$pattern" "$work/out"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: found '$pattern' in:"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

# check_errors <name> <count>: the number of ::error:: lines, and the count it
# reports, are both <count>.
check_errors() {
  local name="$1" expected="$2" count
  count="$(grep -c '^::error::' "$work/out")"
  if [[ "$count" == "$expected" ]] && grep -qxF "$expected check(s) failed" "$work/out"; then
    echo "ok       $name"
  else
    echo "FAIL     $name: $count error(s), expected $expected:"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

# snapshot: every file under the runner's folder and the SDKs, with its size,
# modification time and permissions, except the temporary folder.
snapshot() {
  find "$runner" "$work/Xcode.app" "$clt" "$checkout" -path "$temp" -prune -o -print0 |
    xargs -0 stat -f '%N %z %m %p' | LC_ALL=C sort
}

# --- Everything in order ----------------------------------------------------

before="$(snapshot)"
run
check "a healthy runner passes" 0
expected="::group::Machine
ProductName:		macOS
ProductVersion:		27.2.1
BuildVersion:		26B131
Architecture: arm64
CPU: Apple M1 Pro
Memory: 32 GB
User: clair-runner
Groups: clair-runner everyone localaccounts
::endgroup::
::group::Xcode
$developer
Xcode 27.2
Build version 27B52
Build Version: 27B47
Status: installed
::endgroup::
::group::macOS SDKs
27.2  $xcode_sdks/MacOSX.sdk
26.5  $clt/SDKs/MacOSX26.5.sdk
27.2  $clt/SDKs/MacOSX27.2.sdk
macOS SDK 26.5: $clt/SDKs/MacOSX26.5.sdk
Engine SDK: $clt/SDKs/MacOSX26.5.sdk
::endgroup::
::group::Python and Homebrew
Python 3.13.18: $python
Homebrew 7.0.16
go 1.0
ninja 1.0
esbuild 1.0
typescript 1.0
cmark-gfm 1.0
$bin/gh
$bin/jq
$bin/go
$bin/ninja
$bin/esbuild
$bin/cmark-gfm
::endgroup::
::group::Engine workspace
Tree's Node v24.12.0, npm 11.6.2: $node_bin
Dependency files naming an unreachable path outside the workspace: 0
::endgroup::
::group::Disk
Filesystem      Size    Used   Avail Capacity  Mounted on
/dev/disk3s1   460Gi   384Gi    100Gi    90%   /System/Volumes/Data
Free: 100 GB. Workspace: 45 GB. Expected growth: 5 GB. Reserve: 30 GB.
::endgroup::
::group::Time Machine and Spotlight
Runner folder: $runner
[Excluded]  $runner
Spotlight items: 0
::endgroup::
0 check(s) failed"
if [[ "$(cat "$work/out")" == "$expected" ]]; then
  echo "ok       it prints every check, as the workflow's inline steps did"
else
  echo "FAIL     its output differs:"
  diff <(printf '%s\n' "$expected") "$work/out"
  failures=$((failures + 1))
fi

# It only reads: the workspace, the SDKs and its checkout are unchanged, and
# every command it ran only asks.
if [[ "$(snapshot)" == "$before" ]]; then
  echo "ok       it changes no file"
else
  echo "FAIL     files changed:"
  diff <(printf '%s\n' "$before") <(snapshot)
  failures=$((failures + 1))
fi
allowed="brew --version
brew list --versions cmark-gfm
brew list --versions esbuild
brew list --versions go
brew list --versions ninja
brew list --versions typescript
df -g $runner/_work
df -h $runner/_work
du -sg $workspace/build/download_cache
du -sg $src
id -Gn
mdfind -onlyin $runner -count kMDItemDisplayName == '*'
python -c import platform; print(platform.python_version())
python -c import socks, httplib2
sw_vers
sysctl -n hw.memsize
sysctl -n machdep.cpu.brand_string
tmutil isexcluded $runner
uname -m
whoami
xcode-select -p
xcodebuild -showComponent MetalToolchain
xcodebuild -version"
if [[ "$(LC_ALL=C sort -u "$work/log")" == "$allowed" ]]; then
  echo "ok       it runs only commands that read"
else
  echo "FAIL     it ran other commands:"
  diff <(printf '%s\n' "$allowed") <(LC_ALL=C sort -u "$work/log")
  failures=$((failures + 1))
fi

# --- The account -------------------------------------------------------------

run FAKE_GROUPS="clair-runner staff admin everyone"
check "an account in admin and staff fails" 1
check_line "it names admin" "::error::The runner's account is in the admin group (docs/runner.md)"
check_line "it names staff" "::error::The runner's account is in the staff group (docs/runner.md)"
check_errors "both count" 2
run FAKE_GROUPS="clair-runner staffers administrators"
check "groups whose names only contain admin or staff pass" 0

# --- Xcode -------------------------------------------------------------------

run FAKE_XCODE=27.1
check "Xcode 27.1 fails" 1
check_line "it says Xcode is too old" "::error::Xcode 27.1 is older than 27.2"
run FAKE_XCODE=27.2.1
check "Xcode 27.2.1 passes" 0
run FAKE_XCODE=28.0
check "Xcode 28.0 passes" 0
run FAKE_XCODE=missing
check "no xcodebuild fails" 1
check_line "it says xcodebuild is missing" "::error::xcodebuild is not available"
check_errors "only that fails" 1
run FAKE_METAL="not installed"
check "no Metal toolchain fails" 1
check_line "it says how to install it" "::error::The Metal toolchain is not installed (xcodebuild -downloadComponent MetalToolchain)"

# --- The SDK -------------------------------------------------------------------

echo 25 >"$checkout/engine/macos-sdk-major"
run
check "no SDK of the engine's major version fails" 1
check_line "it names the major version" "::error::No macOS 25 SDK found"
check_line "it still lists the SDKs" "26.5  $clt/SDKs/MacOSX26.5.sdk"
check_no_line "it names no engine SDK" "Engine SDK:"
check_errors "only that fails" 1
echo 27 >"$checkout/engine/macos-sdk-major"
run
check "the major version comes from the checkout" 0
check_line "the newest 27 is the engine SDK" "Engine SDK: $clt/SDKs/MacOSX27.2.sdk"
echo "not a version" >"$checkout/engine/macos-sdk-major"
run
check "an unreadable major version fails" 1
check_line "it says it can't read the file" "::error::Can't read engine/macos-sdk-major at $sha"
check_line "and that no SDK was found" "::error::No macOS notaversion SDK found"
rm "$checkout/engine/macos-sdk-major"
run
check "a missing major version file fails" 1
check_line "it says it can't read the missing file" "::error::Can't read engine/macos-sdk-major at $sha"
echo 26 >"$checkout/engine/macos-sdk-major"

# --- Python and Homebrew -----------------------------------------------------

run RUNNER_CHECK_PYTHON="$work/no-python"
check "no Python 3.13 fails" 1
check_line "it says how to install it" "::error::Python 3.13 is not installed (brew install python@3.13)"
run FAKE_PY_MODULES=no
check "Python without PySocks and httplib2 fails" 1
check_line "it says how to install them" "::error::Python 3.13 lacks PySocks or httplib2 ($python -m pip install --break-system-packages PySocks httplib2)"
run FAKE_BREW_MISSING="typescript go"
check "missing formulas fail" 1
check_line "it names typescript" "::error::Homebrew formula typescript is not installed"
check_line "it names go" "::error::Homebrew formula go is not installed"
check_errors "each counts" 2
mv "$bin/brew" "$work/brew"
run
check "no brew fails" 1
check_line "it says brew isn't on PATH" "::error::brew is not on PATH"
mv "$work/brew" "$bin/brew"
mv "$bin/ninja" "$work/ninja"
run
check "a tool missing from PATH fails" 1
check_line "it names the tool and the PATH" "::error::ninja is not on the runner's PATH ($bin:/usr/bin:/bin:/usr/sbin:/sbin)"
check_errors "only that fails" 1
mv "$work/ninja" "$bin/ninja"

# --- The engine workspace ----------------------------------------------------

run FAKE_NODE=broken
check "a tree whose Node doesn't run fails" 1
check_line "it names the tree's Node" "::error::The tree's Node or npm doesn't run ($node_bin); build.sh's configure stage needs both"

# A file that names an unreachable folder outside the workspace, as after a
# move by hand, with an escaped space; and one naming a path that exists.
printf '%s\n' "gen/y.json: /Users/nobody-here/old\\ runner/_work/clair/clair/build/src/y.py \\" "  /usr/bin/true" >"$src/out/Default/gen/y.d"
before="$(snapshot)"
run
check "a stale dependency file fails" 1
check_line "it lists the file" "$src/out/Default/gen/y.d"
check_line "it says how many and what to do" "::error::1 dependency file(s) in the build output name a path outside the workspace that isn't reachable; delete them (docs/runner.md)"
check_line "it counts them" "Dependency files naming an unreachable path outside the workspace: 1"
check_no_line "files naming only the workspace and existing paths aren't listed" "$src/out/Default/obj/a.d"
if [[ "$(snapshot)" == "$before" ]]; then
  echo "ok       it leaves the stale file where it is"
else
  echo "FAIL     files changed"
  failures=$((failures + 1))
fi
rm "$src/out/Default/gen/y.d"

chmod 000 "$src/out/Default/gen/x.d"
run
check "an unreadable dependency file fails" 1
check_line "it names it" "::error::Can't read $src/out/Default/gen/x.d"
chmod 644 "$src/out/Default/gen/x.d"

chmod 000 "$src/out/Default/obj"
run
check "a build output it can't list fails" 1
if grep -q "^::error::Couldn't list the dependency files in $src/out: .*Permission denied" "$work/out"; then
  echo "ok       it says it couldn't list them, with find's error"
else
  echo "FAIL     no listing error in:"
  cat "$work/out"
  failures=$((failures + 1))
fi
chmod 755 "$src/out/Default/obj"

mv "$src/out" "$work/out-dir"
run
check "a prepared tree without build output passes" 0
check_line "it counts no dependency files" "Dependency files naming an unreachable path outside the workspace: 0"
mv "$work/out-dir" "$src/out"

rm "$src/.clair_prepared"
run FAKE_NODE=broken
check "without a prepared tree, its Node isn't checked" 0
check_line "it says there's no prepared tree" "No prepared engine tree at $src"
touch "$src/.clair_prepared"

# --- Disk, Time Machine and Spotlight -----------------------------------------

# The workspace takes 45 GB by default, so the next build grows it by 5.
run FAKE_FREE_GB=50
check "50 GB free with a workspace passes" 0
check_line "it shows the calculation" "Free: 50 GB. Workspace: 45 GB. Expected growth: 5 GB. Reserve: 30 GB."
check_no_line "it doesn't warn" "::warning::"
run FAKE_FREE_GB=35
check_no_line "leaving exactly the reserve doesn't warn" "::warning::"
run FAKE_FREE_GB=34
check "too little space for the next build only warns" 0
check_line "it warns" "::warning::The next engine build would leave about 29 GB free, below the 30 GB reserve; engine.yml stops a build that falls below 10 GB"
# A fresh tree grows the workspace by the whole 50 GB.
run FAKE_FREE_GB=79 FAKE_SRC_GB=0 FAKE_CACHE_GB=0
check_line "a fresh tree with 79 GB free warns" "::warning::The next engine build would leave about 29 GB free, below the 30 GB reserve; engine.yml stops a build that falls below 10 GB"
run FAKE_FREE_GB=80 FAKE_SRC_GB=0 FAKE_CACHE_GB=0
check_no_line "a fresh tree with 80 GB free doesn't warn" "::warning::"
# A workspace past 50 GB expects no growth.
run FAKE_FREE_GB=30 FAKE_SRC_GB=55
check_line "a workspace past 50 GB expects no growth" "Free: 30 GB. Workspace: 60 GB. Expected growth: 0 GB. Reserve: 30 GB."
check_no_line "it doesn't warn" "::warning::"

run FAKE_TM=included
check "a folder Time Machine backs up fails" 1
check_line "it says how to exclude it" "::error::Time Machine backs up $runner (tmutil addexclusion $runner)"
run FAKE_SPOTLIGHT=12
check "a folder Spotlight indexes fails" 1
check_line "it says where to stop it" "::error::Spotlight indexes $runner (System Settings > Spotlight > Search Privacy)"
run FAKE_SPOTLIGHT=fail
check "a failed Spotlight query counts as none" 0
check_line "it shows 0" "Spotlight items: 0"

# --- Several failures, and bad use -------------------------------------------

run FAKE_GROUPS="admin" FAKE_TM=included FAKE_METAL=missing
check "several failures fail once" 1
check_errors "each is counted" 3

run -- --fix
check "it takes no arguments" 2
status=0
env -i PATH="$bin:/usr/bin:/bin" FAKE_LOG="$work/log" GITHUB_WORKSPACE="$workspace" RUNNER_TEMP="$temp" GITHUB_SHA="$sha" \
  "$script" >"$work/out" 2>&1 || status=$?
check "it needs GitHub Actions' variables" 2
check_line "it names the missing one" "runner-check: RUNNER_WORKSPACE is not set; run it in a GitHub Actions job"

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
