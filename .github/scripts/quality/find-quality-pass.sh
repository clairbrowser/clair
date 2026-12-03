#!/bin/bash
# Finds a passed quality run that covers a commit, so the suite doesn't run
# again on files that have already passed (build-pipeline spec, "Quality checks
# reuse a passed run"). A passed quality run is either a successful run of
# quality.yml, or a successful run of ci.yml for a merge group in main's merge
# queue: that run calls quality.yml, and its Merge gate passes only when the
# quality checks did. A run covers the commit when:
#
# - its commit has the same file tree, as after squash-merging an up-to-date
#   branch whose quality run passed, or merging a merge group whose checks
#   passed; or
# - the commit changes only documentation (.github/scripts/merge-gate/docs-only.sh) and a run
#   covers its first parent.
#
#   find-quality-pass.sh [--commit <rev>] [--limit <n>]
#
# Looks through the <n> most recent successful runs of each kind (default 30)
# and prints the URL of the newest that covers <rev> (default HEAD). Exits 0
# when it finds one, 1 when none does, and 2 on bad input or when gh fails. Run
# it in a checkout with the history it should walk back through. Uses gh, with
# GH_TOKEN and GH_REPO from the environment.

set -euo pipefail

docs_only="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/../merge-gate/docs-only.sh"
rev=HEAD limit=30
# How many documentation-only commits it walks back through.
max_walk=20

die() {
  echo "find-quality-pass: $1" >&2
  exit 2
}

while (( $# > 0 )); do
  case "$1" in
    --commit) rev="${2-}"; shift 2 ;;
    --limit) limit="${2-}"; shift 2 ;;
    *) die "unknown argument '$1'" ;;
  esac
done

[[ -n "$rev" && "$rev" != -* ]] || die "--commit must name a commit"
commit="$(git rev-parse --verify --quiet "$rev^{commit}")" || die "no commit '$rev' in this checkout"
[[ "$limit" =~ ^[1-9][0-9]{0,2}$ ]] || die "--limit must be a number from 1 to 999"

# "created sha url" for each run, newest first.
fields='.[] | "\(.createdAt) \(.headSha) \(.url)"'
quality="$(gh run list --workflow quality.yml --status success --limit "$limit" \
  --json createdAt,headSha,url --jq "$fields")" || die "gh couldn't list the quality runs"
queue="$(gh run list --workflow ci.yml --event merge_group --status success --limit "$limit" \
  --json createdAt,headSha,url --jq "$fields")" || die "gh couldn't list the merge queue's runs"
runs="$(printf '%s\n%s\n' "$quality" "$queue" | LC_ALL=C sort -r)"

# "tree url" for each run, newest first, reading each commit's tree once.
passed="" trees=" "
while read -r _ sha url; do
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || continue
  if [[ "$trees" == *" $sha="* ]]; then
    tree="${trees#* "$sha"=}"
    tree="${tree%% *}"
  else
    tree="$(gh api "repos/{owner}/{repo}/git/commits/$sha" --jq .tree.sha)" ||
      die "gh couldn't read commit $sha"
    [[ "$tree" =~ ^[0-9a-f]{40}$ ]] || die "commit $sha has no tree"
    trees+="$sha=$tree "
  fi
  passed+="$tree $url"$'\n'
done <<<"$runs"

for (( step = 0; step <= max_walk; step++ )); do
  tree="$(git rev-parse "$commit^{tree}")"
  while read -r run_tree url; do
    if [[ "$run_tree" == "$tree" ]]; then
      (( step == 0 )) || echo "Covered through $step documentation-only commit(s), from ${commit:0:7}" >&2
      echo "$url"
      exit 0
    fi
  done <<<"$passed"
  parent="$(git rev-parse --verify --quiet "$commit^1")" || break
  # Without renames, so a commit moving code into docs/ lists the code path.
  changed="$(git diff --name-only --no-renames "$parent" "$commit")" || break
  "$docs_only" <<<"$changed" || break
  commit="$parent"
done

exit 1
