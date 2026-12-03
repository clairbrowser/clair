#!/bin/bash
# Downloads the engine for a key, every asset of the release
# chromium-engine-<key> (the zip, its .sha256 and engine.json), into a folder,
# and checks the zip against its SHA-256. quality.yml and release.yml package
# the app from it.
#
#   download-engine.sh --repo <owner/name> <key> <dir>
#
# Creates <dir> if needed, and prints the zip's path. Exits 0 once the zip
# matches its checksum, 1 when the download or the check fails, and 2 on bad
# input. It doesn't check that the release is published first: see
# engine-published.sh. Uses gh, with GH_TOKEN from the environment, and shasum.

set -euo pipefail

die() {
  echo "download-engine: $1" >&2
  exit 2
}

repo="" args=()
while (( $# > 0 )); do
  case "$1" in
    --repo) [[ $# -ge 2 ]] || die "--repo needs a value"; repo="$2"; shift 2 ;;
    -*) die "unknown option '$1'" ;;
    *) args+=("$1"); shift ;;
  esac
done
(( ${#args[@]} == 2 )) || die "give the engine key and the folder to download into"
key="${args[0]}" dir="${args[1]}"
[[ "$repo" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$ ]] || die "--repo must be <owner/name>, not '$repo'"
[[ "$key" =~ ^[0-9a-f]{16}$ ]] || die "the engine key must be 16 hex characters, not '$key'"
[[ -n "$dir" ]] || die "the folder to download into is empty"

tag="chromium-engine-$key"
zip="Clair-Chromium-Engine-$key-arm64.zip"
mkdir -p "$dir"

echo "Downloading $tag from $repo" >&2
gh release download "$tag" --repo "$repo" --dir "$dir" >&2 || {
  echo "download-engine: couldn't download $tag from $repo" >&2
  exit 1
}
# Prints "<zip>: OK", or names the file that fails.
(cd "$dir" && shasum -a 256 -c "$zip.sha256") >&2 || {
  echo "download-engine: $zip failed its SHA-256 check" >&2
  exit 1
}
echo "$dir/$zip"
