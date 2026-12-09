#!/bin/bash
# Deals with the copy of Clair's preferences that a compare.sh or
# resize-walk.sh run left when it didn't finish, which stops the next run
# until the owner decides (tests/probe/README.md).
#
#   preferences.sh status | restore | discard
#
# status says whether there's such a copy, and when its run started. restore
# puts it back, replacing Clair's preferences as they are: right when they
# still hold that run's test settings, and nothing was changed in Clair by
# hand since. discard keeps the preferences as they are and sets the copy
# aside, as preferences.plist.discarded-<time> beside it, so it can still be
# read. It holds the same lock as the scripts that change the preferences.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

case "${1-}" in
  status | restore | discard) ;;
  *) sed -n '/^#   preferences.sh/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
esac
hold_preferences "$@"

if [[ ! -f "$preferences_copy" ]]; then
  echo "No copy of Clair's preferences is waiting: every run finished."
  exit 0
fi
started="$(cat "$preferences_copy.started" 2>/dev/null || echo "at a time not recorded")"
case "$1" in
  status)
    echo "A run that started $started didn't finish; its copy of Clair's preferences is $preferences_copy." ;;
  restore)
    put_back_preferences
    [[ ! -f "$preferences_copy" ]] || die "couldn't put the copy back"
    echo "Put back Clair's preferences from before the run that started $started." ;;
  discard)
    aside="$preferences_copy.discarded-$(date '+%Y%m%d-%H%M%S')"
    mv "$preferences_copy" "$aside"
    rm -f "$preferences_copy.started"
    echo "Kept Clair's preferences as they are; the copy from the run that started $started is $aside." ;;
esac
