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
#   change is documentation-only, which the changes job, having passed, said, or
#   because the pull request is a draft.
# - engine-check: must pass.
# - quality: must pass on merge_group; skipped otherwise, as it runs only in
#   the merge queue.
#
#   merge-gate.sh --event <event> --docs-only <true|false|> [--draft <true|false>]
#     <job>=<result>...
#
# <event> is the run's event (pull_request or merge_group); --docs-only
# is the changes job's output, empty when it didn't finish; --draft is whether
# the pull request is a draft that runs no macOS job (default false); each
# <result> is a job's result (success, failure, cancelled or skipped). Every job
# above must be given. Prints a line per job. Exits 0 when the gate passes, 1 when it doesn't,
# and 2 on bad input.

set -euo pipefail

jobs="changes lint scripts linux-scripts native engine-check quality"

die() {
  echo "merge-gate: $1" >&2
  exit 2
}

event="" docs_only="" draft=false event_set=false docs_set=false
results=" "
while (( $# > 0 )); do
  case "$1" in
    --event) event="${2-}"; event_set=true; shift 2 || die "--event needs a value" ;;
    --docs-only) docs_only="${2-}"; docs_set=true; shift 2 || die "--docs-only needs a value" ;;
    --draft) draft="${2-}"; shift 2 || die "--draft needs a value" ;;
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
[[ "$docs_only" =~ ^(true|false)?$ ]] || die "--docs-only must be true, false or empty"
[[ "$draft" =~ ^(true|false)$ ]] || die "--draft must be true or false"
[[ "$draft" == false || "$event" == pull_request ]] || die "only a pull request can be a draft"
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
if [[ "$draft" == true || ( "$docs_only" == true && "$(result_of changes)" == success ) ]]; then
  expect scripts success skipped
  expect native success skipped
else
  expect scripts success
  expect native success
fi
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
