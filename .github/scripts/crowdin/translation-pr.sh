#!/bin/bash
# Keeps the one translation pull request in step with the latest Crowdin
# download (sync-translations-with-crowdin D3, D4). crowdin.yml runs it as the
# GitHub App, in a checkout of the run's main, right after the download.
#
#   translation-pr.sh
#
# When the download changed the catalog, it commits the catalog alone on top of
# the checkout's commit, force-pushes that to the branch l10n_crowdin, and opens
# the pull request into main, or updates the open one's title and description.
# When the download changed nothing, or was skipped, it closes the open pull
# request with a comment and deletes the branch. Either way, l10n_crowdin is
# afterwards one commit on the current main holding exactly this download, or
# gone. It never pushes to main or merges.
#
# Environment:
#   GH_REPO      owner/name of this repository
#   GH_TOKEN     the GitHub App's token: pull requests, and git over HTTPS
#   BOT_NAME     the App's bot user, the author of its commits
#   BOT_EMAIL    the bot user's commit email
#   DOWNLOADED   true when Crowdin's download ran, false when it was skipped
#   LANGUAGES    the Crowdin ids of the shipped languages, separated by spaces,
#                for the description
#   TRANSLATION_REMOTE  this repository's git URL (default: GitHub's)

set -euo pipefail

branch=l10n_crowdin
base=main
catalog=native/ClairUI/Localizable.xcstrings
title="chore(l10n): update translations from Crowdin"

die() {
  echo "translation-pr: $1" >&2
  exit 1
}

[[ "${GH_REPO-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "GH_REPO must be owner/name"
[[ -n "${GH_TOKEN-}" ]] || die "GH_TOKEN is not set"
[[ -n "${BOT_NAME-}" && "$BOT_NAME" =~ ^[A-Za-z0-9._-]+(\[bot\])?$ ]] || die "BOT_NAME must be the App's bot user"
[[ -n "${BOT_EMAIL-}" && "$BOT_EMAIL" =~ ^[A-Za-z0-9._+-]+(\[bot\])?@[A-Za-z0-9.-]+$ ]] || die "BOT_EMAIL must be the bot user's commit email"
[[ "${DOWNLOADED-}" == true || "${DOWNLOADED-}" == false ]] || die "DOWNLOADED must be true or false"
[[ "${LANGUAGES-}" =~ ^[A-Za-z0-9\ -]*$ ]] || die "LANGUAGES must be Crowdin language ids separated by spaces"
owner="${GH_REPO%%/*}"
remote="${TRANSLATION_REMOTE:-https://github.com/$GH_REPO.git}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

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

# Only the catalog may differ from the checkout: anything else means the
# download wrote somewhere unexpected, and nothing is pushed.
others="$(git status --porcelain --untracked-files=all | awk -v c="$catalog" '{ path = substr($0, 4) } path != c')"
[[ -z "$others" ]] || die "files other than the catalog changed; nothing pushed:
$others"

changed=false
if [[ "$DOWNLOADED" == true && -n "$(git status --porcelain -- "$catalog")" ]]; then
  changed=true
fi

api "repos/$GH_REPO/pulls?state=open&head=$owner:$branch&base=$base&per_page=100" >"$work/open.json"
count="$(jq 'length' "$work/open.json")"
((count <= 1)) || die "more than one open pull request from $branch; close all but one"
number="$(jq -r '.[0].number // empty' "$work/open.json")"

branch_exists() {
  [[ -n "$(remote_git ls-remote --heads "$remote" "refs/heads/$branch")" ]]
}

if [[ "$changed" == false ]]; then
  if [[ "$DOWNLOADED" == true ]]; then
    reason="The latest sync with Crowdin found nothing that main doesn't already have."
  else
    reason="No language is listed in crowdin.yml's export_languages, so the sync brings no translations."
  fi
  if [[ -n "$number" ]]; then
    jq -n --arg body "$reason Closing this pull request; the next sync with new translations opens another." \
      '{body: $body}' >"$work/comment.json"
    api -X POST "repos/$GH_REPO/issues/$number/comments" --input "$work/comment.json" >/dev/null
    jq -n '{state: "closed"}' >"$work/close.json"
    api -X PATCH "repos/$GH_REPO/pulls/$number" --input "$work/close.json" >/dev/null
    echo "Closed #$number: $reason"
  fi
  if branch_exists; then
    remote_git push --quiet "$remote" ":refs/heads/$branch" || die "deleting $branch failed"
    echo "Deleted $branch."
  fi
  [[ -n "$number" ]] || echo "Nothing to do: $reason"
  exit 0
fi

git add -- "$catalog"
git -c user.name="$BOT_NAME" -c user.email="$BOT_EMAIL" commit --quiet -m "$title"
commit="$(git rev-parse HEAD)"
remote_git push --quiet --force "$remote" "$commit:refs/heads/$branch" || die "pushing $branch was rejected"

if [[ -n "${LANGUAGES// /}" ]]; then
  # shellcheck disable=SC2086 # one word per language
  shown="$(printf '`%s`, ' $LANGUAGES)"
  shown="${shown%, }"
else
  shown="none"
fi
cat >"$work/body.md" <<EOF
Translations from the Crowdin project "Clair Browser" for the languages Clair ships ($shown), as of $(date -u +%Y-%m-%dT%H:%MZ).

The sync workflow (\`.github/workflows/crowdin.yml\`) opened this pull request and rebuilds it on the current \`main\` after each download that brings something new, so don't push to it: make translations in Crowdin. It merges like any other pull request once the merge gate passes and the review approves. Routine translation updates need no Changie fragment. See "Translations" in \`docs/native-window.md\`.
EOF

if [[ -n "$number" ]]; then
  jq -n --arg title "$title" --rawfile body "$work/body.md" '{title: $title, body: $body}' >"$work/edit.json"
  api -X PATCH "repos/$GH_REPO/pulls/$number" --input "$work/edit.json" >/dev/null
  echo "Updated #$number with $commit."
else
  jq -n --arg title "$title" --arg head "$branch" --arg base "$base" --rawfile body "$work/body.md" \
    '{title: $title, head: $head, base: $base, body: $body}' >"$work/create.json"
  created="$(api -X POST "repos/$GH_REPO/pulls" --input "$work/create.json" | jq -r '.number')"
  echo "Opened #$created with $commit."
fi
