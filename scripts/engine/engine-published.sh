#!/bin/bash
# Says whether the engine for a key is published: whether the release
# chromium-engine-<key> exists in the engines repository and isn't a draft. A
# draft is one an engine build left before it finished publishing, so it counts
# as not published.
#
#   engine-published.sh --repo <owner/name> <key>
#
# Exits 0 when the engine is published, 1 when it isn't, or when gh can't tell,
# 3 when the release is a draft, and 2 on bad input. It prints nothing, so each
# caller prints its own message. Uses gh, with GH_TOKEN from the environment; a
# token that can't see the repository's drafts reads a draft as no release.

set -euo pipefail

die() {
  echo "engine-published: $1" >&2
  exit 2
}

repo="" key=""
while (( $# > 0 )); do
  case "$1" in
    --repo) [[ $# -ge 2 ]] || die "--repo needs a value"; repo="$2"; shift 2 ;;
    -*) die "unknown option '$1'" ;;
    *) [[ -z "$key" ]] || die "more than one key given"; key="$1"; shift ;;
  esac
done
[[ "$repo" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$ ]] || die "--repo must be <owner/name>, not '$repo'"
[[ "$key" =~ ^[0-9a-f]{16}$ ]] || die "the engine key must be 16 hex characters, not '$key'"

# A failed lookup, such as no release with that tag, prints nothing here.
draft="$(gh release view "chromium-engine-$key" --repo "$repo" --json isDraft --jq .isDraft 2>/dev/null || true)"
case "$draft" in
  false) exit 0 ;;
  true) exit 3 ;;
  *) exit 1 ;;
esac
