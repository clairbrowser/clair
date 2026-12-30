#!/bin/bash
# Tests for merge-gate.sh.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/merge-gate.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

areas="linux_scripts native mac_scripts runtime_build worker"
linux_area_jobs="linux-scripts worker-build"
macos_jobs="clairui scripts"

# gate <event> <changed areas> [<job>=<result>...]: runs the gate with every
# area in the list as true and the others as false. A job passes unless its
# result is given, but for those the event and the areas leave out, which are
# skipped. "none" is no area, and "unknown" gives every area as empty, as when
# the Changes job didn't finish.
gate() {
  local event="$1" changed="$2" area job rule result args=()
  shift 2
  for area in $areas; do
    if [[ "$changed" == unknown ]]; then
      args+=(--area "$area=")
    elif [[ " $changed " == *" $area "* ]]; then
      args+=(--area "$area=true")
    else
      args+=(--area "$area=false")
    fi
  done
  for job in changes lint $linux_area_jobs engine-check $macos_jobs; do
    [[ " $* " != *" $job="* ]] || continue
    case "$job" in
      linux-scripts) rule="linux_scripts" ;;
      worker-build) rule="worker" ;;
      clairui) rule="native" ;;
      scripts) rule="mac_scripts runtime_build" ;;
      *) rule=always ;;
    esac
    result=success
    if [[ "$rule" != always ]]; then
      result=skipped
      for area in $rule; do
        [[ " $changed " != *" $area "* ]] || result=success
      done
      [[ "$event" != pull_request || " $linux_area_jobs " == *" $job "* ]] || result=skipped
    fi
    args+=("$job=$result")
  done
  "$script" --event "$event" "${args[@]}" "$@" >"$work/out" 2>&1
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

# A pull request runs no macOS job, whatever changed.
gate pull_request none
check "a pull request that changes no area passes with only the jobs that always run" 0 $?
grep -q "The merge gate passed" "$work/out"
check "it says so" 0 $?
gate pull_request "$areas"
check "a pull request that changes every area passes with its macOS jobs skipped" 0 $?
grep -q "ok       clairui: skipped (it doesn't run for a pull_request)" "$work/out"
check "it says why a macOS job was skipped" 0 $?
for job in $macos_jobs; do
  gate pull_request "$areas" "$job=success"
  check "a pull request whose $job job ran fails, though the job passed" 1 $?
  gate pull_request "$areas" "$job=failure"
  check "a pull request whose $job job ran and failed fails" 1 $?
done
grep -q "FAIL     scripts: failure, expected skipped (it doesn't run for a pull_request)" "$work/out"
check "it names the job, its result and the expected one" 0 $?

# A merge group runs each macOS job whose area changed, and no other.
gate merge_group none
check "a merge group that changes no area passes with its macOS jobs skipped" 0 $?
gate merge_group "$areas"
check "a merge group that changes every area passes when every job passed" 0 $?
while read -r job area; do
  gate merge_group "$area"
  check "a merge group that changes only $area passes when $job ran alone" 0 $?
  gate merge_group "$area" "$job=skipped"
  check "a merge group that changes $area fails when $job was skipped" 1 $?
  gate merge_group "$area" "$job=failure"
  check "a merge group that changes $area fails when $job failed" 1 $?
  gate merge_group "$area" "$job=cancelled"
  check "a merge group that changes $area fails when $job was cancelled" 1 $?
  gate merge_group none "$job=success"
  check "a merge group that doesn't change $area fails when $job ran" 1 $?
done <<'EOF'
clairui native
scripts mac_scripts
scripts runtime_build
EOF
gate merge_group native scripts=success
grep -q "FAIL     scripts: success, expected skipped (mac_scripts or runtime_build didn't change)" "$work/out"
check "it says which areas a job that ran belongs to" 0 $?
gate merge_group runtime_build
grep -q "ok       scripts: success (mac_scripts or runtime_build changed)" "$work/out"
check "the script tests job runs for the runtime tests alone" 0 $?
gate merge_group "mac_scripts runtime_build"
check "a merge group that changes both of a job's areas passes when it ran" 0 $?
gate merge_group "native mac_scripts" clairui=success scripts=failure
check "a merge group fails when one of two macOS jobs failed" 1 $?

# The Linux jobs with an area run by it on both events.
for event in pull_request merge_group; do
  while read -r job area; do
    gate "$event" "$area"
    check "a $event that changes $area passes when $job passed" 0 $?
    gate "$event" "$area" "$job=skipped"
    check "a $event that changes $area fails when $job was skipped" 1 $?
    gate "$event" "$area" "$job=failure"
    check "a $event that changes $area fails when $job failed" 1 $?
    gate "$event" none "$job=success"
    check "a $event that doesn't change $area fails when $job ran" 1 $?
  done <<'EOF'
linux-scripts linux_scripts
worker-build worker
EOF
done

# The Changes job said nothing: no job may pass by being skipped.
gate merge_group unknown changes=failure clairui=skipped scripts=skipped linux-scripts=skipped worker-build=skipped
check "a merge group whose Changes job failed fails" 1 $?
for job in $linux_area_jobs $macos_jobs; do
  grep -q "FAIL     $job: skipped, expected success (the Changes job didn't say" "$work/out"
  check "it fails the skipped $job job when no area is known" 0 $?
done
gate merge_group unknown clairui=skipped scripts=skipped linux-scripts=skipped worker-build=skipped
check "skipped jobs fail when the areas are empty, even if the Changes job passed" 1 $?
"$script" --event merge_group --area linux_scripts=false --area native=false --area mac_scripts=false \
  --area runtime_build= --area worker=false changes=success lint=success linux-scripts=skipped worker-build=skipped engine-check=success \
  clairui=skipped scripts=skipped >"$work/out" 2>&1
check "a job skipped with one of its two areas unknown fails" 1 $?
"$script" --event merge_group --area linux_scripts=false --area native=false --area mac_scripts=true \
  --area runtime_build= --area worker=false changes=success lint=success linux-scripts=skipped worker-build=skipped engine-check=success \
  clairui=skipped scripts=success >"$work/out" 2>&1
check "a job that ran because one of its two areas changed passes, the other unknown" 0 $?
gate pull_request unknown changes=cancelled linux-scripts=skipped worker-build=skipped
check "a pull request whose Changes job was cancelled fails" 1 $?
gate merge_group "$areas" changes=failure
check "a failed Changes job fails the gate, whatever it said" 1 $?

# The jobs that always run.
for event in pull_request merge_group; do
  for job in changes lint engine-check; do
    for result in failure cancelled skipped; do
      gate "$event" none "$job=$result"
      check "a $event whose $job job was $result fails" 1 $?
    done
  done
done

# Bad input is refused.
"$script" --event pull_request --area linux_scripts=false --area native=false --area mac_scripts=false \
  --area runtime_build=false --area worker=false changes=success >"$work/out" 2>&1
check "a missing job is refused" 2 $?
grep -q "no result given for 'lint'" "$work/out"
check "it names the missing job" 0 $?
"$script" --event merge_group --area linux_scripts=false --area native=false --area mac_scripts=false \
  --area worker=false changes=success lint=success linux-scripts=skipped worker-build=skipped engine-check=success \
  clairui=skipped scripts=skipped >"$work/out" 2>&1
check "a missing area is refused" 2 $?
grep -q "no --area given for 'runtime_build'" "$work/out"
check "it names the missing area" 0 $?
"$script" --area linux_scripts=false --area native=false --area mac_scripts=false \
  --area runtime_build=false --area worker=false changes=success lint=success linux-scripts=skipped worker-build=skipped \
  engine-check=success clairui=skipped scripts=skipped >"$work/out" 2>&1
check "a missing event is refused" 2 $?
gate pull_request none changes=success changes=success
check "a job given twice is refused" 2 $?
gate pull_request none other=success
check "an unknown job is refused" 2 $?
gate pull_request none runtime-compile=skipped
check "a job the gate no longer has is refused" 2 $?
gate pull_request none lint=passed
check "an unknown result is refused" 2 $?
gate workflow_dispatch none
check "an unknown event is refused" 2 $?
gate push none
check "a push is refused, as ci.yml doesn't run for one" 2 $?
gate pull_request none --area native=false
check "an area given twice is refused" 2 $?
gate pull_request none --area patch=true
check "an area no job runs by is refused" 2 $?
gate pull_request none --area docs=true
check "an unknown area is refused" 2 $?
"$script" --event pull_request --area native=yes >"$work/out" 2>&1
check "an unknown area value is refused" 2 $?
"$script" --event pull_request --area native >"$work/out" 2>&1
check "an area without a value is refused" 2 $?
gate pull_request none --verbose
check "an unknown option is refused" 2 $?

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
