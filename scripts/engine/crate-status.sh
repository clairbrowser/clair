#!/bin/bash
# Says, in one line of Markdown, whether the Rust crates Clair adds to the
# engine (engine/crates.ini) are current: a newer stable `adblock`, and any
# pinned crate that has a published advisory or was withdrawn from crates.io.
# The other crates are there for `adblock` and move with it, so their new
# versions aren't news.
#
#   crate-status.sh [<crates.ini>]
#
# engine-update.sh puts the line in the engine update pull request. Versions
# come from crates.io's index, and advisories (RustSec's and GitHub's) from
# OSV.dev. Neither needs a key. It exits 1, printing nothing on standard output,
# when one can't be read, answers with something unexpected, or takes over two
# minutes in all.
#
# Uses curl and jq.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]+)?$'

die() {
  echo "crate-status: $1" >&2
  exit 1
}

(($# <= 1)) || { echo "usage: crate-status.sh [<crates.ini>]" >&2; exit 2; }
crates="${1:-$root/engine/crates.ini}"
[[ -f "$crates" ]] || die "no $crates"

# Each request gets what's left of the two minutes, 15 seconds at most. No
# --retry: curl waits as long as a server's Retry-After says, whatever
# --max-time is.
fetch() {
  local left=$((120 - SECONDS))
  ((left > 0)) || die "gave up after two minutes"
  curl -fsSL --proto '=https' --max-time "$((left < 15 ? left : 15))" "$@"
}

# index_path <crate>: where crates.io's index keeps it.
index_path() {
  local name
  name="$(tr '[:upper:]' '[:lower:]' <<<"$1")"
  case "${#name}" in
    1) echo "1/$name" ;;
    2) echo "2/$name" ;;
    3) echo "3/${name:0:1}/$name" ;;
    *) echo "${name:0:2}/${name:2:2}/$name" ;;
  esac
}

# "<name> <version>" for each crate.
pins="$(awk '
  /^\[/ { name = $0; gsub(/[][]/, "", name); names++ }
  /^version *=/ { sub(/^version *= */, ""); print name, $0; versions++ }
  END { if (!names || names != versions) exit 1 }' "$crates")" ||
  die "each crate in $crates needs one version"

adblock="" problems="" count=0
while read -r name version; do
  [[ "$name" =~ ^[A-Za-z0-9_-]+$ ]] || die "not a crate's name: $name"
  [[ "$version" =~ $version_pattern ]] || die "not a version of $name: $version"
  count=$((count + 1))
  index="$(fetch "https://index.crates.io/$(index_path "$name")")" || die "couldn't read $name from crates.io's index"
  yanked="$(jq -rs --arg v "$version" 'map(select(.vers == $v)) | if length == 1 then .[0].yanked else "none" end' \
    <<<"$index")" || die "crates.io's index of $name isn't JSON"
  case "$yanked" in
    true) problems+=" \`$name\` $version was withdrawn from crates.io." ;;
    false) ;;
    *) die "crates.io's index has no $name $version" ;;
  esac
  [[ "$name" == adblock ]] || continue
  # The index isn't in the versions' order. A pre-release never counts, and is
  # older than the release it leads to.
  newest="$(jq -rs --arg v "$version" '
    def numbers: split("+")[0] | split("-")[0] | split(".") | map(tonumber);
    map(select((.yanked | not) and (.vers | test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))) | .vers)
    | max_by(numbers) // empty | select(numbers > ($v | numbers) or (numbers == ($v | numbers) and ($v | split("+")[0] | contains("-"))))' <<<"$index")" ||
    die "couldn't compare the versions of $name"
  if [[ -n "$newest" ]]; then
    adblock="\`adblock\` $newest is out ([releases](https://github.com/brave/adblock-rust/releases)), and Clair has $version."
  else
    adblock="\`adblock\` $version is the newest."
  fi
done <<<"$pins"
[[ -n "$adblock" ]] || die "no adblock in $crates"

query="$(jq -Rn '{queries: [inputs | split(" ") | {package: {ecosystem: "crates.io", name: .[0]}, version: .[1]}]}' <<<"$pins")"
advisories="$(fetch -H 'Content-Type: application/json' --data "$query" https://api.osv.dev/v1/querybatch)" ||
  die "couldn't ask OSV.dev for advisories"
# One answer for each crate, in the order asked. An ID goes into the line, so
# one that isn't in the usual form is refused.
found="$(jq -r --argjson query "$query" '
  if (.results | length) != ($query.queries | length) then error("an answer is missing") else . end
  | if all(.results[]; type == "object" and ((has("vulns") | not) or (.vulns | type) == "array")) then . else error("not an answer") end
  | .results | to_entries[] | .key as $i | ((.value.vulns // []) | map(.id) | sort) | select(length > 0)
  | if all(test("^[A-Za-z]+-[A-Za-z0-9-]+$")) then . else error("not an advisory: \(.)") end
  | " `\($query.queries[$i].package.name)` \($query.queries[$i].version) has an advisory: "
    + (map("[\(.)](https://osv.dev/vulnerability/\(.))") | join(", ")) + "."' <<<"$advisories")" ||
  die "OSV.dev's answer isn't one for each crate"
problems+="$(tr -d '\n' <<<"$found")"

[[ -n "$problems" ]] || problems=" None of the $count pinned crates has an advisory or was withdrawn."
echo "$adblock$problems"
