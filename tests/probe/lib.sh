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

# Keeps a copy of Clair's preferences in the file `$1` while a script changes
# them, for put_back_preferences, which puts it back and removes it. A copy
# marked as in use (`$1.unfinished`, with when its run started) was left by a
# run that didn't finish and holds the preferences from before it: it's kept,
# and put back at the end. A copy without the mark, from before the mark
# existed or from a run stopped before it marked it, came from a run that
# can't be told: it's set aside, never put back, and the current preferences
# are saved.
save_preferences() {
  local copy="$1" mark="$1.unfinished" aside
  if [[ -f "$mark" && -f "$copy" ]] && plutil -lint -s "$copy"; then
    echo "$(basename "$0"): a run that started $(cat "$mark") didn't finish; Clair's preferences from before it, in $copy, are put back at the end" >&2
    return 0
  fi
  if [[ -f "$copy" ]]; then
    aside="$copy.$(date '+%Y%m%d-%H%M%S')"
    mv "$copy" "$aside"
    echo "$(basename "$0"): kept Clair's current preferences; $aside, a copy from a run that can't be told, isn't put back" >&2
  fi
  rm -f "$mark"
  defaults export "$clair_id" "$copy" || die "couldn't save Clair's preferences"
  plutil -lint -s "$copy" || die "couldn't save Clair's preferences"
  date '+%Y-%m-%d %H:%M:%S' >"$mark"
}

# Puts back the preferences save_preferences kept in `$1`, and removes the
# copy and its mark; if they can't be put back, both stay for the next run.
put_back_preferences() {
  local copy="$1"
  plutil -lint -s "$copy" || return 0
  # import adds to what's there, so the domain is emptied first.
  defaults delete "$clair_id" >/dev/null 2>&1 || true
  if defaults import "$clair_id" "$copy"; then
    rm -f "$copy" "$copy.unfinished"
  else
    echo "$(basename "$0"): Clair's preferences are saved in $copy" >&2
  fi
}
