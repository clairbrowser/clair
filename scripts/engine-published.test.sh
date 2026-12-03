#!/bin/bash
# Tests for engine-published.sh, with a fake gh that answers the release
# lookup as FAKE_GH says (false, true, an error, or other output) and records
# its arguments.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/engine-published.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

key=0123456789abcdef

mkdir "$work/bin"
cat >"$work/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
case "$FAKE_GH" in
  false|true) echo "$FAKE_GH" ;;
  missing) echo "release not found" >&2; exit 1 ;;
  denied) echo "HTTP 403: Resource not accessible by integration" >&2; exit 1 ;;
  empty) ;;
  other) echo "null" ;;
esac
FAKE
chmod +x "$work/bin/gh"

# run <gh answer> <argument>...: runs the script, keeping its exit status in
# $status and its output in out and err.
run() {
  : >"$work/log"
  status=0
  PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" FAKE_GH="$1" \
    "$script" "${@:2}" >"$work/out" 2>"$work/err" || status=$?
}

check() {
  local name="$1" expected="$2"
  if [[ "$status" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $status, expected $expected"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

check_quiet() {
  local name="$1"
  if [[ ! -s "$work/out" && ! -s "$work/err" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: printed something"
    cat "$work/out" "$work/err"
    failures=$((failures + 1))
  fi
}

check_log() {
  local name="$1" expected="$2"
  if [[ "$(cat "$work/log")" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: gh was called with '$(cat "$work/log")', expected '$expected'"
    failures=$((failures + 1))
  fi
}

run false --repo clairbrowser/engine "$key"
check "a published release exits 0" 0
check_quiet "a published release prints nothing"
check_log "it looks up the key's release in the repository" \
  "release view chromium-engine-$key --repo clairbrowser/engine --json isDraft --jq .isDraft"

run false "$key" --repo someone/engines
check "the key may come before --repo" 0
check_log "the repository is passed on" \
  "release view chromium-engine-$key --repo someone/engines --json isDraft --jq .isDraft"

run true --repo clairbrowser/engine "$key"
check "a draft exits 3, not 0" 3
check_quiet "a draft prints nothing"

run missing --repo clairbrowser/engine "$key"
check "no release exits 1" 1
check_quiet "gh's error isn't printed"

run denied --repo clairbrowser/engine "$key"
check "a failed lookup exits 1" 1
check_quiet "a failed lookup prints nothing"

run empty --repo clairbrowser/engine "$key"
check "an empty answer exits 1" 1

run other --repo clairbrowser/engine "$key"
check "any other answer exits 1" 1

# The caller's shell runs with -e: the script's status is what it tests.
if PATH="$work/bin:$PATH" FAKE_GH_LOG="$work/log" FAKE_GH=true "$script" --repo clairbrowser/engine "$key"; then
  status=0
else
  status=1
fi
check "a draft reads as not published in an if" 1

# Bad input is refused, without asking gh.
for args in "--repo clairbrowser/engine" \
  "$key" \
  "--repo clairbrowser/engine 0123456789ABCDEF" \
  "--repo clairbrowser/engine 0123456789abcde" \
  "--repo clairbrowser/engine 0123456789abcdef0" \
  "--repo clairbrowser/engine $key $key" \
  "--repo clairbrowser $key" \
  "--repo -x/engine $key" \
  "--repo clairbrowser/engine --jq $key" \
  "--repo"; do
  read -r -a argv <<<"$args"
  run false "${argv[@]}"
  check "refuses: $args" 2
  check_log "asks gh nothing for: $args" ""
done
run false --repo "clairbrowser/engine --web" "$key"
check "refuses a repository with options in it" 2
run false --repo clairbrowser/engine "$key; true"
check "refuses a key with shell in it" 2

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
