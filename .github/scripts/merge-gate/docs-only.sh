#!/bin/bash
# Decides whether a change is documentation-only: every path it changes is under
# openspec/, docs/ or .changes/, or is a Markdown file at the repository root.
# The one definition for the merge gate, which runs no macOS job for such a
# change, and for .github/scripts/quality/find-quality-pass.sh, which lets a pass on the parent
# cover such a commit (build-pipeline spec, "Documentation-only changes use no
# Mac in the merge gate" and "Nightly run reuses a passed quality run").
#
#   git diff --name-only --no-renames <base> <head> | docs-only.sh
#
# Reads the changed paths, one per line, relative to the repository root. List
# them without rename detection: a rename shows only its new path otherwise, so
# moving code into docs/ would read as documentation.
# Exits 0 when every one is documentation (or there are none), and 1 when any
# isn't. Paths git quotes, such as names with a tab or a newline, aren't
# documentation.

set -euo pipefail

(( $# == 0 )) || {
  echo "docs-only: takes no arguments; pipe the changed paths in" >&2
  exit 2
}

while IFS= read -r path || [[ -n "$path" ]]; do
  [[ -n "$path" ]] || continue
  case "$path" in
    openspec/* | docs/* | .changes/*) ;;
    */*) exit 1 ;;
    *.md) ;;
    *) exit 1 ;;
  esac
done
exit 0
