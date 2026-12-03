#!/bin/bash
# Finds the macOS SDK the engine builds with: the newest installed SDK of a
# major version, the one in engine/macos-sdk-major. engine.yml passes it to
# build.sh, and runner-check.sh reports it. Software Update replaces the
# Command Line Tools' SDKs, so it takes the newest installed rather than a
# fixed path.
#
#   macos-sdk.sh [--list] <major>
#
# Looks in the selected Xcode's SDKs (xcode-select -p) and the Command Line
# Tools', skipping symlinks such as MacOSX.sdk next to the versioned ones. An
# SDK counts when its SDKSettings.plist gives a version <major>.<minor>, with an
# optional third part. Prints the SDK's path, and "macOS SDK <version>: <path>"
# on stderr. With --list, it first lists every SDK it finds on stderr, as
# "<version>  <path>" (an unreadable version is left empty). Exits 0 when it
# finds one, 1 when none is installed, and 2 on bad input. It only reads.
#
# For tests only: MACOS_SDK_CLT_DIR replaces /Library/Developer/CommandLineTools.

set -euo pipefail

die() {
  echo "macos-sdk: $1" >&2
  exit 2
}

list=false major=""
while (( $# > 0 )); do
  case "$1" in
    --list) list=true; shift ;;
    -*) die "unknown option '$1'" ;;
    *) [[ -z "$major" ]] || die "more than one major version given"; major="$1"; shift ;;
  esac
done
[[ "$major" =~ ^[0-9]+$ ]] || die "the major version must be a number, not '$major'"

clt="${MACOS_SDK_CLT_DIR:-/Library/Developer/CommandLineTools}"
developer="$(xcode-select -p 2>/dev/null || true)"

best="" best_version=""
# Without a selected Xcode, its pattern names no folder and is skipped.
for sdk in "$developer"/Platforms/MacOSX.platform/Developer/SDKs/MacOSX*.sdk \
           "$clt"/SDKs/MacOSX*.sdk; do
  [[ -d "$sdk" && ! -L "$sdk" ]] || continue
  version="$(/usr/libexec/PlistBuddy -c 'Print :Version' "$sdk/SDKSettings.plist" 2>/dev/null)" || version=""
  if $list; then
    echo "$version  $sdk" >&2
  fi
  [[ "$version" =~ ^$major\.[0-9]+(\.[0-9]+)?$ ]] || continue
  if [[ -z "$best" ]] || [[ "$(printf '%s\n%s\n' "$best_version" "$version" | sort -t . -k 1,1n -k 2,2n -k 3,3n | tail -1)" == "$version" ]]; then
    best="$sdk" best_version="$version"
  fi
done

if [[ -z "$best" ]]; then
  echo "macos-sdk: no macOS $major SDK is installed" >&2
  exit 1
fi
echo "macOS SDK $best_version: $best" >&2
echo "$best"
