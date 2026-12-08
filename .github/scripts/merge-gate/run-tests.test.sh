#!/bin/bash
# Tests for run-tests.sh. Run directly: ./.github/scripts/merge-gate/run-tests.test.sh
# The tests it runs are small scripts written here, which log when they start
# and end.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/run-tests.sh"
work="$(mktemp -d)"
work="$(cd "$work" && pwd -P)"
trap 'rm -rf "$work"' EXIT
failures=0

check() {
  local name="$1" result="$2"
  if [[ "$result" == pass ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name"
    echo "--- output"
    cat "$work/out"
    failures=$((failures + 1))
  fi
}

# fake <name> <seconds> [<exit status>]: a test that logs its start, prints two
# lines a moment apart, sleeps, logs its end and exits with that status.
events="$work/events"
fake() {
  cat >"$work/$1" <<EOF
#!/bin/bash
echo "start $1" >>"$events"
echo "$1 first line"
sleep 0.3
echo "$1 second line"
sleep $2
echo "end $1" >>"$events"
exit ${3:-0}
EOF
  chmod +x "$work/$1"
}

# Outside GitHub Actions, even when these tests run there.
run() {
  : >"$events"
  (cd "$work" && env -u GITHUB_ACTIONS "$script" "$@") >"$work/out" 2>&1
  status=$?
}

# Most running at once, from the event log.
most_at_once() {
  awk '/^start/ { n++; if (n > max) max = n } /^end/ { n-- } END { print max + 0 }' "$events"
}

# lines_of <name>: the output's lines from that test's header to its blank line.
lines_of() {
  awk -v header="==> $1:" 'index($0, header) == 1 { on = 1 } on { print } on && $0 == "" { exit }' "$work/out"
}

fake a 0.6
fake b 0.6
fake c 0.6
fake d 0.6
fake e 0.1
fake bad 0.1 3

# --- passing tests ------------------------------------------------------------
run --jobs 2 a b c d
if (( status == 0 )) && grep -q "^4 of 4 tests passed" "$work/out"; then
  check "passes when every test passes" pass
else
  check "passes when every test passes" fail
fi
if [[ "$(most_at_once)" == 2 && "$(grep -c '^start' "$events")" == 4 ]]; then
  check "runs every test, as many at once as --jobs says" pass
else
  check "runs every test, as many at once as --jobs says" fail
fi
ok=pass
for name in a b c d; do
  [[ "$(lines_of "$name" | sed -n 2,3p)" == "$name first line"$'\n'"$name second line" ]] || ok=fail
  grep -qE "^==> $name: passed in [0-9]+s$" <<<"$(lines_of "$name" | head -1)" || ok=fail
done
check "prints each test's output whole, under a header with its result" "$ok"

run a b c d
if [[ "$(most_at_once)" == 3 ]]; then
  check "runs three at once by default" pass
else
  check "runs three at once by default" fail
fi

run --jobs 1 c a b
if [[ "$(grep '^start' "$events" | tr '\n' ' ')" == "start c start a start b " && "$(most_at_once)" == 1 ]]; then
  check "starts the tests in the order given" pass
else
  check "starts the tests in the order given" fail
fi

run a b a
if (( status == 0 )) && [[ "$(grep -c '^start a' "$events")" == 1 ]] && grep -q "^2 of 2 tests passed" "$work/out"; then
  check "runs a test given twice once" pass
else
  check "runs a test given twice once" fail
fi

# --- failures -----------------------------------------------------------------
run a bad b
if (( status == 1 )) && [[ "$(grep -c '^end' "$events")" == 3 ]]; then
  check "fails when a test fails, after running the others" pass
else
  check "fails when a test fails, after running the others" fail
fi
if grep -qE "^==> bad: FAILED with exit status 3 after [0-9]+s$" <<<"$(lines_of bad | head -1)" \
    && grep -q "^2 of 3 tests passed" "$work/out" && grep -qx "1 failed:" <<<"$(tail -2 "$work/out")" \
    && grep -qx "  bad" <<<"$(tail -1 "$work/out")"; then
  check "names the failed test, its exit status and the count" pass
else
  check "names the failed test, its exit status and the count" fail
fi
if ! grep -q "::error" "$work/out"; then
  check "prints no annotation outside GitHub Actions" pass
else
  check "prints no annotation outside GitHub Actions" fail
fi
: >"$events"
(cd "$work" && GITHUB_ACTIONS=true "$script" a bad) >"$work/out" 2>&1
if grep -qx "::error title=Script test failed::bad: FAILED with exit status 3 after [0-9]*s" "$work/out" \
    && [[ "$(grep -c "::error" "$work/out")" == 1 ]]; then
  check "annotates the failed test in GitHub Actions" pass
else
  check "annotates the failed test in GitHub Actions" fail
fi

# --- timeouts -----------------------------------------------------------------
# A test that hangs, with a child of its own that would outlive it.
cat >"$work/hang" <<EOF
#!/bin/bash
echo "start hang" >>"$events"
echo "hang is waiting"
sleep 300 &
echo \$! >"$work/hang-child"
wait
EOF
chmod +x "$work/hang"
rm -f "$work/hang-child"
before=$SECONDS
RUN_TESTS_GRACE=1 run --timeout 2 hang a
taken=$((SECONDS - before))
if (( status == 1 && taken < 10 )) && grep -qx "==> hang: TIMED OUT after 2s" <<<"$(lines_of hang | head -1)" \
    && grep -qx "hang is waiting" <<<"$(lines_of hang)" && grep -qx "  hang (timed out)" <<<"$(tail -1 "$work/out")"; then
  check "stops a test that runs past the timeout, showing its output, and fails" pass
else
  check "stops a test that runs past the timeout, showing its output, and fails" fail
fi
child="$(cat "$work/hang-child" 2>/dev/null)"
if [[ -n "$child" ]] && ! kill -0 "$child" 2>/dev/null; then
  check "stops what the test started too" pass
else
  check "stops what the test started too" fail
  [[ -z "$child" ]] || kill "$child" 2>/dev/null
fi

# A test that starts a worker in a process group of its own and exits when
# told to stop, leaving the worker without its parent.
cat >"$work/detach" <<EOF
#!/bin/bash
set -m
sleep 300 &
echo \$! >"$work/detach-worker"
set +m
wait
EOF
chmod +x "$work/detach"
rm -f "$work/detach-worker"
RUN_TESTS_GRACE=1 run --timeout 1 detach
worker="$(cat "$work/detach-worker" 2>/dev/null)"
sleep 0.5
if (( status == 1 )) && [[ -n "$worker" ]] && ! kill -0 "$worker" 2>/dev/null; then
  check "stops a worker in its own group that the timed-out test left behind" pass
else
  check "stops a worker in its own group that the timed-out test left behind" fail
  [[ -z "$worker" ]] || kill "$worker" 2>/dev/null
fi

# Stopped itself, it stops such a worker too.
rm -f "$work/detach-worker"
(cd "$work" && exec env -u GITHUB_ACTIONS "$script" detach) >"$work/out" 2>&1 &
runner=$!
for _ in $(seq 1 50); do
  [[ ! -s "$work/detach-worker" ]] || break
  sleep 0.1
done
kill -TERM "$runner"
wait "$runner"
worker="$(cat "$work/detach-worker" 2>/dev/null)"
sleep 0.5
if [[ -n "$worker" ]] && ! kill -0 "$worker" 2>/dev/null; then
  check "stopped, it stops a worker in its own group that a test started" pass
else
  check "stopped, it stops a worker in its own group that a test started" fail
  [[ -z "$worker" ]] || kill "$worker" 2>/dev/null
fi

# Stopped itself, it stops the tests it runs and what they started.
rm -f "$work/hang-child"
: >"$events"
(cd "$work" && exec env -u GITHUB_ACTIONS "$script" hang a) >"$work/out" 2>&1 &
runner=$!
for _ in $(seq 1 50); do
  [[ ! -s "$work/hang-child" ]] || break
  sleep 0.1
done
kill -TERM "$runner"
wait "$runner"
status=$?
child="$(cat "$work/hang-child" 2>/dev/null)"
sleep 0.5
if (( status == 143 )) && [[ -n "$child" ]] && ! kill -0 "$child" 2>/dev/null; then
  check "stopped, it stops the tests it runs and what they started" pass
else
  check "stopped, it stops the tests it runs and what they started" fail
  [[ -z "$child" ]] || kill "$child" 2>/dev/null
fi

# A test that runs run-tests.sh itself and times out: the inner run stops its
# own tests.
cat >"$work/nested" <<EOF
#!/bin/bash
"$script" hang
EOF
chmod +x "$work/nested"
rm -f "$work/hang-child"
RUN_TESTS_GRACE=5 run --timeout 2 nested
child="$(cat "$work/hang-child" 2>/dev/null)"
if (( status == 1 )) && grep -q "^==> nested: TIMED OUT after 2s" "$work/out" \
    && [[ -n "$child" ]] && ! kill -0 "$child" 2>/dev/null; then
  check "a nested run that times out stops its own tests" pass
else
  check "a nested run that times out stops its own tests" fail
  [[ -z "$child" ]] || kill "$child" 2>/dev/null
fi

# A test that ignores the request to stop.
cat >"$work/stubborn" <<EOF
#!/bin/bash
trap '' TERM
echo "start stubborn" >>"$events"
echo \$\$ >"$work/stubborn-pid"
while :; do sleep 0.1; done
EOF
chmod +x "$work/stubborn"
before=$SECONDS
RUN_TESTS_GRACE=1 run --timeout 1 stubborn
taken=$((SECONDS - before))
if (( status == 1 && taken < 10 )) && grep -qx "==> stubborn: TIMED OUT after 1s" "$work/out"; then
  check "kills a test that ignores the request to stop" pass
else
  check "kills a test that ignores the request to stop" fail
fi

# gone <pid file>: whether the process that wrote the file is gone, killing
# it if not.
gone() {
  local pid
  pid="$(cat "$1" 2>/dev/null)"
  [[ -n "$pid" ]] || return 1
  if kill -0 "$pid" 2>/dev/null; then
    kill -KILL "$pid" 2>/dev/null
    return 1
  fi
}

# A nested run whose test ignores the request to stop, stopped from outside
# while it runs, and when it times out.
cat >"$work/nested-stubborn" <<EOF
#!/bin/bash
"$script" stubborn
EOF
chmod +x "$work/nested-stubborn"
rm -f "$work/stubborn-pid"
(cd "$work" && exec env -u GITHUB_ACTIONS "$script" nested-stubborn) >"$work/out" 2>&1 &
runner=$!
for _ in $(seq 1 50); do
  [[ ! -s "$work/stubborn-pid" ]] || break
  sleep 0.1
done
kill -TERM "$runner"
wait "$runner"
sleep 0.5
if gone "$work/stubborn-pid"; then
  check "stopped, it kills a nested run's test that ignores the request to stop" pass
else
  check "stopped, it kills a nested run's test that ignores the request to stop" fail
fi
rm -f "$work/stubborn-pid"
RUN_TESTS_GRACE=1 run --timeout 1 nested-stubborn
sleep 0.5
if (( status == 1 )) && gone "$work/stubborn-pid"; then
  check "a nested run that times out leaves no test running, even one that ignores the request to stop" pass
else
  check "a nested run that times out leaves no test running, even one that ignores the request to stop" fail
fi

RUN_TESTS_STATUS_INTERVAL=1 run --jobs 2 a e c
if grep -qE '^\.\.\. still running: (a|c) \([0-9]+s\)' "$work/out"; then
  check "names the tests still running at intervals" pass
else
  check "names the tests still running at intervals" fail
fi
run a
if ! grep -q "still running" "$work/out"; then
  check "says nothing between tests that take less than a minute" pass
else
  check "says nothing between tests that take less than a minute" fail
fi

# --- serial and skipped tests ---------------------------------------------------
run --jobs 3 --serial c --serial e a b c d
order="$(tr '\n' ' ' <"$events")"
if (( status == 0 )) && [[ "$order" == *"end a"*"start c"* && "$order" == *"end b"*"start c"* \
    && "$order" == *"end d"*"start c"* && "$order" == *"end c start e"* ]] \
    && [[ "$(grep -c '^start c' "$events")" == 1 ]] && grep -q "^5 of 5 tests passed" "$work/out"; then
  check "runs --serial tests alone, after the others, in their order" pass
else
  check "runs --serial tests alone, after the others, in their order" fail
fi
if grep -qx "Running 5 tests, 3 at a time, then 2 alone." "$work/out"; then
  check "says how it runs them" pass
else
  check "says how it runs them" fail
fi

run --skip b --skip e a b --serial e c
if (( status == 0 )) && ! grep -qE '^start (b|e)' "$events" && [[ "$(grep -c '^start' "$events")" == 2 ]] \
    && grep -q "^2 of 2 tests passed" "$work/out"; then
  check "doesn't run --skip tests, even when listed or serial" pass
else
  check "doesn't run --skip tests, even when listed or serial" fail
fi

run --serial bad a
if (( status == 1 )) && grep -qx "  bad" <<<"$(tail -1 "$work/out")"; then
  check "a failed --serial test fails the run" pass
else
  check "a failed --serial test fails the run" fail
fi

# --- bad input ------------------------------------------------------------------
refused() {
  local name="$1"
  shift
  run "$@"
  if (( status == 2 )) && grep -q "^run-tests: " "$work/out" && [[ ! -s "$events" ]]; then
    check "$name" pass
  else
    check "$name" fail
  fi
}
refused "refuses no tests" --jobs 2
refused "refuses only skipped tests" --skip a a
refused "refuses --jobs 0" --jobs 0 a
refused "refuses a --jobs that isn't a number" --jobs two a
refused "refuses a missing --jobs value" a --jobs
refused "refuses --timeout 0" --timeout 0 a
refused "refuses an unknown option" --verbose a
refused "refuses a missing test, running none" a missing
chmod -x "$work/e"
refused "refuses a test that isn't executable" a e
chmod +x "$work/e"
RUN_TESTS_STATUS_INTERVAL=soon refused "refuses a bad status interval" a

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
