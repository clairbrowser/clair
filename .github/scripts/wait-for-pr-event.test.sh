#!/bin/bash
# Tests for wait-for-pr-event.sh, with a fake gh whose stream delivers an
# event, reconnects, times out or is refused, as FAKE_GH_CASE says.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/wait-for-pr-event.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

cat >"$work/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >"$FAKE_GH_LOG"
case "$FAKE_GH_CASE" in
  event)
    echo "Listening for events." >&2
    echo '{"type":"com.github.pull_request.check_suite.status.changed.v1"}'
    echo "Exited after the first event. Run the command again to wait for the next event." >&2
    ;;
  reconnect)
    echo "Listening for events." >&2
    echo "Event stream failed, reconnecting: no data received for 45s" >&2
    # A stream that would wait on; the script must stop it.
    exec sleep 30
    ;;
  timeout)
    echo "Listening for events." >&2
    exit 8
    ;;
  forbidden)
    echo "HTTP 403: Event subscriptions are not enabled for this account" >&2
    exit 1
    ;;
esac
FAKE
chmod +x "$work/gh"

url=https://github.com/clairbrowser/clair/pull/447
events=com.github.pull_request.check_suite.status.changed.v1,com.github.pull_request.state.changed.v1

check() {
  if [[ "$2" == pass ]]; then
    echo "ok       $1"
  else
    echo "FAILED   $1"
    failures=$((failures + 1))
  fi
}

# run <case> [<argument>...]: runs the script with the fake, keeping its
# stdout, stderr and status.
run() {
  local case="$1"
  shift
  FAKE_GH_CASE="$case" FAKE_GH_LOG="$work/args" GH="$work/gh" \
    "$script" "$@" >"$work/out" 2>"$work/err"
  status=$?
}

: >"$work/args"
run event "$url" "$events"
if [[ $status -eq 0 && "$(cat "$work/out")" == '{"type":"com.github.pull_request.check_suite.status.changed.v1"}' ]] &&
  grep -q "Listening for events." "$work/err"; then
  check "an event: prints its JSON line and exits 0, gh's lines on stderr" pass
else
  check "an event: prints its JSON line and exits 0, gh's lines on stderr (status $status)" fail
fi
if [[ "$(cat "$work/args")" == "event listen --resource $url --event $events --timeout 30m" ]]; then
  check "passes the URL, the events and a 30m timeout to gh" pass
else
  check "passes the URL, the events and a 30m timeout to gh: $(cat "$work/args")" fail
fi

run event "$url" "$events" 10m
if [[ "$(cat "$work/args")" == *"--timeout 10m" ]]; then
  check "passes a given timeout" pass
else
  check "passes a given timeout: $(cat "$work/args")" fail
fi

start=$SECONDS
run reconnect "$url" "$events"
if [[ $status -eq 3 && $((SECONDS - start)) -lt 10 && ! -s "$work/out" ]] &&
  grep -q "may have been missed" "$work/err"; then
  check "a reconnect: stops the stream at once and exits 3" pass
else
  check "a reconnect: stops the stream at once and exits 3 (status $status, $((SECONDS - start)) s)" fail
fi

run timeout "$url" "$events"
if [[ $status -eq 8 ]]; then
  check "a timeout: exits 8, as gh does" pass
else
  check "a timeout: exits 8, as gh does (status $status)" fail
fi

run forbidden "$url" "$events"
if [[ $status -eq 1 ]] && grep -q "Event subscriptions are not enabled" "$work/err"; then
  check "gh refused: exits with gh's status and passes on its message" pass
else
  check "gh refused: exits with gh's status and passes on its message (status $status)" fail
fi

: >"$work/args"
for bad in "https://example.com/clairbrowser/clair/pull/447|$events|30m" \
  "https://github.com/clairbrowser/clair/pull/447;rm|$events|30m" \
  "$url|Check Suite|30m" "$url|$events|30 minutes" "$url||30m"; do
  IFS='|' read -r bad_url bad_events bad_timeout <<<"$bad"
  run event "$bad_url" "$bad_events" "$bad_timeout"
  if [[ $status -eq 2 && ! -s "$work/args" ]]; then
    check "refuses $bad, without running gh" pass
  else
    check "refuses $bad, without running gh (status $status)" fail
  fi
done

run event "$url"
if [[ $status -eq 2 ]]; then
  check "refuses a missing event list" pass
else
  check "refuses a missing event list (status $status)" fail
fi

if [[ $failures -eq 0 ]]; then
  echo
  echo "all tests passed"
else
  echo
  echo "$failures failed"
  exit 1
fi
