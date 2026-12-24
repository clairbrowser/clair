#!/bin/bash
# Whether the quality checks have already passed on a commit. release.yml asks
# before it runs the suite itself: the nightly run has usually passed on main's
# commit by then, at an hour when hosted Macs are free (build-pipeline spec,
# "Releases need passing quality checks").
#
# A pass is a successful run of quality.yml on exactly that commit: the nightly
# run, or one started by hand. No other workflow's run counts, and no run on
# another commit does, whatever the two commits share.
#
#   find-quality-pass.sh --commit <sha>
#
# <sha> is a full commit hash. Prints the run's URL and exits 0 when there is
# one, exits 1 when there is none, and 2 on bad input or when gh fails; the
# release runs the suite on anything but 0. Uses gh, with GH_TOKEN and GH_REPO
# from the environment.

set -euo pipefail

die() {
  echo "find-quality-pass: $1" >&2
  exit 2
}

commit=""
while (( $# > 0 )); do
  case "$1" in
    --commit) commit="${2-}"; shift 2 || die "--commit needs a value" ;;
    *) die "unknown argument '$1'" ;;
  esac
done
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || die "--commit must be a full commit hash"

run="$(gh run list --workflow quality.yml --commit "$commit" --status success --limit 1 \
  --json headSha,url --jq '.[] | "\(.headSha) \(.url)"')" || die "gh couldn't list the quality runs"

# The run's own commit is checked too, so a filter gh ignored can't pass one.
read -r sha url <<<"$run" || true
[[ "${sha-}" == "$commit" && "${url-}" =~ ^https://[^[:space:]]+$ ]] || exit 1
echo "$url"
