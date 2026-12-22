#!/bin/bash
# Keeps the quality-failure issue up to date with the result of a quality run on
# main: the nightly run, or one started by hand that asks for it (quality.yml).
# A failure opens the issue, or comments on the open one; a pass closes it.
#
#   report-quality.sh --result <success|failure> --commit <sha> --run-url <url>
#                     [--failures <file>]
#
# <file> names one failing test per line. Without any, the run failed before
# the runtime suite had results. Other results, such as a cancelled run, change
# nothing.
#
# A failure covers every commit merged since the last run that passed on main,
# so the issue links that range when <url> is a run's
# (https://<host>/<owner>/<repo>/actions/runs/<id>) and gh can list that run. It
# is left out otherwise. Uses gh, with GH_TOKEN and GH_REPO from the environment.

set -euo pipefail

label="quality-failure"
result="" commit="" run_url="" failures_file=""

die() {
  echo "report-quality: $1" >&2
  exit 2
}

while (( $# > 0 )); do
  case "$1" in
    --result) result="${2-}"; shift 2 ;;
    --commit) commit="${2-}"; shift 2 ;;
    --run-url) run_url="${2-}"; shift 2 ;;
    --failures) failures_file="${2-}"; shift 2 ;;
    *) die "unknown argument '$1'" ;;
  esac
done

[[ "$commit" =~ ^[0-9a-f]{7,40}$ ]] || die "--commit must be a commit hash"
[[ "$run_url" =~ ^https://[^[:space:]]+$ ]] || die "--run-url must be an https URL"

open_issue() {
  gh issue list --state open --label "$label" --limit 1 --json number --jq '.[0].number // empty'
}

# The commit of the last quality run that passed on main, or nothing.
last_pass() {
  gh run list --workflow quality.yml --branch main --status success --limit 1 \
    --json headSha --jq '.[0].headSha // empty'
}

case "$result" in
  success)
    issue="$(open_issue)"
    if [[ -n "$issue" ]]; then
      gh issue close "$issue" --comment "Quality checks passed on $commit: $run_url"
      echo "Closed #$issue"
    else
      echo "No open $label issue to close"
    fi
    ;;
  failure)
    tests=""
    if [[ -n "$failures_file" && -s "$failures_file" ]]; then
      while IFS= read -r test; do
        [[ -n "$test" ]] && tests+="- \`$test\`"$'\n'
      done <"$failures_file"
    fi
    [[ -n "$tests" ]] || tests="No test results: the run failed before the runtime suite finished. See the run's log."$'\n'
    range=""
    passed="$(last_pass)" || passed=""
    if [[ "$passed" =~ ^[0-9a-f]{40}$ && "$passed" != "$commit"* && "$run_url" == */actions/runs/* ]]; then
      range=$'\n'"Commits since the last run that passed on main (${passed:0:7}): ${run_url%/actions/runs/*}/compare/$passed...$commit"
    fi
    body="Quality checks failed on $commit.

Failing tests:

$tests
Run: $run_url$range"
    issue="$(open_issue)"
    if [[ -n "$issue" ]]; then
      gh issue comment "$issue" --body "$body"
      echo "Updated #$issue"
    else
      gh label create "$label" --color D93F0B \
        --description "A quality run on main failed" --force >/dev/null
      gh issue create --title "Quality checks failed on main" --label "$label" --body "$body"
    fi
    ;;
  *)
    echo "Nothing to report for result '$result'"
    ;;
esac
