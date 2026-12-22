#!/bin/bash
# Tests for changed-areas.sh.

set -uo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/changed-areas.sh"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
failures=0
nl=$'\n'
all="native patch mac_scripts linux_scripts runtime_build probe_build"

# check <name> <expected areas, in the script's order> <paths>
check() {
  local name="$1" expected="$2" actual
  actual="$(printf '%s' "$3" | "$script" 2>&1 | sed -n 's/=true$//p' | tr '\n' ' ' | sed 's/ $//')"
  if [[ "$actual" == "$expected" ]]; then
    echo "ok       $name"
  else
    echo "FAIL     $name: changed '$actual', expected '$expected'"
    failures=$((failures + 1))
  fi
}

# Paths in no area.
check "no paths change no area" "" ""
check "documentation changes no area" "" "docs/building.md${nl}README.md${nl}CLAUDE.md${nl}"
check "OpenSpec files change no area" "" "openspec/specs/a/spec.md${nl}openspec/changes/x/tasks.md${nl}"
check "release files change no area" "" ".changes/unreleased/Fixed-1.yaml${nl}.sparkle/appcast.xml${nl}version.txt${nl}CHANGELOG.md${nl}"
check "the translation config changes no area" "" "crowdin.yml${nl}"
check "the runtime suite's runner and pages change no area" "" "tests/runtime/run.sh${nl}tests/runtime/server.py${nl}tests/runtime/pages/a.html${nl}"
check "a file under .github that is no script or workflow changes no area" "" ".github/pull_request_template.md${nl}"
check "a folder named like an area's changes no area" "" "nativex/a.swift${nl}scriptsx/a.sh${nl}"
check "blank lines are ignored" "" "${nl}docs/a.md${nl}${nl}"

# native.
check "Swift is native" "native" "native/ClairUI/App.swift${nl}"
check "a unit test is native" "native" "native/ClairUITests/SplitTests.swift${nl}"
check "Markdown under native/ is native" "native" "native/README.md${nl}"
check "the logos ClairUI bundles are native, swapped in by the patch check and read by script tests" "native patch mac_scripts" \
  "resources/icon/logo-mono-large.svg${nl}resources/icon/logo-mono-tile.svg${nl}"
check "the Sparkle fetch is native and a script" "native mac_scripts linux_scripts" "scripts/package/fetch-sparkle.sh${nl}"
check "the localization check is native and a script" "native mac_scripts linux_scripts" "scripts/check-localization.sh${nl}"
check "the contract header is native, patched in and read by script tests" "native patch mac_scripts" "native/ClairHost.h${nl}"

# patch.
check "a patch is patch" "patch" "engine/patches/clair/a.patch${nl}"
check "the pin is patch" "patch" "ungoogled-chromium${nl}"
check "build.sh is patch" "patch" "build.sh${nl}"
check "an icon the engine compiles in is patch and read by script tests" "patch mac_scripts" "resources/icon/AppIcon.appiconset/icon_512.png${nl}resources/icon/product-logos.txt${nl}"
check "the overlay is patch and read by script tests" "patch mac_scripts" "engine/overlay/chrome/browser/clair/a.cc${nl}"
check "a build step is patch and a script" "patch mac_scripts linux_scripts" "engine/steps/apply-overlay.sh${nl}"
check "a build step's test is a script only" "mac_scripts linux_scripts" "engine/steps/apply-overlay.test.sh${nl}"
check "a test anywhere under engine/ isn't patch" "" "engine/patches/a.test.sh${nl}"

# The script areas.
check "a product script is both script areas" "mac_scripts linux_scripts" "scripts/run-local.sh${nl}scripts/engine/engine-key.sh${nl}"
check "a CI script is both script areas" "mac_scripts linux_scripts" ".github/scripts/merge-gate/merge-gate.sh${nl}"
check "package.sh needs a Mac" "mac_scripts" "package.sh${nl}"
check "the Changie config is read by the release scripts' tests" "mac_scripts" ".changie.yaml${nl}"
check "the DMG's files are read by script tests" "mac_scripts" "resources/dmg/layout.json${nl}"
check "a probe script is both script areas" "mac_scripts linux_scripts" "tests/probe/compare.sh${nl}"

# The test bundles.
check "a runtime test is runtime_build" "runtime_build" "tests/runtime/ClairRuntimeTests/FindTests.swift${nl}"
check "the runtime suite's project is runtime_build" "runtime_build" "tests/runtime/ClairRuntimeTests.xcodeproj/project.xcproj${nl}"
check "the runtime suite's entitlements are runtime_build" "runtime_build" "tests/runtime/ClairRuntimeTests.entitlements${nl}"
check "the probe's sources are probe_build and scripts" "mac_scripts linux_scripts probe_build" "tests/probe/ClairProbe/Probe.swift${nl}"
check "the probe's project is probe_build and scripts" "mac_scripts linux_scripts probe_build" "tests/probe/ClairProbe.xcodeproj/project.xcproj${nl}"
check "the probe's library is probe_build and scripts" "mac_scripts linux_scripts probe_build" "tests/probe/lib.sh${nl}"
check "a probe tool is probe_build and scripts" "mac_scripts linux_scripts probe_build" "tests/probe/tools/crop.swift${nl}"

# Everything.
check "a workflow changes every area" "$all" ".github/workflows/ci.yml${nl}"
check "a path git quoted changes every area" "$all" "\"docs/a\\tb.md\"${nl}"
check "areas add up across paths" "native runtime_build" "docs/a.md${nl}native/ClairUI/App.swift${nl}tests/runtime/ClairRuntimeTests/A.swift${nl}"
check "the last line needs no newline" "native" "docs/a.md${nl}native/ClairUI/App.swift"

# The output's shape: every area, in order, true or false.
expected="native=false${nl}patch=true${nl}mac_scripts=false${nl}linux_scripts=false${nl}runtime_build=false${nl}probe_build=false"
if [[ "$(echo build.sh | "$script")" == "$expected" ]]; then
  echo "ok       every area is printed, in order, as true or false"
else
  echo "FAIL     every area is printed, in order, as true or false"
  failures=$((failures + 1))
fi

expected="$(for area in $all; do echo "$area=true"; done)"
if [[ "$("$script" --all </dev/null)" == "$expected" ]]; then
  echo "ok       --all prints every area as true"
else
  echo "FAIL     --all prints every area as true"
  failures=$((failures + 1))
fi

# Every tracked top-level file and folder is in an area, or listed here as
# deliberately in none, so a new one can't go unchecked without a decision.
# tests/ and .github/ hold folders with different owners, so their children
# are looked at one by one.
no_area=".changes .coderabbit.yaml .gitignore .gitmodules .sparkle CHANGELOG.md CLAUDE.md LICENSE README.md
  SECURITY.md crowdin.yml docs openspec version.txt
  .github/FUNDING.yml .github/ISSUE_TEMPLATE .github/actionlint.yaml .github/dependabot.yml"
if entries="$(git -C "$root" ls-files 2>/dev/null |
  awk -F/ '$1 == "tests" || $1 == ".github" { print $1 "/" $2; next } { print $1 }' | LC_ALL=C sort -u)" &&
  [[ -n "$entries" ]]; then
  unowned="" stale="" listed=" $(echo $no_area) "
  while IFS= read -r entry; do
    owned="$(git -C "$root" ls-files -- "$entry" | "$script")"
    if [[ "$owned" == *"=true"* ]]; then
      [[ "$listed" != *" $entry "* ]] || stale+=" $entry"
    else
      [[ "$listed" == *" $entry "* ]] || unowned+=" $entry"
    fi
  done <<<"$entries"
  for entry in $no_area; do
    grep -qxF -- "$entry" <<<"$entries" || stale+=" $entry"
  done
  if [[ -z "$unowned" ]]; then
    echo "ok       every tracked top-level path is in an area or listed as in none"
  else
    echo "FAIL     in no area and not listed as such:$unowned. Add each to changed-areas.sh, or to no_area here"
    failures=$((failures + 1))
  fi
  if [[ -z "$stale" ]]; then
    echo "ok       every path listed as in no area exists and is in none"
  else
    echo "FAIL     listed as in no area, but now in one or no longer tracked:$stale"
    failures=$((failures + 1))
  fi
else
  echo "FAIL     the repository's tracked files can't be listed with git"
  failures=$((failures + 1))
fi

for arguments in "docs/a.md" "--all extra" "--none"; do
  # shellcheck disable=SC2086 # The arguments are split on purpose.
  if "$script" $arguments </dev/null >/dev/null 2>&1; then status=0; else status=$?; fi
  if [[ "$status" == 2 ]]; then
    echo "ok       '$arguments' is refused"
  else
    echo "FAIL     '$arguments' is refused: exit $status, expected 2"
    failures=$((failures + 1))
  fi
done

echo
if (( failures > 0 )); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "all tests passed"
