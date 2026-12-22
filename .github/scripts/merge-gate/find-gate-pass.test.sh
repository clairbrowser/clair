#!/bin/bash
# Tests for find-gate-pass.sh, in a scratch repository with a fake gh that
# serves the records (artifacts) named for a tree, and each run and its jobs,
# from files.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/find-gate-pass.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

repo="$work/repo"
git init -q "$repo"
git -C "$repo" config user.name test
git -C "$repo" config user.email test@example.com
git -C "$repo" config commit.gpgsign false
echo one >"$repo/file"
git -C "$repo" add -A
git -C "$repo" commit -q -m one
first="$(git -C "$repo" rev-parse HEAD)"
echo two >"$repo/file"
git -C "$repo" commit -q -a -m two
tree="$(git -C "$repo" rev-parse "HEAD^{tree}")"
first_tree="$(git -C "$repo" rev-parse "$first^{tree}")"

# The fake serves, from $FAKE: artifacts-<name> (the records' lines, as the
# script's --jq prints them), run-<id> (the run's line) and jobs-<id> (a
# "<name>|<conclusion>" line for each job; it prints the conclusions of the
# job the --jq names). FAKE_FAIL names the kind of call that fails.
fake="$work/fake"
mkdir "$work/bin" "$fake"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
[[ "$1" == api ]] || exit 1
path="${2%%\?*}"
case "$path" in
  */actions/artifacts)
    [[ "${FAKE_FAIL-}" != artifacts ]] || exit 1
    name="${2#*\?name=}"
    name="${name%%&*}"
    cat "$FAKE/artifacts-$name" 2>/dev/null || true ;;
  */actions/runs/*/jobs)
    [[ "${FAKE_FAIL-}" != jobs ]] || exit 1
    id="${path%/jobs}"
    id="${id##*/}"
    wanted="${4#*.name == \"}"
    wanted="${wanted%%\"*}"
    while IFS='|' read -r job conclusion; do
      [[ "$job" != "$wanted" ]] || echo "$conclusion"
    done <"$FAKE/jobs-$id" ;;
  */actions/runs/*)
    [[ "${FAKE_FAIL-}" != run ]] || exit 1
    cat "$FAKE/run-${path##*/}" ;;
  *) exit 1 ;;
esac
FAKE
chmod +x "$work/bin/gh"

url() { echo "https://github.com/clairbrowser/clair/actions/runs/$1"; }

# record <job> <tree> <run> [<head repository>]: a record of that job on that
# tree, left by that run, the run's number as its minute.
record() {
  printf '2026-12-21T10:%02d:00Z %s 1 %s\n' "$3" "$3" "${4-1}" >>"$fake/artifacts-gate-pass-$1-$2"
}

# a_run <id> [<path> [<event> [<head repository>]]]: a run of ci.yml for a
# pull request of this repository, unless told otherwise, whose jobs passed.
a_run() {
  echo "${2-.github/workflows/ci.yml} ${3-pull_request} 1 ${4-1} $(url "$1")" >"$fake/run-$1"
  printf '%s\n' "Changes|success" "Script tests|success" "Native layer build and tests|success" \
    "Merge gate|success" >"$fake/jobs-$1"
}

# jobs <id> <name>|<conclusion>...: replaces the run's jobs.
jobs() {
  local id="$1"
  shift
  printf '%s\n' "$@" >"$fake/jobs-$id"
}

reset() {
  rm -f "${fake:?}"/*
}

run() {
  : >"$work/log"
  (cd "$repo" && PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" FAKE="$fake" \
    "$script" "$@" >"$work/out" 2>"$work/err")
}

check_exit() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $actual, expected $expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

check_out() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/out")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: printed '$(cat "$work/out")', expected '$expected'"
    cat "$work/err"
    failures=$((failures + 1))
  fi
}

check_calls() {
  local name="$1" pattern="$2" expected="$3" count
  count="$(grep -cE -- "$pattern" "$work/log")"
  if [[ "$count" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: $count calls matching '$pattern', expected $expected"
    cat "$work/log"
    failures=$((failures + 1))
  fi
}

# The record's name, which ci.yml uploads under.
run --job scripts --name
check_exit "--name passes" 0 $?
check_out "it prints the job and HEAD's tree" "gate-pass-scripts-$tree"
check_calls "it calls no gh" "." 0
run --job native --commit "$first" --name
check_out "it prints the tree of the commit given" "gate-pass-native-$first_tree"

# A pull request's run that passed the job on the tree.
record scripts "$tree" 7
a_run 7
run --job scripts
check_exit "a run that passed the job on the tree is found" 0 $?
check_out "it prints that run's URL" "$(url 7)"
check_calls "it asks for the records by name" "actions/artifacts\?name=gate-pass-scripts-$tree&per_page=20 " 1
check_calls "it asks for the job's latest attempt, by its name" 'runs/7/jobs\?filter=latest.*name == "Script tests"' 1

# Each job has its own records, and each tree its own.
run --job native
check_exit "the other job's record doesn't count" 1 $?
check_out "no match prints nothing" ""
check_calls "no record means no run is read" "actions/runs/" 0
run --job scripts --commit "$first"
check_exit "another tree's record doesn't count" 1 $?

# The native job, by its own name, and a merge group's run.
reset
record native "$tree" 8
a_run 8 .github/workflows/ci.yml merge_group
run --job native
check_exit "a merge group's run that passed the job counts" 0 $?
check_calls "it asks for the native job by its name" 'name == "Native layer build and tests"' 1

# The job's conclusion decides, not the record's existence or the run's.
for conclusion in failure cancelled skipped null; do
  jobs 8 "Native layer build and tests|$conclusion" "Script tests|success"
  run --job native
  check_exit "a job that ended '$conclusion' doesn't count" 1 $?
done
jobs 8 "Script tests|success"
run --job native
check_exit "a run without the job doesn't count" 1 $?
jobs 8 "Native layer build and tests|success" "Native layer build and tests|failure"
run --job native
check_exit "two jobs of that name don't count" 1 $?
jobs 8 "Native layer build and tests|success" "Script tests|failure" "Merge gate|failure"
run --job native
check_exit "the job's pass counts in a run that failed elsewhere" 0 $?
jobs 8 "Quality / Native layer build and tests|success"
run --job native
check_exit "a called workflow's job of that name doesn't count" 1 $?

# Only ci.yml's runs for pull requests and merge groups of this repository.
reset
record scripts "$tree" 9
a_run 9 .github/workflows/other.yml
run --job scripts
check_exit "another workflow's record doesn't count" 1 $?
check_calls "its jobs aren't read" "runs/9/jobs" 0
for event in push workflow_dispatch pull_request_target; do
  a_run 9 .github/workflows/ci.yml "$event"
  run --job scripts
  check_exit "a run for '$event' doesn't count" 1 $?
done
a_run 9 .github/workflows/ci.yml pull_request 2
run --job scripts
check_exit "a run whose head is a fork doesn't count" 1 $?
a_run 9 .github/workflows/ci.yml pull_request null
run --job scripts
check_exit "a run whose head repository is gone doesn't count" 1 $?
reset
record scripts "$tree" 9 2
a_run 9
run --job scripts
check_exit "a record from a fork's run doesn't count" 1 $?
check_calls "its run isn't read" "actions/runs/" 0

# The newest run that counts wins, and a run is read once.
reset
record scripts "$tree" 3
record scripts "$tree" 5
record scripts "$tree" 4
record scripts "$tree" 5
a_run 3
a_run 4
a_run 5
run --job scripts
check_out "the newest run wins" "$(url 5)"
jobs 5 "Script tests|failure"
run --job scripts
check_out "an older run that passed is found after a newer one that didn't" "$(url 4)"
check_calls "a run with two records is read once" "actions/runs/5 " 1

# The limit is passed on.
run --job scripts --limit 5
check_calls "the limit is passed on" "&per_page=5 " 1

# gh failures aren't mistaken for "no run".
for kind in artifacts run jobs; do
  FAKE_FAIL="$kind" run --job scripts
  check_exit "a failed lookup of the $kind exits 2" 2 $?
  check_out "and prints no URL" ""
done
reset
printf '2026-12-21T10:01:00Z 1;id 1 1\n' >"$fake/artifacts-gate-pass-scripts-$tree"
run --job scripts
check_exit "a record with a run that isn't a number is refused" 2 $?

# Bad input is refused.
run
check_exit "a missing job is refused" 2 $?
run --job lint
check_exit "an unknown job is refused" 2 $?
run --job scripts --commit nosuchcommit
check_exit "an unknown commit is refused" 2 $?
run --job scripts --commit "--output=x"
check_exit "an option as the commit is refused" 2 $?
run --job scripts --limit 0
check_exit "a zero limit is refused" 2 $?
run --job scripts --limit "5&name=x"
check_exit "a limit with a query in it is refused" 2 $?
run --job scripts --verbose
check_exit "an unknown option is refused" 2 $?

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
