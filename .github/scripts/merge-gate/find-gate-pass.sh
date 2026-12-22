#!/bin/bash
# Finds a run of ci.yml in which one of the merge gate's macOS jobs already
# passed on a commit's file tree, so a merge group doesn't run that job again
# (build-pipeline spec, "Merge gate reuses a passed macOS job";
# reuse-passed-gate-jobs).
#
# A job that passes leaves a record: an artifact named for the job and for the
# tree of the commit it checked out (--name prints that name; ci.yml uploads
# it as the job's last step). The tree is the one the job tested: for a pull
# request, that of the merge of the branch into its base, which the run's own
# head_sha doesn't name. The tree holds ci.yml and every script the job runs,
# so the same tree means the same job on the same files.
#
# A record counts only when its run:
#
# - is a pull_request or merge_group run of .github/workflows/ci.yml,
# - belongs to this repository, not a fork, and
# - has the job, by its name, concluded "success" in its latest attempt.
#
#   find-gate-pass.sh --job <scripts|native> [--commit <rev>] [--limit <n>]
#   find-gate-pass.sh --job <scripts|native> [--commit <rev>] --name
#
# Looks through the <n> newest records (default 20) for the tree of <rev>
# (default HEAD) and prints the URL of the newest run that counts. Exits 0 when
# it finds one, 1 when none does, and 2 on bad input or when gh fails, so that
# a caller can tell "no run" from "couldn't look" and run the job in both
# cases. With --name it prints the record's name and calls no gh. Uses gh, with
# GH_TOKEN and GH_REPO from the environment.

set -euo pipefail

workflow=".github/workflows/ci.yml"
job="" rev=HEAD limit=20 name_only=false

die() {
  echo "find-gate-pass: $1" >&2
  exit 2
}

while (( $# > 0 )); do
  case "$1" in
    --job) job="${2-}"; shift 2 || die "--job needs a value" ;;
    --commit) rev="${2-}"; shift 2 || die "--commit needs a value" ;;
    --limit) limit="${2-}"; shift 2 || die "--limit needs a value" ;;
    --name) name_only=true; shift ;;
    *) die "unknown argument '$1'" ;;
  esac
done

# Each job's name in ci.yml: keep them the same there.
case "$job" in
  scripts) job_name="Script tests" ;;
  native) job_name="Native layer build and tests" ;;
  *) die "--job must be scripts or native" ;;
esac
[[ -n "$rev" && "$rev" != -* ]] || die "--commit must name a commit"
tree="$(git rev-parse --verify --quiet "$rev^{tree}")" || die "no commit '$rev' in this checkout"
[[ "$tree" =~ ^[0-9a-f]{40}$ ]] || die "commit '$rev' has no tree"
[[ "$limit" =~ ^[1-9][0-9]?$ ]] || die "--limit must be a number from 1 to 99"

name="gate-pass-$job-$tree"
if [[ "$name_only" == true ]]; then
  echo "$name"
  exit 0
fi

# "created run repository head-repository" for each record that hasn't
# expired, newest first.
records="$(gh api "repos/{owner}/{repo}/actions/artifacts?name=$name&per_page=$limit" \
  --jq '.artifacts[] | select(.expired | not) | "\(.created_at) \(.workflow_run.id) \(.workflow_run.repository_id) \(.workflow_run.head_repository_id)"')" ||
  die "gh couldn't list the records named $name"
records="$(LC_ALL=C sort -r <<<"$records")"

seen=" "
while read -r _ run repository head_repository; do
  [[ -n "$run" ]] || continue
  [[ "$run" =~ ^[0-9]+$ ]] || die "a record names the run '$run'"
  # A run that left several records, one for each attempt, is read once.
  [[ "$seen" != *" $run "* ]] || continue
  seen+="$run "
  # A fork's run.
  [[ "$repository" =~ ^[0-9]+$ && "$repository" == "$head_repository" ]] || continue

  # The record only names its run, and any workflow can upload an artifact,
  # so the run itself says what it was.
  run_info="$(gh api "repos/{owner}/{repo}/actions/runs/$run" \
    --jq '"\(.path) \(.event) \(.repository.id) \(.head_repository.id) \(.html_url)"')" ||
    die "gh couldn't read run $run"
  read -r path event repository head_repository url <<<"$run_info"
  [[ "$path" == "$workflow" ]] || continue
  [[ "$event" == pull_request || "$event" == merge_group ]] || continue
  [[ "$repository" =~ ^[0-9]+$ && "$repository" == "$head_repository" ]] || continue

  # The job's latest attempt: one that passed, then failed when the run was
  # started again, doesn't count.
  conclusions="$(gh api "repos/{owner}/{repo}/actions/runs/$run/jobs?filter=latest&per_page=100" \
    --jq ".jobs[] | select(.name == \"$job_name\") | .conclusion")" ||
    die "gh couldn't read the jobs of run $run"
  [[ "$conclusions" == success ]] || continue

  echo "$url"
  exit 0
done <<<"$records"

exit 1
