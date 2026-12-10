#!/bin/bash
# Tests for launch-clair.sh's arguments. Run directly: ./tests/probe/launch-clair.test.sh
# Packages and launches nothing: CLAIR_PROBE_PRINT_ARGUMENTS makes the script
# print the arguments Clair would get and stop, and the preferences lock is
# taken as held.

set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
launch="$script_dir/launch-clair.sh"

failures=0
workdir="$(mktemp -d)"
workdir="$(cd "$workdir" && pwd -P)"
trap 'rm -rf "$workdir"' EXIT

check() {
  local description="$1" condition="$2"
  if [[ "$condition" == "pass" ]]; then
    echo "ok       $description"
  else
    echo "FAIL     $description"
    failures=$((failures + 1))
  fi
}

# arguments <launch-clair.sh argument>...: the arguments Clair would get, one per line.
arguments() {
  CLAIR_PROBE_WORK="$workdir" CLAIR_PROBE_HOLDS_PREFERENCES=1 CLAIR_PROBE_PRINT_ARGUMENTS=1 "$launch" "$@"
}

# has <output> <line>: whether the output has that line.
has() {
  grep -qxF -- "$2" <<<"$1"
}

# --- tests --------------------------------------------------------------------------

out="$(arguments)"
has "$out" --no-first-run && ! has "$out" --force-first-run && result=pass || result=fail
check "without --first-run, Clair gets --no-first-run and not --force-first-run" "$result"
has "$out" "--user-data-dir=$workdir/profile" && has "$out" --use-mock-keychain \
  && has "$out" --no-default-browser-check && result=pass || result=fail
check "Clair gets the throwaway profile, the mock keychain and no default browser check" "$result"

out="$(arguments --first-run)"
has "$out" --force-first-run && ! has "$out" --no-first-run && result=pass || result=fail
check "--first-run passes --force-first-run in place of --no-first-run" "$result"
has "$out" "--user-data-dir=$workdir/profile" && has "$out" --use-mock-keychain && result=pass || result=fail
check "--first-run keeps the throwaway profile and the mock keychain" "$result"

out="$(arguments --first-run --keep-profile --port 9333 http://localhost:8765/)"
has "$out" --force-first-run && has "$out" --remote-debugging-port=9333 \
  && has "$out" http://localhost:8765/ && ! has "$out" --first-run && ! has "$out" --keep-profile \
  && result=pass || result=fail
check "--first-run combines with other options and isn't passed on to Clair" "$result"

out="$(arguments http://localhost:8765/ --first-run)"
has "$out" --force-first-run && has "$out" http://localhost:8765/ && result=pass || result=fail
check "--first-run after a URL still counts as the option" "$result"

if ((failures > 0)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all passed"
