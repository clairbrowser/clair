#!/bin/bash
# Prints the xcodebuild test selection options of one group of the runtime
# suite, on one line, for tests/runtime/run.sh prepare and test. quality.yml
# runs each group in a job of its own (its `group` matrix).
#
#   runtime-test-group.sh <group>
#
# Groups 1 and 2 name their test classes with -only-testing. Group 3 runs
# everything else: it skips the classes groups 1 and 2 name, so a new class
# lands there without anyone listing it. The groups are numbered, not
# described, because classes move between them to keep the jobs' durations
# even (docs/building.md, "Quality checks"). Exits 2 for anything but 1, 2
# or 3.

set -euo pipefail

group_1=(
  AppTests UpdateMenuTests IdleInstallTests RestoreTests SharedTabsTests
  CommandBarTests SpacesTests EngineTextTests BookmarksTests PinsTests MediaPlayerTests TabCloseTests
)
group_2=(
  ProfilesTests LinkRulesTests ExtensionActionTests DialogTests FullscreenTests ToolbarTests
  TabAutoCloseTests TabSwitcherTests NestedFoldersTests OnboardingTests SyncTests
)

usage() {
  echo "usage: runtime-test-group.sh <1|2|3>" >&2
  exit 2
}

(( $# == 1 )) || usage
case "$1" in
  1) option=-only-testing classes=("${group_1[@]}") ;;
  2) option=-only-testing classes=("${group_2[@]}") ;;
  3) option=-skip-testing classes=("${group_1[@]}" "${group_2[@]}") ;;
  *) usage ;;
esac

options=()
for class in "${classes[@]}"; do
  options+=("$option:ClairRuntimeTests/$class")
done
echo "${options[*]}"
