#!/bin/bash
# The merge gate's verdict: the Merge gate job in ci.yml runs it after every
# other job of the gate, whatever their results, and passes only if this does
# (build-pipeline spec, "Merge gate verdict"). GitHub counts a skipped required
# check as passed, and a job is skipped when a job it needs fails, so the gate
# accepts a skipped job only where skipping is intended:
#
# - changes, lint, linux-scripts (the Linux script tests, which run on every
#   event): must pass.
# - scripts, native (the macOS jobs): must pass, or be skipped because the
#   change is documentation-only, or, each for itself and in a merge group
#   only, because a run already passed that job on the same file tree
#   (find-gate-pass.sh). The changes job, having passed, said which.
# - engine-check: must pass.
# - quality: must pass on merge_group; skipped otherwise, as it runs only in
#   the merge queue.
#
#   merge-gate.sh --event <event> --docs-only <true|false|> \
#     --scripts-passed <true|false|> --native-passed <true|false|> <job>=<result>...
#
# <event> is the run's event (pull_request or merge_group); --docs-only,
# --scripts-passed and --native-passed are the changes job's outputs, empty
# when it didn't finish or didn't look; each <result> is a
# job's result (success, failure, cancelled or skipped). Every job above must be
# given. Prints a line per job. Exits 0 when the gate passes, 1 when it doesn't,
# and 2 on bad input.

set -euo pipefail

jobs="changes lint scripts linux-scripts native engine-check quality"

die() {
  echo "merge-gate: $1" >&2
  exit 2
}

event="" docs_only="" scripts_passed="" native_passed=""
event_set=false docs_set=false scripts_set=false native_set=false
results=" "
while (( $# > 0 )); do
  case "$1" in
    --event) event="${2-}"; event_set=true; shift 2 || die "--event needs a value" ;;
    --docs-only) docs_only="${2-}"; docs_set=true; shift 2 || die "--docs-only needs a value" ;;
    --scripts-passed) scripts_passed="${2-}"; scripts_set=true; shift 2 || die "--scripts-passed needs a value" ;;
    --native-passed) native_passed="${2-}"; native_set=true; shift 2 || die "--native-passed needs a value" ;;
    *=*)
      job="${1%%=*}" result="${1#*=}"
      [[ " $jobs " == *" $job "* ]] || die "unknown job '$job'"
      [[ "$results" != *" $job="* ]] || die "job '$job' given twice"
      [[ "$result" =~ ^(success|failure|cancelled|skipped)$ ]] || die "job '$job' has an unknown result '$result'"
      results+="$job=$result "
      shift ;;
    *) die "unknown argument '$1'" ;;
  esac
done
[[ "$event_set" == true && "$docs_set" == true ]] || die "--event and --docs-only are required"
[[ "$event" =~ ^(pull_request|merge_group)$ ]] || die "unknown event '$event'"
[[ "$scripts_set" == true && "$native_set" == true ]] || die "--scripts-passed and --native-passed are required"
[[ "$docs_only" =~ ^(true|false)?$ ]] || die "--docs-only must be true, false or empty"
[[ "$scripts_passed" =~ ^(true|false)?$ ]] || die "--scripts-passed must be true, false or empty"
[[ "$native_passed" =~ ^(true|false)?$ ]] || die "--native-passed must be true, false or empty"
for job in $jobs; do
  [[ "$results" == *" $job="* ]] || die "no result given for '$job'"
done

result_of() {
  local rest="${results#* "$1"=}"
  echo "${rest%% *}"
}

failed=0
# expect <job> <result>...: the job's result must be one of those given.
expect() {
  local job="$1" result allowed
  shift
  result="$(result_of "$job")"
  for allowed in "$@"; do
    if [[ "$result" == "$allowed" ]]; then
      echo "ok       $job: $result"
      return
    fi
  done
  echo "FAIL     $job: $result, expected $(echo "$*" | sed 's/ / or /g')"
  failed=1
}

expect changes success
expect lint success
expect linux-scripts success
# expect_macos <job> <passed>: a macOS job may be skipped only for a reason the
# changes job gave, and only if that job passed.
expect_macos() {
  if [[ "$(result_of changes)" == success ]] &&
    [[ "$docs_only" == true || ( "$event" == merge_group && "$2" == true ) ]]; then
    expect "$1" success skipped
  else
    expect "$1" success
  fi
}
expect_macos scripts "$scripts_passed"
expect_macos native "$native_passed"
expect engine-check success
case "$event" in
  merge_group) expect quality success ;;
  *) expect quality skipped ;;
esac

if (( failed )); then
  echo "The merge gate failed: see the jobs above."
  exit 1
fi
echo "The merge gate passed."
