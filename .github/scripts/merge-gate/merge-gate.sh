#!/bin/bash
# The merge gate's verdict: the Merge gate job in ci.yml runs it after every
# other job of the gate, whatever their results, and passes only if this does
# (build-pipeline spec, "Verdict of the merge gate"). GitHub counts a skipped
# required check as passed, and a job is skipped when a job it needs fails, so
# the gate accepts a skipped job only where the table below says the job
# doesn't run, and fails one that ran where it shouldn't have.
#
#   merge-gate.sh --event <event> --area <area>=<true|false|>... <job>=<result>...
#
# <event> is the run's event (pull_request or merge_group). Each --area is an
# output of the Changes job (changed-areas.sh), empty when that job didn't
# finish; each <result> is a job's result (success, failure, cancelled or
# skipped). Every job, and every area the table names, must be given. Prints a
# line per job. Exits 0 when the gate passes, 1 when it doesn't, and 2 on bad
# input.

set -euo pipefail

# When each job runs, by event:
#   always   on every run: it must pass.
#   never    on no run of that event: it must be skipped.
#   <area>   only when the Changes job said the area changed: it must pass
#            then, and be skipped when the area didn't change. When the
#            Changes job said nothing, it must pass, so a skip fails.
# The macOS jobs run in the merge queue only. The patch check isn't here: the
# engine check needs it, and fails unless it passed or was skipped.
#
# job              pull_request    merge_group
rules="
changes            always          always
lint               always          always
linux-scripts      linux_scripts   linux_scripts
engine-check       always          always
native             never           native
scripts            never           mac_scripts
runtime-compile    never           runtime_build
probe-compile      never           probe_build
"

die() {
  echo "merge-gate: $1" >&2
  exit 2
}

jobs=" " needed_areas=" "
while read -r job on_pull_request on_merge_group; do
  [[ -n "$job" ]] || continue
  jobs+="$job "
  for rule in "$on_pull_request" "$on_merge_group"; do
    [[ "$rule" == always || "$rule" == never || "$needed_areas" == *" $rule "* ]] || needed_areas+="$rule "
  done
done <<<"$rules"

event="" event_set=false
results=" " areas=" "
while (( $# > 0 )); do
  case "$1" in
    --event) event="${2-}"; event_set=true; shift 2 || die "--event needs a value" ;;
    --area)
      (( $# >= 2 )) || die "--area needs a value"
      [[ "$2" == *=* ]] || die "--area takes <area>=<true|false|>"
      area="${2%%=*}" value="${2#*=}"
      [[ "$needed_areas" == *" $area "* ]] || die "unknown area '$area'"
      [[ "$areas" != *" $area="* ]] || die "area '$area' given twice"
      [[ "$value" =~ ^(true|false)?$ ]] || die "area '$area' must be true, false or empty"
      areas+="$area=$value "
      shift 2 ;;
    -*) die "unknown argument '$1'" ;;
    *=*)
      job="${1%%=*}" result="${1#*=}"
      [[ "$jobs" == *" $job "* ]] || die "unknown job '$job'"
      [[ "$results" != *" $job="* ]] || die "job '$job' given twice"
      [[ "$result" =~ ^(success|failure|cancelled|skipped)$ ]] || die "job '$job' has an unknown result '$result'"
      results+="$job=$result "
      shift ;;
    *) die "unknown argument '$1'" ;;
  esac
done
[[ "$event_set" == true ]] || die "--event is required"
[[ "$event" =~ ^(pull_request|merge_group)$ ]] || die "unknown event '$event'"
for area in $needed_areas; do
  [[ "$areas" == *" $area="* ]] || die "no --area given for '$area'"
done
for job in $jobs; do
  [[ "$results" == *" $job="* ]] || die "no result given for '$job'"
done

# value_of <list> <name>: the value given for the name in " name=value " pairs.
value_of() {
  local rest="${1#* "$2"=}"
  echo "${rest%% *}"
}

failed=0
while read -r job on_pull_request on_merge_group; do
  [[ -n "$job" ]] || continue
  if [[ "$event" == pull_request ]]; then rule="$on_pull_request"; else rule="$on_merge_group"; fi
  case "$rule" in
    always) expected=success why="" ;;
    never) expected=skipped why=" (it doesn't run for a $event)" ;;
    *)
      case "$(value_of "$areas" "$rule")" in
        true) expected=success why=" ($rule changed)" ;;
        false) expected=skipped why=" ($rule didn't change)" ;;
        *) expected=success why=" (the Changes job didn't say whether $rule changed)" ;;
      esac ;;
  esac
  result="$(value_of "$results" "$job")"
  if [[ "$result" == "$expected" ]]; then
    echo "ok       $job: $result$why"
  else
    echo "FAIL     $job: $result, expected $expected$why"
    failed=1
  fi
done <<<"$rules"

if (( failed )); then
  echo "The merge gate failed: see the jobs above."
  exit 1
fi
echo "The merge gate passed."
