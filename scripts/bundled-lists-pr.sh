#!/bin/bash
# Keeps one pull request open while uBlock Origin's resources or Brave's list of
# tracking parameters, which ship in the app and only ever change with it, are
# newer than the ones in native/ContentBlocking/. EasyList and EasyPrivacy
# change every day and only matter until the first download, so they come along
# with the others and never open a pull request themselves.
#
#   bundled-lists-pr.sh <dir>
#
# <dir> holds what `update-bundled-lists.sh --out <dir>` wrote, with what it
# printed in summary.txt. .github/workflows/bundled-lists.yml makes it in a job
# with no secrets, since that runs JavaScript from uBlock Origin's release. So
# nothing there is trusted: the files are checked and copied, never run.
#
# In a checkout of main, it commits the files on top of it, force-pushes that to
# the branch bundled-lists-update, and opens the pull request or rewrites the
# open one. One that already has these versions is left alone, so its approval
# stays. Closing it without merging declines them: no new one opens until they
# change again. Once main has everything, an open one is closed and its branch
# deleted. It never pushes to main or merges.
#
# Environment:
#   GH_REPO    owner/name of this repository
#   GH_TOKEN   the engine update App's token: pull requests, and git over HTTPS
#   BOT_NAME   the App's bot user, the author of its commits
#   BOT_EMAIL  the bot user's commit email
#   BUNDLED_LISTS_REMOTE  this repository's git URL (default: GitHub's)

set -euo pipefail

branch=bundled-lists-update
base=main
folder=native/ContentBlocking
files="easylist.txt easyprivacy.txt query-filter.json resources.json ublock-version"
title="build(native): refresh the bundled content blocking files"
name_pattern='^[A-Za-z0-9._+-]{1,80}$'

die() {
  echo "bundled-lists-pr: $1" >&2
  exit 1
}

(($# == 1)) || { echo "usage: bundled-lists-pr.sh <dir>" >&2; exit 2; }
fresh="$1"
[[ -d "$fresh" ]] || die "no folder $fresh"
[[ "${GH_REPO-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "GH_REPO must be owner/name"
[[ -n "${GH_TOKEN-}" ]] || die "GH_TOKEN is not set"
[[ "${BOT_NAME-}" =~ ^[A-Za-z0-9._-]+(\[bot\])?$ ]] || die "BOT_NAME must be the App's bot user"
[[ "${BOT_EMAIL-}" =~ ^[A-Za-z0-9._+-]+(\[bot\])?@[A-Za-z0-9.-]+$ ]] || die "BOT_EMAIL must be the bot user's commit email"
owner="${GH_REPO%%/*}"
remote="${BUNDLED_LISTS_REMOTE:-https://github.com/$GH_REPO.git}"
[[ -z "$(git status --porcelain)" ]] || die "the checkout has changes"

work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT

# --- the new files ----------------------------------------------------------------
for file in $files; do
  [[ -f "$fresh/$file" && ! -L "$fresh/$file" && -s "$fresh/$file" ]] || die "no $file in $fresh"
done
for list in easylist easyprivacy; do
  [[ "$(head -c 8 "$fresh/$list.txt")" == "[Adblock" ]] || die "$list.txt isn't a filter list"
done
jq -e 'type == "array" and length > 0 and all(.[]; .include and .params)' "$fresh/query-filter.json" >/dev/null 2>&1 ||
  die "query-filter.json isn't a list of parameters"
jq -e --arg name "$name_pattern" 'type == "array" and length > 0 and
    all(.[]; (.name | type == "string" and test($name)) and (.content | type == "string"))' \
  "$fresh/resources.json" >/dev/null 2>&1 || die "resources.json isn't a list of resources"
new_version="$(cat "$fresh/ublock-version")"
[[ "$new_version" =~ ^[0-9][0-9A-Za-z.]{0,30}$ ]] || die "not a release of uBlock Origin in ublock-version"
old_version="$(cat "$folder/ublock-version")"

# --- the open pull request --------------------------------------------------------
api() {
  gh api "$@" || die "the GitHub API call '$*' failed"
}

# Git with the App's token for this repository's remote. The helper reads the
# token from the environment when git asks, so it is never in a command line,
# the log or the checkout's configuration.
remote_git() {
  # shellcheck disable=SC2016 # expanded by the helper's shell, not this one
  git -c credential.helper= \
    -c 'credential.helper=!f() { test "$1" = get || exit 0; echo username=x-access-token; echo "password=$GH_TOKEN"; }; f' \
    "$@"
}

# marker <pull request's JSON>: which files its description was written for.
marker() {
  jq -r '.body // ""' <<<"$1" | tr -d '\r' | sed -n 's/^<!-- bundled-lists: \([0-9a-f]*\) -->$/\1/p'
}

pulls="repos/$GH_REPO/pulls?head=$owner:$branch&base=$base"
open="$(api "$pulls&state=open&per_page=1" | jq -c '.[0] // empty')"
number="$(jq -r '.number // empty' <<<"${open:-null}")"

if cmp -s "$fresh/resources.json" "$folder/resources.json" && cmp -s "$fresh/query-filter.json" "$folder/query-filter.json"; then
  if [[ -n "$number" ]]; then
    jq -n '{body: "`main` has these files now. Closing this pull request; newer ones open another."}' >"$work/comment.json"
    api -X POST "repos/$GH_REPO/issues/$number/comments" --input "$work/comment.json" >/dev/null
    jq -n '{state: "closed"}' >"$work/close.json"
    api -X PATCH "repos/$GH_REPO/pulls/$number" --input "$work/close.json" >/dev/null
    remote_git push --quiet "$remote" ":refs/heads/$branch" || die "deleting $branch failed"
    echo "Closed #$number: main has everything"
  else
    echo "Nothing to do: the resources and the tracking parameters are current"
  fi
  exit 0
fi

# What a pull request is for. git's hash is the same on every system.
key="$(cat "$fresh/resources.json" "$fresh/query-filter.json" | git hash-object --stdin)"
if [[ -n "$number" ]]; then
  if [[ "$(marker "$open")" == "$key" ]]; then
    echo "#$number already has these versions"
    exit 0
  fi
else
  last="$(api "$pulls&state=closed&sort=created&direction=desc&per_page=1" | jq -c '.[0] | select(. and .merged_at == null)')"
  if [[ -n "$last" && "$(marker "$last")" == "$key" ]]; then
    echo "#$(jq -r .number <<<"$last") was closed without merging, and nothing changed since"
    exit 0
  fi
fi

# --- the description --------------------------------------------------------------
# resources.json is in Base64, so its diff says little: name what changed.
changes="$(jq -rn --slurpfile old "$folder/resources.json" --slurpfile new "$fresh/resources.json" '
  def named: map({key: .name, value: .}) | from_entries;
  ($old[0] | named) as $o | ($new[0] | named) as $n
  | {Added: [$n | keys[] | select($o[.] == null)], Removed: [$o | keys[] | select($n[.] == null)],
     Changed: [$n | keys[] | select($o[.] != null and $o[.] != $n[.])]}
  | to_entries[] | select(.value | length > 0) | "- \(.key): \(.value | map("`\(.)`") | join(", "))"')"
if cmp -s "$fresh/query-filter.json" "$folder/query-filter.json"; then parameters="unchanged"; else parameters="changed"; fi
# The scriptlets the lists name and the release lacks, which do nothing.
missing=""
if [[ -f "$fresh/summary.txt" && ! -L "$fresh/summary.txt" ]]; then
  for name in $(sed -n 's/^not in this release: //p' "$fresh/summary.txt" | head -n 1 | tr -d '*?[' | tr ',' ' '); do
    [[ "$name" =~ $name_pattern ]] || continue
    missing+="${missing:+, }\`$name\`"
  done
fi

{
  if [[ "$old_version" == "$new_version" ]]; then
    echo "**uBlock Origin's scriptlets and stand-ins:** $new_version, as before."
  else
    echo "**uBlock Origin's scriptlets and stand-ins:** $old_version → $new_version ([release](https://github.com/gorhill/uBlock/releases/tag/$new_version))."
  fi
  [[ -z "$changes" ]] || printf '\n%s\n' "$changes"
  echo
  echo "**Brave's tracking parameters:** $parameters."
  echo
  echo "**EasyList and EasyPrivacy:** today's, which block until a new user's first download."
  [[ -z "$missing" ]] || printf '\n%s\n' "**Named by uBlock's lists but not in this release,** so those rules do nothing yet: $missing."
  cat <<BODY

Only \`package.sh\` reads these files, so this needs no engine build and no Changie fragment. Before merging, check in a test copy (\`tests/probe/launch-clair.sh --list-updates\`) that a site with ads still works, YouTube above all.

\`.github/workflows/bundled-lists.yml\` made this and rewrites it when newer versions come out, so don't push to it. Close it without merging to decline these versions. See "Refreshing what ships in the app" in \`docs/content-blocking.md\`.

<!-- bundled-lists: $key -->
BODY
} >"$work/body.md"

# --- the branch and the pull request ----------------------------------------------
for file in $files; do
  cp "$fresh/$file" "$folder/$file"
  git add -- "$folder/$file"
done
git -c user.name="$BOT_NAME" -c user.email="$BOT_EMAIL" commit --quiet -m "$title"
commit="$(git rev-parse HEAD)"
remote_git push --quiet --force "$remote" "$commit:refs/heads/$branch" || die "pushing $branch was rejected"

if [[ -n "$number" ]]; then
  jq -n --arg title "$title" --rawfile body "$work/body.md" '{title: $title, body: $body}' >"$work/edit.json"
  api -X PATCH "repos/$GH_REPO/pulls/$number" --input "$work/edit.json" >/dev/null
  echo "Updated #$number with $commit"
else
  jq -n --arg title "$title" --arg head "$branch" --arg base "$base" --rawfile body "$work/body.md" \
    '{title: $title, head: $head, base: $base, body: $body}' >"$work/create.json"
  created="$(api -X POST "repos/$GH_REPO/pulls" --input "$work/create.json" | jq -r .number)"
  echo "Opened #$created with $commit"
fi
