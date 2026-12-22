#!/bin/bash
# Tests for merge-gate.sh.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/merge-gate.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

# What the lookup said of each macOS job, for the calls that follow.
scripts_passed=false native_passed=false

# gate <event> <docs-only> [<job>=<result>...]: every job passes unless given,
# with the engine check and the quality checks as the event expects.
gate() {
  local event="$1" docs="$2" engine=success quality=skipped
  shift 2
  [[ "$event" != merge_group ]] || quality=success
  "$script" --event "$event" --docs-only "$docs" \
    --scripts-passed "$scripts_passed" --native-passed "$native_passed" changes=success lint=success \
    scripts=success linux-scripts=success native=success engine-check="$engine" \
    quality="$quality" "$@" >"$work/out" 2>&1
}

# A job given twice is refused, so the overrides go through this instead.
override() {
  local event="$1" docs="$2" job args=() engine=success quality=skipped
  shift 2
  [[ "$event" != merge_group ]] || quality=success
  local -a defaults=(changes=success lint=success scripts=success linux-scripts=success
    native=success "engine-check=$engine" "quality=$quality")
  for job in "${defaults[@]}"; do
    [[ " $* " == *" ${job%%=*}="* ]] || args+=("$job")
  done
  "$script" --event "$event" --docs-only "$docs" \
    --scripts-passed "$scripts_passed" --native-passed "$native_passed" \
    ${args[@]+"${args[@]}"} "$@" >"$work/out" 2>&1
}

check() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $actual, expected $expected"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

# Everything passed.
gate pull_request false
check "a pull request whose jobs passed passes" 0 $?
grep -q "The merge gate passed" "$work/out"
check "it says so" 0 $?
gate merge_group false
check "a merge group whose jobs and quality checks passed passes" 0 $?

# Documentation-only changes skip the macOS jobs.
override pull_request true scripts=skipped native=skipped
check "a docs-only pull request may skip the macOS jobs" 0 $?
override merge_group true scripts=skipped native=skipped
check "a docs-only merge group may skip the macOS jobs" 0 $?
gate pull_request true
check "a docs-only pull request whose macOS jobs ran passes" 0 $?
override pull_request true scripts=failure native=skipped
check "a docs-only pull request whose script tests failed fails" 1 $?

# A skip that isn't for documentation fails.
override pull_request false scripts=skipped
check "skipped script tests fail a code change" 1 $?
grep -q "FAIL     scripts: skipped, expected success" "$work/out"
check "it names the job, its result and the expected one" 0 $?
override pull_request false native=skipped
check "a skipped native build fails a code change" 1 $?
override pull_request "" scripts=skipped native=skipped
check "skipped macOS jobs fail when the changes job said nothing" 1 $?
override pull_request true changes=failure scripts=skipped native=skipped
check "skipped macOS jobs fail when the changes job failed, whatever it said" 1 $?
override pull_request true changes=cancelled
check "a cancelled changes job fails" 1 $?
override pull_request false lint=skipped
check "skipped lint fails" 1 $?
override pull_request true lint=skipped scripts=skipped native=skipped
check "skipped lint fails a docs-only change" 1 $?

# A merge group may skip a macOS job that a run already passed on its tree.
scripts_passed=true native_passed=true
override merge_group false scripts=skipped native=skipped
check "a merge group may skip both macOS jobs when each already passed on its tree" 0 $?
gate merge_group false
check "a merge group whose macOS jobs ran anyway passes" 0 $?
override merge_group false scripts=failure native=skipped
check "a merge group whose script tests ran and failed fails" 1 $?
override merge_group false scripts=cancelled native=skipped
check "a merge group whose script tests were cancelled fails" 1 $?
override merge_group false changes=failure scripts=skipped native=skipped
check "skipped macOS jobs fail when the changes job failed, whatever the lookup said" 1 $?
override merge_group false scripts=skipped native=skipped quality=skipped
check "skipped quality checks still fail a merge group whose macOS jobs were skipped" 1 $?
override pull_request false scripts=skipped native=skipped
check "a pull request may not skip the macOS jobs for a passed run" 1 $?
scripts_passed=true native_passed=false
override merge_group false scripts=skipped
check "a merge group may skip the script tests alone" 0 $?
override merge_group false native=skipped
check "a merge group may not skip the native build when only the script tests passed before" 1 $?
grep -q "FAIL     native: skipped, expected success" "$work/out"
check "it names the native build" 0 $?
scripts_passed=false native_passed=true
override merge_group false native=skipped
check "a merge group may skip the native build alone" 0 $?
override merge_group false scripts=skipped
check "a merge group may not skip the script tests when only the native build passed before" 1 $?
for said in false ""; do
  scripts_passed="$said" native_passed="$said"
  override merge_group false scripts=skipped native=skipped
  check "skipped macOS jobs fail a merge group when the lookup said '$said'" 1 $?
done
scripts_passed=false native_passed=false

# The Linux script tests run on every event, documentation-only or not.
for event in pull_request merge_group; do
  override "$event" false linux-scripts=skipped
  check "skipped Linux script tests fail a $event" 1 $?
  override "$event" true linux-scripts=skipped scripts=skipped native=skipped
  check "skipped Linux script tests fail a docs-only $event" 1 $?
done
grep -q "FAIL     linux-scripts: skipped, expected success" "$work/out"
check "it names the Linux script tests" 0 $?
override merge_group true scripts=skipped native=skipped
check "a docs-only merge group whose Linux script tests passed passes" 0 $?

# Each job's failure fails the gate.
for job in changes lint scripts linux-scripts native engine-check; do
  override pull_request false "$job=failure"
  check "a failed $job fails the gate" 1 $?
  override pull_request false "$job=cancelled"
  check "a cancelled $job fails the gate" 1 $?
done

# The engine check.
override pull_request false engine-check=skipped
check "a skipped engine check fails a pull request" 1 $?
override merge_group false engine-check=skipped
check "a skipped engine check fails a merge group" 1 $?

# The quality checks.
override merge_group false quality=skipped
check "skipped quality checks fail a merge group" 1 $?
override merge_group false quality=failure
check "failed quality checks fail a merge group" 1 $?
override merge_group false quality=cancelled
check "cancelled quality checks fail a merge group" 1 $?
override merge_group true scripts=skipped native=skipped quality=skipped
check "skipped quality checks fail a docs-only merge group" 1 $?
override pull_request false quality=success
check "quality checks that ran on a pull request fail, as they never should" 1 $?
override pull_request false quality=failure
check "failed quality checks fail a pull request" 1 $?

# Bad input is refused.
"$script" --event pull_request --docs-only false --scripts-passed false --native-passed false \
  changes=success >"$work/out" 2>&1
check "a missing job is refused" 2 $?
"$script" --event pull_request --docs-only false --scripts-passed false --native-passed false \
  changes=success lint=success scripts=success \
  native=success engine-check=success quality=skipped >"$work/out" 2>&1
check "a missing Linux script tests result is refused" 2 $?
grep -q "no result given for 'linux-scripts'" "$work/out"
check "it names the missing job" 0 $?
gate pull_request false changes=success
check "a job given twice is refused" 2 $?
gate pull_request false other=success
check "an unknown job is refused" 2 $?
override pull_request false lint=passed
check "an unknown result is refused" 2 $?
gate workflow_dispatch false
check "an unknown event is refused" 2 $?
gate push false
check "a push is refused, as ci.yml doesn't run for one" 2 $?
gate pull_request yes
check "an unknown docs-only value is refused" 2 $?
"$script" --docs-only false --scripts-passed false --native-passed false \
  changes=success lint=success scripts=success linux-scripts=success \
  native=success engine-check=success quality=skipped >"$work/out" 2>&1
check "a missing event is refused" 2 $?
"$script" --event pull_request --scripts-passed false --native-passed false \
  changes=success lint=success scripts=success \
  linux-scripts=success native=success engine-check=success quality=skipped >"$work/out" 2>&1
check "a missing docs-only value is refused" 2 $?
"$script" --event merge_group --docs-only false --scripts-passed true \
  changes=success lint=success scripts=skipped \
  linux-scripts=success native=success engine-check=success quality=success >"$work/out" 2>&1
check "a missing native-passed value is refused" 2 $?
"$script" --event merge_group --docs-only false --native-passed true \
  changes=success lint=success scripts=success \
  linux-scripts=success native=skipped engine-check=success quality=success >"$work/out" 2>&1
check "a missing scripts-passed value is refused" 2 $?
scripts_passed=yes
gate merge_group false
check "an unknown scripts-passed value is refused" 2 $?
scripts_passed=false native_passed=1
gate merge_group false
check "an unknown native-passed value is refused" 2 $?
native_passed=false
gate pull_request false --verbose
check "an unknown option is refused" 2 $?

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
