#!/bin/bash
# Tests for docs-only.sh.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/docs-only.sh"
failures=0

# check <name> <expected exit> <paths>
check() {
  local name="$1" expected="$2" actual
  printf '%s' "$3" | "$script" 2>/dev/null
  actual=$?
  if [[ "$actual" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: exit $actual, expected $expected"
    failures=$((failures + 1))
  fi
}

nl=$'\n'

check "openspec/ is documentation" 0 "openspec/changes/x/proposal.md${nl}openspec/specs/a/spec.md${nl}"
check "docs/ is documentation, whatever the file" 0 "docs/building.md${nl}docs/images/a.png${nl}"
check "a Changie fragment is documentation" 0 ".changes/unreleased/Fixed-1.yaml${nl}"
check "Markdown at the root is documentation" 0 "README.md${nl}CHANGELOG.md${nl}CLAUDE.md${nl}"
check "every kind together" 0 "docs/a.md${nl}openspec/b.md${nl}.changes/c.yaml${nl}CHANGELOG.md${nl}"
check "no paths count as documentation" 0 ""
check "blank lines are ignored" 0 "${nl}docs/a.md${nl}${nl}"
check "the last line needs no newline" 0 "docs/a.md${nl}README.md"

check "a script isn't documentation" 1 "scripts/run-local.sh${nl}"
check "Swift isn't documentation" 1 "native/ClairUI/App.swift${nl}"
check "one code path among docs isn't documentation" 1 "docs/a.md${nl}native/App.swift${nl}README.md${nl}"
check "the code path on the last line counts" 1 "docs/a.md${nl}build.sh"
check "Markdown in a code folder isn't documentation" 1 "native/README.md${nl}"
check "Markdown under .github isn't documentation" 1 ".github/pull_request_template.md${nl}"
check "a workflow isn't documentation" 1 ".github/workflows/ci.yml${nl}"
check "the appcast isn't documentation" 1 ".sparkle/appcast.xml${nl}"
check "a root file that isn't Markdown isn't documentation" 1 "version.txt${nl}"
check "the Changie config isn't documentation" 1 ".changie.yaml${nl}"
check "a folder named like docs isn't documentation" 1 "docsite/a.md${nl}"
check "docs inside another folder isn't documentation" 1 "engine/docs/a.md${nl}"
check "a path git quoted isn't documentation" 1 "\"docs/a\\tb.md\"${nl}"
check "a root Markdown name git quoted isn't documentation" 1 "\"a\\tb.md\"${nl}"
check "the submodule isn't documentation" 1 "ungoogled-chromium${nl}"

if "$script" docs/a.md </dev/null 2>/dev/null; then status=0; else status=$?; fi
if [[ "$status" == 2 ]]; then
  echo "ok       an argument is refused"
else
  echo "FAIL     an argument is refused: exit $status, expected 2"
  failures=$((failures + 1))
fi

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
