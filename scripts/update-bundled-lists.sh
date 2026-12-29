#!/bin/bash
# Refreshes what Clair ships for content blocking, in native/ContentBlocking/:
# EasyList and EasyPrivacy, which block until the first download, Brave's list of
# tracking parameters, and uBlock Origin's scriptlets and redirect resources
# (docs/content-blocking.md). .github/workflows/bundled-lists.yml runs it weekly
# and opens a pull request with what matters; run by hand, commit what it changes.
#
#   update-bundled-lists.sh [options]
#
# Options:
#   --ublock <tag>  the uBlock Origin release to take, such as 1.78.2
#                   (default: the latest)
#   --out <dir>     where to write (default: native/ContentBlocking)
#
# Needs node, and nothing is written unless everything could be fetched. The
# lists' addresses are the catalog's, in block_lists.cc. It also reads uBlock's
# own lists, to say which scriptlets they name that the release lacks.
#
# Environment, for the test: CLAIR_LISTS_MIRROR, a URL that stands for
# "https://" in every address.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
catalog="$root/engine/overlay/components/clair_content_blocking/core/block_lists.cc"
out="$root/native/ContentBlocking"
tag=""

die() {
  echo "update-bundled-lists: $1" >&2
  exit 1
}

while (( $# > 0 )); do
  case "$1" in
    --ublock) tag="${2-}"; shift 2 ;;
    --out) out="${2-}"; shift 2 ;;
    *) die "unknown argument '$1'" ;;
  esac
done
command -v node >/dev/null || die "node isn't installed"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fetch() {
  local url="$1" file="$2"
  [[ "$url" == https://* ]] || die "not an https address: $url"
  if [[ -n "${CLAIR_LISTS_MIRROR:-}" ]]; then
    curl -fsS --max-time 120 -o "$file" "$CLAIR_LISTS_MIRROR${url#https://}" || die "can't fetch $url"
  else
    curl -fsSL --proto '=https' --max-time 120 -o "$file" "$url" || die "can't fetch $url"
  fi
}

# The address of a list in the catalog, from its row there.
address_of() {
  local url
  url="$(sed -n "/\.id = \"$1\"/,/\.url =/p" "$catalog" | sed -n 's/.*\.url = "\([^"]*\)".*/\1/p')"
  [[ -n "$url" ]] || die "the catalog has no list called $1"
  echo "$url"
}

mkdir "$work/new" "$work/ublock" "$work/lists"
for list in easylist easyprivacy; do
  fetch "$(address_of "$list")" "$work/new/$list.txt"
  # An error page would block nothing until the first download.
  start="$(head -n 20 "$work/new/$list.txt")"
  [[ "$start" == "[Adblock"* && "$start" == *$'\n! Version: '[0-9]* ]] ||
    die "what $(address_of "$list") sends isn't a filter list"
done

# Clair reads less in a pattern than Brave does (tracking_rules.h), so one in
# another form would match nothing.
parameters="https://raw.githubusercontent.com/brave/adblock-lists/master/brave-lists/query-filter.json"
fetch "$parameters" "$work/new/query-filter.json"
node -e '
  const rules = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const every = (list, test) => Array.isArray(list) && list.every((item) => typeof item === "string" && test(item));
  const isPattern = (item) => /^(\*|https?):\/\/(\*|(\*\.)?[a-z0-9.-]+)\/[^\s#]*$/.test(item);
  const isRule = (rule) => rule !== null && typeof rule === "object" && every(rule.include, isPattern) &&
      every(rule.exclude, isPattern) && every(rule.params, (item) => item !== "");
  process.exit(Array.isArray(rules) && rules.length > 0 && rules.every(isRule) ? 0 : 1);
' "$work/new/query-filter.json" 2>/dev/null || die "Clair can't read what $parameters sends"

if [[ -z "$tag" ]]; then
  fetch "https://api.github.com/repos/gorhill/uBlock/releases/latest" "$work/release.json"
  tag="$(sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' "$work/release.json" | head -n 1)"
fi
[[ "$tag" =~ ^[0-9][0-9A-Za-z.]*$ ]] || die "not a release of uBlock Origin: '$tag'"
fetch "https://github.com/gorhill/uBlock/archive/refs/tags/$tag.tar.gz" "$work/ublock.tar.gz"
tar -xzf "$work/ublock.tar.gz" -C "$work/ublock" --strip-components 1 || die "can't unpack uBlock Origin $tag"

ublock_lists=()
for list in ublock-ads ublock-unbreak ublock-quick-fixes ublock-privacy ublock-cookies; do
  fetch "$(address_of "$list")" "$work/lists/$list.txt"
  ublock_lists+=("$work/lists/$list.txt")
done
echo "uBlock Origin $tag:"
node "$root/scripts/ublock-resources.mjs" "$work/ublock" "$work/new/resources.json" "${ublock_lists[@]}" ||
  die "can't convert uBlock Origin's resources"
echo "$tag" >"$work/new/ublock-version"

mkdir -p "$out"
for file in easylist.txt easyprivacy.txt query-filter.json resources.json ublock-version; do
  mv "$work/new/$file" "$out/$file"
done
echo "EasyList $(sed -n 's/^! Version: //p' "$out/easylist.txt" | head -n 1), EasyPrivacy $(sed -n 's/^! Version: //p' "$out/easyprivacy.txt" | head -n 1)"
