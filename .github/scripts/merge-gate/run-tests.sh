#!/bin/bash
# Runs test scripts a few at a time: the merge gate's macOS script tests
# (ci.yml) use it. Each test's output goes to a file and is printed whole when
# the test finishes, under a "==> <test>" line that gives its result and time,
# so no two tests' output interleave. A test still running after the timeout
# is stopped, with everything it started, and counts as failed. Every minute,
# a line names the tests still running.
#
#   run-tests.sh [--jobs <n>] [--timeout <seconds>] [--serial <test>]...
#                [--skip <test>]... <test>...
#
# The tests start in the order given, up to <n> at once (default 3); a test
# given twice runs once, in its first place. Each --serial test runs alone,
# after all the others, in the order given, whether or not it is also listed
# as a <test>: for tests that mustn't share the machine with others. A --skip
# test doesn't run, even when it is listed. --timeout is per test (default
# 600). Exits 0 when every test passed, 1 when any failed or timed out, naming
# them, and 2 on bad input.
#
# For tests only: RUN_TESTS_STATUS_INTERVAL replaces the minute between the
# lines naming the tests still running, and RUN_TESTS_GRACE the 10 seconds a
# timed-out test has to exit before it is killed.

set -euo pipefail

die() {
  echo "run-tests: $1" >&2
  exit 2
}

parallel=3 timeout=600
status_interval="${RUN_TESTS_STATUS_INTERVAL:-60}"
grace="${RUN_TESTS_GRACE:-10}"
tests=() serial=() skip=()
while (( $# > 0 )); do
  case "$1" in
    --jobs) parallel="${2-}"; shift 2 || die "--jobs needs a value" ;;
    --timeout) timeout="${2-}"; shift 2 || die "--timeout needs a value" ;;
    --serial) [[ -n "${2-}" ]] || die "--serial needs a test"; serial+=("$2"); shift 2 ;;
    --skip) [[ -n "${2-}" ]] || die "--skip needs a test"; skip+=("$2"); shift 2 ;;
    --) shift; tests+=("$@"); break ;;
    -*) die "unknown option '$1'" ;;
    *) tests+=("$1"); shift ;;
  esac
done
[[ "$parallel" =~ ^[1-9][0-9]*$ ]] || die "--jobs must be a whole number of 1 or more"
[[ "$timeout" =~ ^[1-9][0-9]*$ ]] || die "--timeout must be a whole number of seconds"
[[ "$status_interval" =~ ^[1-9][0-9]*$ ]] || die "RUN_TESTS_STATUS_INTERVAL must be a whole number of seconds"
[[ "$grace" =~ ^[0-9]+$ ]] || die "RUN_TESTS_GRACE must be a whole number of seconds"

# listed <name> [<list>...]: whether the name is in the list.
listed() {
  local name="$1" item
  shift
  for item in "$@"; do
    [[ "$item" != "$name" ]] || return 0
  done
  return 1
}

# The two queues: parallel, then serial, each without repeats or skipped tests.
parallel_queue=() serial_queue=()
for test in ${tests[@]+"${tests[@]}"}; do
  if ! listed "$test" ${skip[@]+"${skip[@]}"} ${serial[@]+"${serial[@]}"} \
      ${parallel_queue[@]+"${parallel_queue[@]}"}; then
    parallel_queue+=("$test")
  fi
done
for test in ${serial[@]+"${serial[@]}"}; do
  if ! listed "$test" ${skip[@]+"${skip[@]}"} ${serial_queue[@]+"${serial_queue[@]}"}; then
    serial_queue+=("$test")
  fi
done
(( ${#parallel_queue[@]} + ${#serial_queue[@]} > 0 )) || die "no tests to run"
for test in ${parallel_queue[@]+"${parallel_queue[@]}"} ${serial_queue[@]+"${serial_queue[@]}"}; do
  [[ -f "$test" && -x "$test" ]] || die "not an executable file: $test"
done

work="$(mktemp -d)"
# The running tests, slot by slot: process ID (also its process group's ID),
# name, log file and start time, the time it was told to stop, if it was, and
# the processes it had started by then.
run_pid=() run_name=() run_log=() run_start=() run_stopped=() run_tree=()
started=0 active=0 passed=0
failed=()

# descendants <pid>: the processes descended from it, one per line.
descendants() {
  local child
  for child in $(pgrep -P "$1" || true); do
    echo "$child"
    descendants "$child"
  done
}

# tree <pgid>: the processes in a test's process group and those descended
# from them, even in a group of their own, such as the tests of a run-tests.sh
# that the test runs.
tree() {
  local member
  for member in $(pgrep -g "$1" || true); do
    echo "$member"
    descendants "$member"
  done
}

# kill_processes [<pid>...]: kills each process and any group it leads.
kill_processes() {
  local pid
  for pid in "$@"; do
    kill -KILL -- "-$pid" 2>/dev/null || true
    kill -KILL "$pid" 2>/dev/null || true
  done
}

# kill_group <pgid> [<pid>...]: kills a test's process group, the tree, and
# the given processes with any group each leads: those the test had started
# when it was told to stop, which may since have lost their parent.
kill_group() {
  # shellcheck disable=SC2046 # a list of process IDs
  kill_processes $(tree "$1") "${@:2}"
  kill -KILL -- "-$1" 2>/dev/null || true
}

# On the way out, stops every test still running and what it started: first
# asking, so that a test can clean up, then for good, along with what each had
# started before it was asked. jobs -p also lists a test started just before
# an interrupt, before its slot recorded it.
cleanup() {
  local i pid groups="" saved=""
  trap '' INT TERM
  for pid in $(jobs -p); do
    saved+=" $(tree "$pid" | tr '\n' ' ')"
    if kill -TERM -- "-$pid" 2>/dev/null; then
      groups+=" $pid"
    fi
  done
  # The trees saved at timeouts, of tests not yet finished.
  for i in ${run_pid[@]+"${!run_pid[@]}"}; do
    [[ -z "${run_pid[$i]}" ]] || saved+=" ${run_tree[$i]-}"
  done
  if [[ -n "$groups" ]]; then
    sleep 1
    for pid in $groups; do
      kill_group "$pid"
    done
  fi
  # Even when a test's own group is gone, as for a timed-out test whose leader
  # exited just before the interrupt.
  # shellcheck disable=SC2086 # a list of process IDs
  kill_processes $saved
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# start <test>: runs it in a free slot.
start() {
  local test="$1" command="$1" slot=0 log
  while [[ -n "${run_pid[$slot]-}" ]]; do
    slot=$((slot + 1))
  done
  started=$((started + 1))
  log="$work/$started.log"
  [[ "$test" == */* ]] || command="./$test" # not looked up on PATH
  # Job control puts the test in a process group of its own, so that a
  # timeout stops whatever it started too. Off again, it reports nothing when
  # a test is stopped.
  set -m
  "$command" >"$log" 2>&1 </dev/null &
  set +m
  run_pid[slot]=$!
  run_name[slot]="$test"
  run_log[slot]="$log"
  run_start[slot]=$SECONDS
  run_stopped[slot]=""
  run_tree[slot]=""
  active=$((active + 1))
}

# finish <slot>: prints the finished test's output and records its result.
finish() {
  local slot="$1" pid="${run_pid[$1]}" test="${run_name[$1]}" status=0 result elapsed
  wait "$pid" 2>/dev/null || status=$?
  # Whatever the test left running goes with it.
  # shellcheck disable=SC2086 # a list of process IDs
  kill_group "$pid" ${run_tree[$slot]}
  elapsed=$((SECONDS - run_start[slot]))
  if [[ -n "${run_stopped[$slot]}" ]]; then
    result="TIMED OUT after ${timeout}s"
    failed+=("$test (timed out)")
  elif (( status == 0 )); then
    result="passed in ${elapsed}s"
    passed=$((passed + 1))
  else
    result="FAILED with exit status $status after ${elapsed}s"
    failed+=("$test")
  fi
  echo "==> $test: $result"
  cat "${run_log[$slot]}"
  if [[ "$result" != passed* && "${GITHUB_ACTIONS-}" == true ]]; then
    echo "::error title=Script test failed::$test: $result"
  fi
  echo
  run_pid[slot]=""
  run_tree[slot]=""
  active=$((active - 1))
}

# poll: finishes each test that exited, stops each that ran out of time, and
# names the ones still running every status_interval seconds.
last_status=$SECONDS
poll() {
  local i now names
  now=$SECONDS
  for i in ${run_pid[@]+"${!run_pid[@]}"}; do
    [[ -n "${run_pid[$i]}" ]] || continue
    if ! kill -0 "${run_pid[$i]}" 2>/dev/null; then
      finish "$i"
    elif [[ -z "${run_stopped[$i]}" ]] && (( now - run_start[i] >= timeout )); then
      run_tree[i]="$(tree "${run_pid[$i]}" | tr '\n' ' ')"
      kill -TERM -- "-${run_pid[$i]}" 2>/dev/null || true
      run_stopped[i]=$now
    elif [[ -n "${run_stopped[$i]}" ]] && (( now - run_stopped[i] >= grace )); then
      # shellcheck disable=SC2086 # a list of process IDs
      kill_group "${run_pid[$i]}" ${run_tree[$i]}
    fi
  done
  if (( now - last_status >= status_interval )); then
    last_status=$now
    names=""
    for i in ${run_pid[@]+"${!run_pid[@]}"}; do
      [[ -z "${run_pid[$i]}" ]] || names+=" ${run_name[$i]} ($((now - run_start[i]))s)"
    done
    [[ -z "$names" ]] || echo "... still running:$names"
  fi
}

# run_all <limit> <test>...: runs the tests, at most <limit> at once.
run_all() {
  local limit="$1" test
  shift
  for test in "$@"; do
    while (( active >= limit )); do
      sleep 0.2
      poll
    done
    start "$test"
  done
  while (( active > 0 )); do
    sleep 0.2
    poll
  done
}

total=$(( ${#parallel_queue[@]} + ${#serial_queue[@]} ))
echo "Running $total tests, $parallel at a time${serial_queue[0]+, then ${#serial_queue[@]} alone}."
echo
(( ${#parallel_queue[@]} == 0 )) || run_all "$parallel" "${parallel_queue[@]}"
(( ${#serial_queue[@]} == 0 )) || run_all 1 "${serial_queue[@]}"

echo "$passed of $total tests passed in ${SECONDS}s."
if (( ${#failed[@]} > 0 )); then
  echo "${#failed[@]} failed:"
  printf '  %s\n' "${failed[@]}"
  exit 1
fi
