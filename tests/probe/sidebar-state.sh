#!/bin/bash
# Launches a test copy of Clair with a fixed set of tabs, pinned tabs, folders,
# splits, favorites and Spaces, and starts the probe on it, so two builds can
# be compared (tests/probe/README.md).
#
#   sidebar-state.sh [--app <path>] [--width <points>] [--favorites <n>] [--no-hint]
#                    [--extensions] [--more-extensions <n>] [--insecure-host]
#                    [--spaces <n>] [--many-tabs] [--download running|done|failed]
#                    [--update waiting|complete] [--guest] [--automation] [--camera]
#                    [--microphone] [--nested-folders] [--music-host]
#
# The state: a favorite with an icon and one without; pinned, "Mail", the open
# folder "Docs" with two tabs, one renamed, the closed folder "Archive" with
# one, and a split; Today, two plain tabs, one playing a tone, one renamed and
# a split; a second Space "Work" with an icon. The toolbar is off, the sidebar
# 228 pt wide and the last Today tab is active. The sound plays to no device.
# Developer mode is off for localhost, the page server, where it's on by
# default, so that its pages look as any website's; Ctrl+D turns it on.
#
# --app launches a packaged Clair instead of packaging the checkout's, and
# --width with a sidebar that wide. --favorites gives the profile 0 to 9
# favorites in place of two: the third is a split. With none, the "Drag to add
# Favorites" box shows, unless --no-hint dismissed it. --extensions loads two
# test extensions, pinned: extensions/icon-badge, with a drawn icon and a
# coloured badge, and the runtime suite's popup-badge, with no icon and the
# default badge. --more-extensions loads that many more, from 1 to 40,
# unpinned and without an icon, named "Probe extension 01" and on.
# --insecure-host makes http://insecure.test:8765/ the page
# server too, for a page Clair marks not secure (localhost counts as secure);
# Chromium then warns about the switch above every page. --music-host does
# the same for http://music.apple.com:8765/ and http://open.spotify.com:8765/,
# so pages/media.html plays on a music site, with the same warning.
# music.youtube.com can't be mapped: Chromium only loads it over HTTPS, which
# the page server doesn't speak.
#
# --spaces gives the profile 1 to 20 Spaces in place of two: the third has no
# icon, so its switcher item is a dot, and twenty are more than the switcher
# has room for, so it scrolls. --many-tabs adds twelve Today tabs, so
# the list scrolls and the line above the footer shows. --download starts a
# download in the tab that shows at the end: one held at 50% (running), or
# one that has finished and that no one has looked at yet (done), or one that
# failed halfway (failed). --update
# shows the update banner: "Update Complete!" (complete), or the pill of an
# update that waits (waiting). For waiting, the update is real: it needs
# --app, and launches a copy of that app that trusts the test-only key
# (tests/runtime/update-key), with CLAIR_TEST_FEED_URL set to a feed the page
# server serves. Quitting that copy installs the update into the copy.
# --guest opens the Today tabs in a guest window instead, with nothing else:
# a guest window has no Spaces, pinned tabs or favorites. --automation
# launches Clair as automated test software, which puts an infobar saying so
# above every page. --camera gives Clair a fake camera, which macOS doesn't
# ask about, and allows it for the page server, so pages/camera.html keeps
# the camera. --microphone does the same for the microphone and
# pages/mic.html, though macOS asks on the owner's screen whether Clair may use
# the microphone, again after the copy is rebuilt. --nested-folders has only
# "Mail" and "Docs" pinned, "Docs" with a tab and then the open folder "2",
# which holds "3", and so on to "7", the deepest, which holds a tab.
#
# It changes Clair's preferences (the toolbar, developer mode, the sidebar's width, the
# collapsed Spaces, the caret's blinking, the downloads button's tip, the version
# last run, Sparkle's last check), which compare.sh puts back. --update waiting also empties Sparkle's
# download cache, which only holds updates Sparkle downloads again. It quits
# the test copy that's running.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# It changes Clair's preferences: one script at a time (lib.sh). Run by
# compare.sh or resize-walk.sh, it's under their lock already.
hold_preferences "$@"

# The sound plays to no device: a real one makes macOS ask whether Clair may
# use the microphone, once per build.
launch=(--keep-profile --flag --autoplay-policy=no-user-gesture-required --flag --disable-audio-output)
resolver_rules=""
width=228 favorites=2 hint=1 extensions="" more_extensions=0 camera="" microphone="" spaces=2 many_tabs="" download="" update="" app="" guest="" nested_folders=""
while (($# > 0)); do
  case "$1" in
    --app) app="${2-}"; launch+=(--app "${2-}"); shift 2 || die "--app needs a path" ;;
    --width) width="${2-}"; shift 2 || die "--width needs a number" ;;
    --favorites) favorites="${2-}"; shift 2 || die "--favorites needs a number" ;;
    --no-hint) hint=""; shift ;;
    --extensions) extensions=1; shift ;;
    --more-extensions) more_extensions="${2-}"; shift 2 || die "--more-extensions needs a number" ;;
    --insecure-host) resolver_rules="$resolver_rules${resolver_rules:+, }MAP insecure.test 127.0.0.1"; shift ;;
    --music-host)
      resolver_rules="$resolver_rules${resolver_rules:+, }MAP music.apple.com 127.0.0.1, MAP open.spotify.com 127.0.0.1"
      shift ;;
    --spaces) spaces="${2-}"; shift 2 || die "--spaces needs a number" ;;
    --many-tabs) many_tabs=1; shift ;;
    --download) download="${2-}"; shift 2 || die "--download needs running, done or failed" ;;
    --update) update="${2-}"; shift 2 || die "--update needs waiting or complete" ;;
    --guest) guest=1; shift ;;
    --automation) launch+=(--flag --enable-automation); shift ;;
    --camera) camera=1; shift ;;
    --microphone) microphone=1; shift ;;
    --nested-folders) nested_folders=1; shift ;;
    *) sed -n '/^#   sidebar-state.sh/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
  esac
done
[[ "$width" =~ ^[0-9]+$ ]] || die "--width needs a number"
[[ "$favorites" =~ ^[0-9]$ ]] || die "--favorites needs a number from 0 to 9"
[[ "$spaces" =~ ^([1-9]|1[0-9]|20)$ ]] || die "--spaces needs a number from 1 to 20"
[[ "$more_extensions" =~ ^[0-9]+$ ]] && ((more_extensions <= 40)) || die "--more-extensions needs a number from 0 to 40"
[[ -z "$download" || "$download" =~ ^(running|done|failed)$ ]] || die "--download needs running, done or failed"
[[ -z "$update" || "$update" == waiting || "$update" == complete ]] || die "--update needs waiting or complete"
[[ "$update" != waiting || -n "$app" ]] || die "--update waiting needs --app"

# One switch for every host mapped to the page server: Chromium reads only the
# last of several.
[[ -z "$resolver_rules" ]] || launch+=(--flag "--host-resolver-rules=$resolver_rules")

# A fake camera and microphone, which macOS doesn't ask about.
[[ -z "$camera$microphone" ]] || launch+=(--flag --use-fake-device-for-media-stream)

probe() { "$probe_dir/probe.sh" send "$@"; }

"$probe_dir/probe.sh" stop
quit_test_clair
"$probe_dir/serve.sh" start >/dev/null

# --- preferences and saved state ---------------------------------------------------
for key in ClairCollapsedPinnedSpaces ClairFavoritesHintDone ClairDeveloperModeSites; do
  defaults delete "$clair_id" "$key" 2>/dev/null || true
done
defaults write "$clair_id" ClairShowsToolbar -bool NO
defaults write "$clair_id" ClairDeveloperModeOffSites -array localhost
defaults write "$clair_id" ClairRestoreWindows -bool YES
# The tip on the downloads button shows for the first download.
defaults write "$clair_id" ClairDownloadsTipShown -bool YES
defaults write "$clair_id" ClairSidebarHidden -bool NO
defaults write "$clair_id" ClairSidebarWidth -float "$width"
[[ -n "$hint" ]] || defaults write "$clair_id" ClairFavoritesHintDone -array Default
# The caret stays on, so that two captures of a field match.
defaults write "$clair_id" NSTextInsertionPointBlinkPeriodOn -float 1000000
defaults write "$clair_id" NSTextInsertionPointBlinkPeriodOff -float 0

pages=http://localhost:8765
profile_id=00000000-0000-4000-8000-000000000001
home=00000000-0000-4000-8000-000000000011
work_space=00000000-0000-4000-8000-000000000012
docs=00000000-0000-4000-8000-000000000021
archive=00000000-0000-4000-8000-000000000022
split=00000000-0000-4000-8000-000000000023
pin() { echo "00000000-0000-4000-8000-0000000000$1"; }
fav_split=00000000-0000-4000-8000-000000000024

# The profile's favorites: the first `$favorites` of these tiles, two pages,
# a split, then more pages. Each tile is one line, its records joined.
favorite_tiles() {
  local tiles=() n
  tiles+=("\"$(pin 31)\": {\"kind\": \"pin\", \"profile\": \"$profile_id\", \"order\": \"a0\", \"url\": \"$pages/favicon.html?star\", \"title\": \"Star\"},")
  tiles+=("\"$(pin 32)\": {\"kind\": \"pin\", \"profile\": \"$profile_id\", \"order\": \"a1\", \"url\": \"$pages/counter.html?favorite\", \"title\": \"Counter favorite\"},")
  tiles+=("\"$fav_split\": {\"kind\": \"split\", \"profile\": \"$profile_id\", \"order\": \"a2\", \"ratio\": 0.5}, \"$(pin 41)\": {\"kind\": \"pin\", \"split\": \"$fav_split\", \"index\": 0, \"url\": \"$pages/counter.html?fav-left\", \"title\": \"Counter fav-left\"}, \"$(pin 42)\": {\"kind\": \"pin\", \"split\": \"$fav_split\", \"index\": 1, \"url\": \"$pages/favicon.html?fav-right\", \"title\": \"Fav right\"},")
  for n in 3 4 5 6 7 8; do
    tiles+=("\"$(pin "5$n")\": {\"kind\": \"pin\", \"profile\": \"$profile_id\", \"order\": \"a$n\", \"url\": \"$pages/counter.html?fav-$n\", \"title\": \"Counter fav-$n\"},")
  done
  for ((n = 0; n < favorites; n++)); do echo "${tiles[$n]}"; done
}

# The pinned items after "Mail", one line each: with --nested-folders, "Docs"
# holding a folder in a folder down to the seventh.
pinned_items() {
  local n outer="$docs"
  cat <<JSON
    "$docs": {"kind": "group", "space": "$home", "order": "a1", "name": "Docs"},
    "$(pin 34)": {"kind": "pin", "space": "$home", "group": "$docs", "order": "a0", "url": "$pages/counter.html?guide", "title": "Counter guide"},
JSON
  if [[ -n "$nested_folders" ]]; then
    for n in 2 3 4 5 6 7; do
      echo "    \"$(pin "6$n")\": {\"kind\": \"group\", \"space\": \"$home\", \"group\": \"$outer\", \"order\": \"a1\", \"name\": \"$n\"},"
      outer="$(pin "6$n")"
    done
    echo "    \"$(pin 35)\": {\"kind\": \"pin\", \"space\": \"$home\", \"group\": \"$outer\", \"order\": \"a0\", \"url\": \"$pages/counter.html?plan\", \"title\": \"Counter plan\"}"
    return
  fi
  cat <<JSON
    "$(pin 35)": {"kind": "pin", "space": "$home", "group": "$docs", "order": "a1", "url": "$pages/counter.html?notes", "title": "Counter notes", "name": "Renamed notes with a name long enough to truncate"},
    "$archive": {"kind": "group", "space": "$home", "order": "a2", "name": "Archive"},
    "$(pin 36)": {"kind": "pin", "space": "$home", "group": "$archive", "order": "a0", "url": "$pages/counter.html?old", "title": "Counter old"},
    "$split": {"kind": "split", "space": "$home", "order": "a3", "ratio": 0.5},
    "$(pin 37)": {"kind": "pin", "split": "$split", "index": 0, "url": "$pages/counter.html?left", "title": "Counter left"},
    "$(pin 38)": {"kind": "pin", "split": "$split", "index": 1, "url": "$pages/counter.html?right", "title": "Counter right"}
JSON
}

# The Spaces after Home, one line each: Work, with an icon, then Spaces
# without one.
other_spaces() {
  local n digits=0123456789ABCDEFGHIJK
  ((spaces < 2)) || echo "    \"$work_space\": {\"name\": \"Work\", \"icon\": \"💼\", \"order\": \"a1\", \"profile\": \"$profile_id\"},"
  for ((n = 3; n <= spaces; n++)); do
    # An order key's digits are 0 to 9, then A to Z: a3 to a9, then aA to aK.
    printf '    "00000000-0000-4000-8000-%012d": {"name": "Space %d", "order": "a%s", "profile": "%s"},\n' \
      "$((10 + n))" "$n" "${digits:n:1}" "$profile_id"
  done
}

# The extensions, by their IDs: Chromium names an unpacked
# extension after its folder's full path, as letters a to p for the hex digits
# of the path's SHA-256.
extension_id() {
  printf '%s' "$1" | shasum -a 256 | cut -c1-32 | tr 0-9a-f a-p
}
pinned=""
paths=()
if [[ -n "$extensions" ]]; then
  for folder in "$probe_dir/extensions/icon-badge" "$root/tests/runtime/extensions/popup-badge"; do
    paths+=("$(cd "$folder" && pwd -P)")
    pinned="$pinned${pinned:+,}\"$(extension_id "${paths[${#paths[@]} - 1]}")\""
  done
fi
# The unpinned ones: each an action with a title, and nothing else.
rm -rf "$work/more-extensions"
for ((n = 1; n <= more_extensions; n++)); do
  folder="$work/more-extensions/$(printf '%02d' "$n")"
  mkdir -p "$folder"
  printf '{"manifest_version": 3, "name": "Probe extension %02d", "version": "1.0", "action": {"default_title": "Probe extension %02d"}}\n' \
    "$n" "$n" >"$folder/manifest.json"
  paths+=("$(cd "$folder" && pwd -P)")
done
((${#paths[@]} == 0)) || launch+=(--flag "--load-extension=$(IFS=,; echo "${paths[*]}")")

profile="$work/profile"
rm -rf "$profile"
mkdir -p "$profile/Default"
# Downloads go to the throwaway folder, not the owner's.
mkdir -p "$work/downloads"
rm -f "$work/downloads"/probe-download*
# With --camera and --microphone, the page server may use them without asking.
exceptions=""
[[ -z "$camera" ]] || exceptions="\"media_stream_camera\":{\"$pages,*\":{\"setting\":1}}"
[[ -z "$microphone" ]] || exceptions="${exceptions:+$exceptions,}\"media_stream_mic\":{\"$pages,*\":{\"setting\":1}}"
content_settings=""
[[ -z "$exceptions" ]] ||
  content_settings=",\"profile\":{\"content_settings\":{\"exceptions\":{$exceptions}}}"
echo "{\"search\":{\"suggest_enabled\":false},\"extensions\":{\"pinned_extensions\":[$pinned]},\"download\":{\"default_directory\":\"$work/downloads\",\"prompt_for_download\":false,\"directory_upgrade\":true}$content_settings}" \
  >"$profile/Default/Preferences"
cat >"$profile/Local State" <<JSON
{"profile": {"info_cache": {"Default": {"name": "Personal"}}},
 "clair": {
  "profiles": {"$profile_id": "Default"},
  "last_space": "$home",
  "spaces": {"version": 1, "spaces": {
$(other_spaces)
    "$home": {"name": "Home", "order": "a0", "profile": "$profile_id"}}},
  "closed_groups": ["$archive"],
  "pins": {"version": 1, "items": {
$(favorite_tiles)
    "$(pin 33)": {"kind": "pin", "space": "$home", "order": "a0", "url": "$pages/favicon.html?mail", "title": "Mail"},
$(pinned_items)}}}}
JSON

# --- an update that waits ----------------------------------------------------------
# Makes a copy of the app that trusts the test-only key and reads the test
# feed, and a newer version of it for the feed to offer, then launches the
# copy in place of the app.
update_copy() {
  local dir="$work/update" key copy new zip version=99.0.0 build=99999
  key="$(cat "$root/tests/runtime/update-key/public-ed-key.txt")"
  copy="$dir/app/Clair.app" new="$dir/new/Clair.app" zip="$dir/feed/Clair-$version.zip"
  # Quitting the last copy started Sparkle's installer on it. Wait for that to
  # finish before the copy is replaced.
  for _ in $(seq 1 60); do pgrep -x Autoupdate >/dev/null || break; sleep 1; done
  rm -rf "$dir/app" && mkdir -p "$dir/app" "$dir/new" "$dir/feed"
  ditto "$app" "$copy"
  /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $key" "$copy/Contents/Info.plist"
  # Only a package marked non-official reads CLAIR_TEST_FEED_URL. The test
  # copies are, but the mark is set again in case the app was packaged
  # another way.
  /usr/libexec/PlistBuddy -c "Delete :ClairNonOfficialPackage" "$copy/Contents/Info.plist" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :ClairNonOfficialPackage bool true" "$copy/Contents/Info.plist"
  codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$copy" 2>/dev/null ||
    die "couldn't sign the copy of the app"
  # The update is a test copy of Clair with a newer version. It's made once,
  # from the first app used, since zipping takes a while: only its version
  # and its signature matter, and it's only ever installed into the copy.
  if [[ ! -f "$zip" ]]; then
    rm -rf "$new"
    ditto "$copy" "$new"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion $build" \
      "$new/Contents/Info.plist"
    codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$new" 2>/dev/null ||
      die "couldn't sign the update"
    ditto -c -k --keepParent "$new" "$zip.part" && mv "$zip.part" "$zip"
    rm -rf "$new"
  fi
  rm -f "$dir/feed/appcast.xml"
  "$root/scripts/make-test-appcast.sh" --appcast "$dir/feed/appcast.xml" --dmg "$zip" --version "$version" \
    --build "$build" --base-url http://localhost:8765/feed >/dev/null || die "couldn't make the test feed"
  # Sparkle checks soon after a launch only if it never has, and starts over
  # without an update it had begun.
  defaults delete "$clair_id" SULastCheckTime 2>/dev/null || true
  rm -rf "$HOME/Library/Caches/$clair_id/org.sparkle-project.Sparkle"
  launch+=(--app "$copy" --env CLAIR_TEST_FEED_URL=http://localhost:8765/feed/appcast.xml)
}

# --- the launch --------------------------------------------------------------------
urls=()
for name in counter.html?one favicon.html?two audio.html counter.html?named counter.html?paneA counter.html?paneB; do
  urls+=("$pages/$name")
done
# Chromium opens a guest window for the tabs, and no other, with --guest.
[[ -z "$guest" ]] || launch+=(--flag --guest)
"$probe_dir/launch-clair.sh" "${launch[@]}" "${urls[@]}"
"$probe_dir/probe.sh" start "$clair_id" >/dev/null

# Waits for the accessibility tree to hold every one of the texts given.
shows() {
  local tree text missing _
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    tree="$(probe "sleep 1" tree)" missing=""
    for text in "$@"; do
      grep -qF "$text" <<<"$tree" || missing="$missing $text;"
    done
    [[ -n "$missing" ]] || return 0
  done
  die "the sidebar shows no$missing"
}

# Waits up to `$1` seconds for the accessibility tree to hold the text `$2`.
waits_for() {
  local waited
  for ((waited = 0; waited < $1; waited += 2)); do
    grep -qF -- "$2" <<<"$(probe "sleep 2" tree)" && return 0
  done
  die "the sidebar shows no $2 after $1 s"
}

shows "'Counter one'" "'Clair favicon test page'" "'Probe audio'" "'Counter named'" "'Counter paneA'" "'Counter paneB'"
if [[ -n "$guest" ]]; then
  # The pointer rests on the page, over nothing that reacts to it.
  probe "hover 700 600" "sleep 1.5" >/dev/null
  exit 0
fi

# --- what only a running Clair can have --------------------------------------------
# The centre of the first element of that identifier or label, in the window.
click() { "$probe_dir/click-element.sh" "$@"; }

click "Counter named" right
probe "sleep 0.8" "menu Rename…" "sleep 0.8" "type Renamed tab" "key return" "sleep 0.5" >/dev/null
click "Counter paneA" right
probe "sleep 0.8" >/dev/null
click "Split with Tab"
probe "sleep 0.8" "menu Counter paneB" "sleep 1.5" >/dev/null
shows "'Counter paneA, Counter paneB'" "'Renamed tab'"

# A rename in place leaves the sidebar without hover until Clair is next
# activated, so this state is restored by another launch.
"$probe_dir/probe.sh" stop
quit_test_clair
if [[ "$update" == complete ]]; then
  # The first launch of a newer version than the last one run.
  defaults write "$clair_id" ClairLastRunVersion -string 0.0.1
elif [[ "$update" == waiting ]]; then
  update_copy
fi
"$probe_dir/launch-clair.sh" "${launch[@]}"
"$probe_dir/probe.sh" start "$clair_id" >/dev/null
shows "'Counter one'" "'Clair favicon test page'" "'Renamed tab'" "'Counter paneA, Counter paneB'"
# Chromium loads no sound in a tab that never showed.
click "Probe audio"
shows clair.tabSpeaker
click "Counter one"
[[ -z "$extensions" ]] || shows "'Probe icon and badge'" "'3 badges for this page'"
case "$update" in
  complete) shows clair.updateComplete ;;
  # Sparkle checks, downloads and unpacks the update first.
  waiting) waits_for 180 clair.updateBanner ;;
esac
# More tabs only now, so that every row the steps above click shows. The
# last one stays active, at the end of the list.
if [[ -n "$many_tabs" ]]; then
  for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
    probe "key t cmd" "sleep 0.8" "type localhost:8765/counter.html?more$n" "key return" "sleep 1" >/dev/null
  done
  shows "'Counter more12'"
fi
if [[ -n "$download" ]]; then
  # The download starts from the tab that shows, which stays on its page.
  query="bytes=200000&hold=3600"
  case "$download" in
    done) query="bytes=200000&hold=0" ;;
    failed) query="bytes=200000&fail=1" ;;
  esac
  probe "key l cmd" "sleep 0.8" "type localhost:8765/download?$query" "key return" "sleep 2" >/dev/null
  case "$download" in
    done) shows "'clair.downloads', label: 'Downloads', value: New" ;;
    running) shows "'clair.downloads', label: 'Downloads', value: 50%" ;;
    # Chromium tries a download that failed again a few times before it
    # gives up.
    failed) probe "sleep 5" >/dev/null ;;
  esac
fi
# The pointer rests on the page, over nothing that reacts to it.
probe "hover 700 600" "sleep 1.5" >/dev/null
