#!/bin/bash
# Waits for one event on a pull request through GitHub's event streams
# (`gh event listen`), as CLAUDE.md asks, and also stops when the stream
# reconnects. A reconnect reports nothing that happened before it, so a check
# suite that finished during the gap would never arrive, and a listener left
# running would wait out its timeout: stopping says to read the pull request
# again.
#
#   wait-for-pr-event.sh <pull request URL> <event type>[,<event type>]... [<timeout>]
#
# The URL is https://github.com/<owner>/<repo>/pull/<number>. The event types
# are gh's, such as com.github.pull_request.check_suite.status.changed.v1.
# The timeout is gh's, such as 10m (default 5m): GitHub sometimes never
# delivers an event on a stream that stays up, so the timeout bounds how long
# a missed one goes unnoticed. gh's own lines, such as
# "Listening for events.", go to stderr as they come.
#
# Exit status:
#   0      an event arrived; its JSON line is on stdout
#   3      the stream reconnected, so events may have been missed: read the
#          pull request, then run this again
#   8      the timeout passed with no event (gh's own status)
#   2      bad arguments
#   other  gh failed, its message on stderr; a 403 saying event subscriptions
#          aren't enabled means falling back to polling
#
# Environment:
#   GH  the gh to run (default: gh on PATH), for the tests

set -uo pipefail

die() {
  echo "wait-for-pr-event: $*" >&2
  exit 2
}

url="${1-}" events="${2-}" timeout="${3-5m}"
[[ $# -ge 2 && $# -le 3 ]] || die "usage: wait-for-pr-event.sh <pull request URL> <event type>[,<event type>]... [<timeout>]"
[[ "$url" =~ ^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/pull/[0-9]+$ ]] ||
  die "not a pull request URL: $url"
[[ "$events" =~ ^[a-z0-9._]+(,[a-z0-9._]+)*$ ]] || die "not a list of event types: $events"
[[ "$timeout" =~ ^[0-9]+[smh]$ ]] || die "not a timeout such as 5m: $timeout"

gh="${GH:-gh}"
work="$(mktemp -d)"
pid=""
cleanup() {
  [[ -n "$pid" ]] && kill "$pid" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT
mkfifo "$work/stderr"

"$gh" event listen --resource "$url" --event "$events" --timeout "$timeout" >"$work/stdout" 2>"$work/stderr" &
pid=$!

reconnected=""
while IFS= read -r line; do
  printf '%s\n' "$line" >&2
  case "$line" in
    *reconnecting*)
      reconnected=1
      break
      ;;
  esac
done <"$work/stderr"

if [[ -n "$reconnected" ]]; then
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  pid=""
  echo "wait-for-pr-event: the event stream reconnected, so events may have been missed: read the pull request, then run this again" >&2
  exit 3
fi

wait "$pid"
status=$?
pid=""
cat "$work/stdout"
exit "$status"
