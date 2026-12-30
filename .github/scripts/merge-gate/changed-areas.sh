#!/bin/bash
# The merge gate's path map: which areas of the repository a change touches.
# The Changes job in ci.yml runs it, and each job that belongs to an area runs
# only when that area changed (build-pipeline spec, "Merge gate jobs run by
# changed area"). The map below is the one place that says which paths each
# job owns; a path in no area, such as docs/, openspec/, .changes/, .sparkle/,
# crowdin.yml or version.txt, starts no such job. A new top-level file or
# folder has to be added here or to the test's list of paths in no area.
#
#   git diff --name-only --no-renames <base> <head> | changed-areas.sh
#   changed-areas.sh --all
#
# Reads the changed paths, one per line, relative to the repository root, and
# prints "<area>=true" or "<area>=false" for every area, in the order of
# $areas. List the paths without rename detection: a rename shows only its new
# path otherwise, so moving a file out of an area would hide the change to it.
# --all reads nothing and prints every area as true, for when the changed
# paths can't be listed. Exits 2 on any other argument.

set -euo pipefail

areas="native patch mac_scripts linux_scripts runtime_build worker"

# areas_of <path>: prints the areas the path belongs to. In a case pattern,
# * also matches "/", so native/* is everything under native/.
areas_of() {
  # A workflow decides what every job does. A path git quoted, such as a name
  # with a tab or a newline, can't be matched against the map.
  case "$1" in
    .github/workflows/* | \"*)
      echo "$areas"
      return ;;
  esac

  # native: ClairUI's build, its unit tests and the localization check
  # (ClairUI tests).
  case "$1" in
    native/* | \
    resources/icon/logo-mono-large.svg | resources/icon/logo-mono-sunglasses.svg | resources/icon/logo-mono-tile.svg | \
    scripts/package/fetch-sparkle.sh | scripts/check-localization.sh)
      echo native ;;
  esac

  # patch: what the patch check applies to the Chromium source, the logos it
  # swaps in among them (Patch check).
  case "$1" in
    engine/*.test.sh) ;;
    engine/* | resources/icon/* | ungoogled-chromium | build.sh | native/ClairHost.h)
      echo patch ;;
  esac

  # mac_scripts: the scripts whose tests need a Mac, and the files those tests
  # read (the script tests of Script tests (macOS)).
  case "$1" in
    scripts/* | .github/scripts/* | engine/steps/* | engine/overlay/* | \
    resources/* | package.sh | .changie.yaml | native/ClairHost.h)
      echo mac_scripts ;;
  esac

  # linux_scripts: the scripts whose tests run on Linux (Script tests (Linux)).
  case "$1" in
    .github/scripts/* | scripts/* | engine/steps/*)
      echo linux_scripts ;;
  esac

  # runtime_build: the runtime tests' sources and project (the compile step
  # of Script tests (macOS)).
  case "$1" in
    tests/runtime/ClairRuntimeTests*)
      echo runtime_build ;;
  esac

  # worker: the Worker that starts the nightly quality run (Worker build).
  case "$1" in
    infra/nightly-quality/*)
      echo worker ;;
  esac
}

changed=" "
case "$#:${1-}" in
  0:) while IFS= read -r path || [[ -n "$path" ]]; do
        [[ -n "$path" ]] || continue
        for area in $(areas_of "$path"); do
          [[ "$changed" == *" $area "* ]] || changed+="$area "
        done
      done ;;
  1:--all) changed=" $areas " ;;
  *) echo "changed-areas: takes --all or no argument; pipe the changed paths in" >&2
     exit 2 ;;
esac

for area in $areas; do
  if [[ "$changed" == *" $area "* ]]; then
    echo "$area=true"
  else
    echo "$area=false"
  fi
done
