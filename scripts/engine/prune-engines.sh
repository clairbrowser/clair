#!/bin/bash
# Deletes old engine releases (chromium-engine-<key>), each several hundred MB,
# with their tags. It keeps the <n> published last (default 5), and any older
# engine that main's head or an open pull request's head still needs.
# clairbrowser/engine's prune.yml runs it after each engine is published, from
# a checkout of this repository's main; a deleted engine is rebuilt by running
# engine.yml again.
#
#   prune-engines.sh [--keep <n>] [--dry-run] [--engine-repo <owner/name>]
#
# It prints the engine that main's head and each open pull request needs, then
# what it keeps and deletes. --dry-run deletes nothing. --engine-repo
# names the repository whose engines are listed and deleted; main's head and
# the open pull requests are always read from GH_REPO, which is also where the
# engines are without the option.
#
# Each needed key comes from the engine-key.sh beside this script, run on that
# commit's files. A commit is only read, so nothing from a pull request runs.
# A pull request that changes how the key is computed therefore gets the key
# this checkout's script gives it, and the engine built under its own key stays
# only while it is one of the <n> newest. A pull request's key that can't be
# worked out is reported and the prune goes on: the newest <n> stay whatever
# happens. Without main's key, nothing is deleted: main's engine could be among
# the old ones. Nothing is deleted either when the engine-key.sh beside this
# script is not the one main's head has, as when main moved on after this
# checkout was made: the keys would not be main's.
#
# Run it in a checkout of the repository; commits it doesn't have are fetched
# from origin. Uses gh, with GH_TOKEN and GH_REPO from the environment.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
keep=5 dry_run=false engine_repo=""
repo_pattern='^[A-Za-z0-9_][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$'

die() {
  echo "prune-engines: $1" >&2
  exit 2
}

while (( $# > 0 )); do
  case "$1" in
    --keep) keep="${2-}"; shift 2 ;;
    --engine-repo)
      (( $# >= 2 )) || die "--engine-repo needs a value"
      [[ "$2" =~ $repo_pattern ]] || die "--engine-repo must be <owner/name>"
      engine_repo="$2"
      shift 2
      ;;
    --dry-run) dry_run=true; shift ;;
    *) die "unknown argument '$1'" ;;
  esac
done

[[ "$keep" =~ ^[1-9][0-9]{0,2}$ ]] || die "--keep must be a number from 1 to 999"
[[ -n "${GH_REPO-}" ]] || die "GH_REPO is not set"
: "${engine_repo:=$GH_REPO}"

# Published engines, newest first. Drafts are engines still being uploaded.
# By publication time: GitHub's createdAt is the date of the commit a release's
# tag points at, which is the same commit for every engine in a repository
# that holds no source.
tags="$(gh release list --repo "$engine_repo" --limit 1000 --json tagName,publishedAt,isDraft \
  --jq '[.[] | select(.isDraft | not) | select(.tagName | startswith("chromium-engine-"))]
        | sort_by(.publishedAt) | reverse | .[].tagName')" || die "could not list the releases"

work="$(mktemp -d)"
cleanup() {
  local dir
  for dir in "$work"/tree-*; do
    [[ -d "$dir" ]] && git worktree remove --force "$dir" >/dev/null 2>&1
  done
  rm -rf "$work"
}
trap cleanup EXIT

# key_of <label> <sha> [<ref>]: prints the engine key of <sha>'s files, fetching
# <ref> (or the commit itself) from origin when the checkout doesn't have it.
# The commit's own engine-key.sh is never run.
key_of() {
  local label="$1" sha="$2" ref="${3-$2}" dir
  if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then
    git fetch --quiet --no-tags origin "$ref" 2>/dev/null || true
  fi
  if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then
    echo "::warning::Could not fetch $label ($sha); its engine isn't protected" >&2
    return 1
  fi
  dir="$(mktemp -d "$work/tree-XXXXXX")"
  git worktree add --detach --quiet "$dir" "$sha" 2>/dev/null || {
    echo "::warning::Could not check out $label ($sha); its engine isn't protected" >&2
    return 1
  }
  if ! "$here/engine-key.sh" "$dir" 2>/dev/null; then
    echo "::warning::Could not work out the engine key of $label ($sha); its engine isn't protected" >&2
    git worktree remove --force "$dir" >/dev/null 2>&1 || true
    return 1
  fi
  git worktree remove --force "$dir" >/dev/null 2>&1 || true
}

# "<tag> <who>" lines: the engines main and open pull requests need. Bash 3.2
# has no associative arrays.
needed=""
# need <key> <who> <sha>: records that <who>, at <sha>, needs <key>'s engine.
need() {
  needed+="chromium-engine-$1 $2"$'\n'
  echo "need    chromium-engine-$1 ($2 at ${3:0:7})"
}
# needed_by <tag>: prints who needs <tag>, comma-separated, or nothing.
needed_by() {
  awk -v tag="$1" '$1 == tag { out = out (out == "" ? "" : ", ") $2 } END { print out }' <<<"$needed"
}

main_sha="$(gh api "repos/$GH_REPO/branches/main" --jq .commit.sha)" || die "could not read main's head"
key="$(key_of main "$main_sha" main)" || die "could not work out main's engine key, so nothing is deleted"
git show "$main_sha:scripts/engine/engine-key.sh" 2>/dev/null | cmp -s - "$here/engine-key.sh" ||
  die "the engine-key.sh beside this script is not the one main ($main_sha) has, so nothing is deleted"
need "$key" main "$main_sha"
# Over REST, like main's head: a token from another repository's workflow may
# read a public repository this way.
prs="$(gh api "repos/$GH_REPO/pulls?state=open&per_page=100" --paginate \
  --jq '.[] | "\(.number) \(.head.sha)"')" || die "could not list the open pull requests"
while read -r number sha; do
  [[ -n "$number" ]] || continue
  if key="$(key_of "#$number" "$sha" "refs/pull/$number/head")"; then
    need "$key" "#$number" "$sha"
  fi
done <<<"$prs"

kept=0 deleted=0 i=0
while IFS= read -r tag; do
  [[ -n "$tag" ]] || continue
  i=$((i + 1))
  by="$(needed_by "$tag")"
  if (( i <= keep )); then
    echo "keep    $tag (one of the $keep newest${by:+; needed by $by})"
    kept=$((kept + 1))
  elif [[ -n "$by" ]]; then
    echo "keep    $tag (needed by $by)"
    kept=$((kept + 1))
  elif $dry_run; then
    echo "delete  $tag (dry run)"
    deleted=$((deleted + 1))
  else
    echo "delete  $tag"
    gh release delete "$tag" --repo "$engine_repo" --cleanup-tag --yes
    deleted=$((deleted + 1))
  fi
done <<<"$tags"

if $dry_run; then
  echo "Kept $kept engine(s); would delete $deleted"
else
  echo "Kept $kept engine(s); deleted $deleted"
fi
