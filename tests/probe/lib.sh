#!/bin/bash
# Shared by the probe scripts (tests/probe/README.md). Sourced, not run.

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
probe_dir="$root/tests/probe"
# Everything the scripts make goes here; build/ is ignored by git.
work="${CLAIR_PROBE_WORK:-$root/build/probe}"
bin="$work/bin"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
clair_id=com.clairbrowser.clair

die() {
  echo "$(basename "$0"): $1" >&2
  exit 1
}

# The packaged test copy of Clair, once launch-clair.sh has made it.
test_clair() {
  cat "$work/clair-app" 2>/dev/null
}

test_clair_running() {
  local app
  app="$(test_clair)"
  [[ -n "$app" ]] && pgrep -f "^$app/Contents/MacOS/Clair( |$)" >/dev/null
}

# Quits the test copy, if it runs, and waits for it.
quit_test_clair() {
  test_clair_running || return 0
  pkill -f "^$(test_clair)/Contents/MacOS/Clair( |$)" || true
  local _
  for _ in 1 2 3 4 5 6 7 8 9 10; do test_clair_running || break; sleep 0.5; done
}

# Every copy of Clair Launch Services knows, one path per line.
registered_clairs() {
  "$lsregister" -dump | awk -v id="$clair_id" '
    /^path:/ { sub(/^path: +/, ""); sub(/ \(0x[0-9a-f]+\)$/, ""); path = $0 }
    $1 == "identifier:" && $2 == id { print path }' | sort -u
}

# The main executables of every running Clair, one per line.
running_clairs() {
  # Helpers run as ".../MacOS/Clair Helper --type=…"; the app as
  # ".../MacOS/Clair" with or without "--" arguments.
  ps -axo command= | sed -nE 's|^(/.*\.app)/Contents/MacOS/Clair( -.*)?$|\1|p' | sort -u
}

# Unregisters every copy of Clair but `$1`, installed ones in /Applications
# and running ones (the owner's own test builds), so XCUITest attaches to the
# test copy and never launches another, such as the runner's build, with the
# owner's real profile.
unregister_other_clairs() {
  local keep="$1" app running
  running="$(running_clairs)"
  while IFS= read -r app; do
    [[ "$app" == "$keep" || "$app" == /Applications/* ]] && continue
    grep -qxF "$app" <<<"$running" && continue
    "$lsregister" -u "$app" 2>/dev/null || true
  done < <(registered_clairs)
}

# Compiles the Swift tools into $bin when they're missing or older than their
# sources.
build_tools() {
  local source name
  mkdir -p "$bin"
  for source in "$probe_dir"/tools/*.swift; do
    name="$(basename "$source" .swift)"
    if [[ ! -x "$bin/$name" || "$source" -nt "$bin/$name" ]]; then
      xcrun swiftc -O -o "$bin/$name" "$source" || die "couldn't compile tools/$name.swift"
    fi
  done
}


# --- Clair's preferences -------------------------------------------------------------
# The test copy shares the owner's Clair's preferences domain, which is one per
# user whatever the checkout or work directory. So the lock that lets one
# script at a time change it, and the copy of it a run puts back at its end,
# are one per user too.
preferences_dir="$HOME/Library/Caches/clair-probe"
preferences_copy="$preferences_dir/preferences.plist"
preferences_lock="$preferences_dir/preferences.lock"

# Runs the calling script again, with its arguments `$@`, holding the lock on
# Clair's preferences until it ends however it ends, and exits with its
# status; in that run, and in the scripts it runs, it returns at once. Every
# script that changes the preferences calls it before changing any.
hold_preferences() {
  [[ -z "${CLAIR_PROBE_HOLDS_PREFERENCES-}" ]] || return 0
  mkdir -p "$preferences_dir"
  local status=0
  CLAIR_PROBE_HOLDS_PREFERENCES=1 lockf -k -s -t 0 "$preferences_lock" "$probe_dir/$(basename "$0")" "$@" ||
    status=$?
  ((status != 75)) || die "another probe script is changing Clair's preferences; wait for it to end"
  exit "$status"
}

# Keeps a copy of Clair's preferences for put_back_preferences, which puts it
# back at the run's end and removes it. A copy still there was left by a run
# that didn't finish. It holds the preferences from before that run, but
# Clair may have been used since, so only the owner can tell whether to put
# it back: the run stops and says how (preferences.sh).
save_preferences() {
  if [[ -f "$preferences_copy" ]]; then
    die "a run that started $(cat "$preferences_copy.started" 2>/dev/null || echo "at a time not recorded") didn't finish, \
and its copy of Clair's preferences from before it is in $preferences_copy. If Clair's preferences weren't \
changed by hand since, put the copy back with tests/probe/preferences.sh restore; to keep the preferences as they \
are, set it aside with tests/probe/preferences.sh discard. Then run this again."
  fi
  mkdir -p "$preferences_dir"
  # Written whole, then moved into place, so a copy is never half there.
  defaults export "$clair_id" "$preferences_copy.new" || die "couldn't save Clair's preferences"
  plutil -lint -s "$preferences_copy.new" || die "couldn't save Clair's preferences"
  date '+%Y-%m-%d %H:%M:%S' >"$preferences_copy.started"
  mv "$preferences_copy.new" "$preferences_copy"
}

# Puts back the preferences save_preferences kept, and removes the copy; if
# they can't be put back, the copy stays, and the next run stops on it.
put_back_preferences() {
  [[ -f "$preferences_copy" ]] || return 0
  if ! plutil -lint -s "$preferences_copy"; then
    echo "$(basename "$0"): $preferences_copy doesn't read; Clair's preferences weren't put back" >&2
    return 0
  fi
  # import adds to what's there, so the domain is emptied first.
  defaults delete "$clair_id" >/dev/null 2>&1 || true
  if defaults import "$clair_id" "$preferences_copy"; then
    rm -f "$preferences_copy" "$preferences_copy.started"
  else
    echo "$(basename "$0"): Clair's preferences are saved in $preferences_copy" >&2
  fi
}
