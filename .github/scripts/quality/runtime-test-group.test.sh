#!/bin/bash
# Tests for runtime-test-group.sh. They check the groups' shape, not which
# classes each holds, so moving a class between groups 1 and 2 needs no change
# here.

set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
script="$root/.github/scripts/quality/runtime-test-group.sh"
sources="$root/tests/runtime/ClairRuntimeTests"
failures=0

pass() { echo "ok       $1"; }
fail() {
  echo "FAIL     $1"
  failures=$((failures + 1))
}

# check <name> <condition...>: runs the condition.
check() {
  local name="$1"
  shift
  if "$@"; then pass "$name"; else fail "$name"; fi
}

one=$("$script" 1) || fail "group 1 runs"
two=$("$script" 2) || fail "group 2 runs"
three=$("$script" 3) || fail "group 3 runs"

# The options of a group's line, one per line.
words() { tr ' ' '\n' <<<"$1" | sed '/^$/d'; }
# The classes its options name, one per line, sorted.
classes() { words "$1" | sed 's|^.*:ClairRuntimeTests/||' | sort; }

# every_word_matches <line> <pattern>
every_word_matches() {
  local word
  [[ -n "$1" ]] || return 1
  while IFS= read -r word; do
    [[ "$word" =~ $2 ]] || return 1
  done < <(words "$1")
}

class_option='^-only-testing:ClairRuntimeTests/[A-Za-z][A-Za-z0-9]*$'
check "group 1 names classes with -only-testing" every_word_matches "$one" "$class_option"
check "group 2 names classes with -only-testing" every_word_matches "$two" "$class_option"
check "group 3 only skips classes" every_word_matches "$three" '^-skip-testing:ClairRuntimeTests/[A-Za-z][A-Za-z0-9]*$'

single_lines() {
  local line
  for line in "$@"; do
    [[ "$line" != *$'\n'* ]] || return 1
  done
}
check "each group prints one line" single_lines "$one" "$two" "$three"

no_repeats() {
  local line
  for line in "$@"; do
    [[ -z "$(classes "$line" | uniq -d)" ]] || return 1
  done
}
check "no group names a class twice" no_repeats "$one" "$two" "$three"

shared=$(comm -12 <(classes "$one") <(classes "$two"))
check "groups 1 and 2 share no class" test -z "$shared"
[[ -z "$shared" ]] || echo "         both name: $shared"

# Group 3 is derived: it skips exactly what groups 1 and 2 run, so every
# class runs in exactly one group, and a new one in group 3.
check "group 3 skips exactly groups 1 and 2's classes" \
  test "$(classes "$three")" == "$(printf '%s\n%s\n' "$(classes "$one")" "$(classes "$two")" | sort)"

# A class that doesn't exist would select nothing. Test classes are declared
# as "final class <Name>: ...", at the start of a line.
missing=()
while IFS= read -r class; do
  grep -qE "^(final )?class $class:" "$sources"/*.swift || missing+=("$class")
done < <(classes "$one"; classes "$two")
check "every class a group names exists" test "${#missing[@]}" -eq 0
(( ${#missing[@]} == 0 )) || echo "         missing: ${missing[*]}"

# Only one job packages the update (run.sh's selects_update_tests).
update_groups=$(for class in AppTests UpdateMenuTests IdleInstallTests; do
  if grep -qx "$class" <<<"$(classes "$one")"; then echo 1
  elif grep -qx "$class" <<<"$(classes "$two")"; then echo 2
  else echo 3; fi
done | sort -u | wc -l | tr -d ' ')
check "the update classes share one group" test "$update_groups" -eq 1

# expect_usage <name> <arguments...>
expect_usage() {
  local name="$1" status
  shift
  "$script" "$@" >/dev/null 2>&1
  status=$?
  if [[ "$status" == 2 ]]; then pass "$name"; else fail "$name: exit $status, expected 2"; fi
}
expect_usage "no group is refused"
expect_usage "group 0 is refused" 0
expect_usage "group 4 is refused" 4
expect_usage "a name is refused" updates
expect_usage "a group with spaces is refused" " 1"
expect_usage "two groups are refused" 1 2

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
