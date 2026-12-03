#!/bin/bash
# Tests for macos-sdk.sh, with a fake xcode-select that names a scratch Xcode
# (or fails, when FAKE_XCODE is "none"), a scratch Command Line Tools folder,
# and real SDKSettings.plist files read with PlistBuddy, as on the Mac.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/macos-sdk.sh"
work="$(mktemp -d)"
work="$(cd "$work" && pwd -P)"
trap 'rm -rf "$work"' EXIT
failures=0

# A space in Xcode's path, as an Xcode renamed by hand can have.
developer="$work/Xcode Beta.app/Contents/Developer"
xcode_sdks="$developer/Platforms/MacOSX.platform/Developer/SDKs"
clt="$work/CommandLineTools"

# sdk <folder> <name> [<version>]: an SDK whose SDKSettings.plist gives that
# version; without one, a plist with no version.
sdk() {
  mkdir -p "$1/$2"
  if [[ -n "${3-}" ]]; then
    /usr/libexec/PlistBuddy -c "Add :Version string $3" "$1/$2/SDKSettings.plist" >/dev/null
  else
    /usr/libexec/PlistBuddy -c "Add :CanonicalName string macosx" "$1/$2/SDKSettings.plist" >/dev/null
  fi
}

sdk "$xcode_sdks" MacOSX27.2.sdk 27.2
ln -s MacOSX27.2.sdk "$xcode_sdks/MacOSX.sdk"
sdk "$clt/SDKs" MacOSX26.5.sdk 26.5
sdk "$clt/SDKs" MacOSX26.10.sdk 26.10
sdk "$clt/SDKs" MacOSX26.4.1.sdk 26.4.1
sdk "$clt/SDKs" MacOSX26.sdk 26
sdk "$clt/SDKs" MacOSX260.1.sdk 260.1
sdk "$clt/SDKs" MacOSX26.11-beta.sdk "26.11 beta"
sdk "$clt/SDKs" MacOSXBroken.sdk
# Not an SDK folder: a file.
touch "$clt/SDKs/MacOSX26.12.sdk"
# A symlink to the newest 26: skipped, so the real path is what's printed.
ln -s MacOSX26.10.sdk "$clt/SDKs/MacOSX26.99.sdk"

mkdir "$work/bin"
cat >"$work/bin/xcode-select" <<'FAKE'
#!/bin/bash
[[ "$*" == "-p" ]] || exit 9
[[ "$FAKE_XCODE" != none ]] || { echo "xcode-select: error: unable to get active developer directory" >&2; exit 2; }
echo "$FAKE_XCODE"
FAKE
chmod +x "$work/bin/xcode-select"

# run [VAR=value...] <argument>...: runs the script, keeping its exit status
# in $status and its output in out and err.
run() {
  status=0
  env PATH="$work/bin:$PATH" FAKE_XCODE="$developer" MACOS_SDK_CLT_DIR="$clt" "$@" \
    >"$work/out" 2>"$work/err" || status=$?
}

check() {
  local name="$1" expected="$2"
  if [[ "$status" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $status, expected $expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

check_out() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/out")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: printed '$(cat "$work/out")', expected '$expected'"
    cat "$work/err"
    failures=$((failures + 1))
  fi
}

check_err() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/err")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: stderr was:"
    cat "$work/err"
    echo "expected:"
    printf '%s\n' "$expected"
    failures=$((failures + 1))
  fi
}

run "$script" 26
check "finds a macOS 26 SDK" 0
check_out "the newest 26 wins, compared by number: 26.10 over 26.5 and 26.4.1" "$clt/SDKs/MacOSX26.10.sdk"
check_err "it says which SDK, with its version" "macOS SDK 26.10: $clt/SDKs/MacOSX26.10.sdk"

run "$script" 27
check "finds the selected Xcode's SDK" 0
check_out "a path with a space comes out whole, and the MacOSX.sdk symlink is skipped" "$xcode_sdks/MacOSX27.2.sdk"

run "$script" 25
check "no SDK of that major version exits 1" 1
check_out "it prints no path" ""
check_err "it says none is installed" "macos-sdk: no macOS 25 SDK is installed"

# 260.1 and "26.11 beta" aren't 26.x releases; a version without a minor isn't either.
run "$script" 260
check "260 isn't read as 26" 0
check_out "260 finds only 260.1" "$clt/SDKs/MacOSX260.1.sdk"

# A third part beats none.
sdk "$work/clt2/SDKs" MacOSX26.5.sdk 26.5
sdk "$work/clt2/SDKs" MacOSX26.5.1.sdk 26.5.1
run MACOS_SDK_CLT_DIR="$work/clt2" "$script" 26
check_out "26.5.1 is newer than 26.5" "$work/clt2/SDKs/MacOSX26.5.1.sdk"

# The same version in both places: the Command Line Tools', looked at last, wins,
# as engine.yml's own loop did.
sdk "$work/clt3/SDKs" MacOSX27.2.sdk 27.2
run MACOS_SDK_CLT_DIR="$work/clt3" "$script" 27
check_out "a tie goes to the last one found" "$work/clt3/SDKs/MacOSX27.2.sdk"

# No Xcode selected: the Command Line Tools still count.
run FAKE_XCODE=none "$script" 26
check "without a selected Xcode, it still looks in the Command Line Tools" 0
check_out "and finds their newest 26" "$clt/SDKs/MacOSX26.10.sdk"
run FAKE_XCODE=none "$script" 27
check "without a selected Xcode, Xcode's SDKs aren't found" 1

# Nothing installed at all.
run FAKE_XCODE=none MACOS_SDK_CLT_DIR="$work/none" "$script" 26
check "no SDKs at all exits 1" 1

# --list names every real SDK folder, in the order it looks, then the choice.
run "$script" --list 26
check "--list still finds the SDK" 0
check_out "--list prints only the path on stdout" "$clt/SDKs/MacOSX26.10.sdk"
# Xcode's come first; the order within a folder is the glob's, which follows
# the locale, so the Command Line Tools' are compared sorted.
cp "$work/err" "$work/listed"
printf '%s\n' "27.2  $xcode_sdks/MacOSX27.2.sdk" >"$work/err"
sed -e '1d' -e '$d' "$work/listed" | LC_ALL=C sort >>"$work/err"
tail -n 1 "$work/listed" >>"$work/err"
check_err "--list lists each SDK with its version on stderr, then the choice" "27.2  $xcode_sdks/MacOSX27.2.sdk
  $clt/SDKs/MacOSXBroken.sdk
26  $clt/SDKs/MacOSX26.sdk
26.10  $clt/SDKs/MacOSX26.10.sdk
26.11 beta  $clt/SDKs/MacOSX26.11-beta.sdk
26.4.1  $clt/SDKs/MacOSX26.4.1.sdk
26.5  $clt/SDKs/MacOSX26.5.sdk
260.1  $clt/SDKs/MacOSX260.1.sdk
macOS SDK 26.10: $clt/SDKs/MacOSX26.10.sdk"
if [[ "$(head -n 1 "$work/listed")" != "27.2  $xcode_sdks/MacOSX27.2.sdk" ]]; then
  echo "FAIL     --list doesn't start with Xcode's SDK"
  failures=$((failures + 1))
fi

run "$script" 25 --list
check "--list with no match exits 1" 1
if grep -qxF "26.5  $clt/SDKs/MacOSX26.5.sdk" "$work/err" && grep -qxF "macos-sdk: no macOS 25 SDK is installed" "$work/err"; then
  echo "ok       --list with no match still lists what is installed"
else
  echo "FAIL     --list with no match:"
  cat "$work/err"
  failures=$((failures + 1))
fi

# Bad input is refused.
for args in "" "26.5" "x26" "26 27" "-1" "--all 26" "26;true"; do
  read -r -a argv <<<"$args"
  run "$script" ${argv[@]+"${argv[@]}"}
  check "refuses: '$args'" 2
  check_out "prints no path for: '$args'" ""
done

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
