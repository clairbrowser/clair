#!/bin/bash
# Resizes the test copy's window through its sizes in each of a list of
# states, and fails when Clair logs a layout fault or an element of the
# window leaves it (tests/probe/README.md).
#
#   resize-walk.sh [--app <path>] [--states <state>[,<state>]...] [--steps <n>]
#                  [--appearance light|dark] [--incognito] [--recording] [--selection]
#                  [--media] [--list]
#
# It launches the checkout's Clair, or the one --app names, in
# sidebar-state.sh's state with its layout check on, and in each state
# resizes the window from its minimum, 500 × 300, to the screen's visible
# size and back, in --steps steps each way (6 by default). After each step it
# reads the accessibility tree: an element of Clair's with an identifier
# that reaches past the window's edge fails, unless it's in a list that
# scrolls or in the page. At the end of each state it reads Clair's log, from
# the walk's start, for AppKit's layout errors, such as "Unable to
# simultaneously satisfy constraints", and the layout check's reports of
# ambiguous layouts (LayoutCheck.swift), and fails on those no state before
# reported. A log that can't be read, or that doesn't show the
# check running after a launch, fails too: a build from before the check, run
# with --app, fails that way.
#
# The states, in this order (--list prints them): shown (the sidebar at its
# default width), hidden, revealed (hidden, then shown over the page by the
# pointer at the window's edge), toolbar, split, developer (a page in
# developer mode, with the sidebar shown and then hidden, when its bar holds
# the most), no-tab (a new window, which
# shows no tab, with its command bar closed), blank (a blank window on a page,
# with "Move to…" in its header; skipped with --media or --recording), peek, command-bar, find,
# page-full-screen (a page in full screen, which takes the screen and isn't
# resized: it's checked once), widest (the sidebar at 500 pt, which
# relaunches Clair) and narrowest (the sidebar at 164 pt, which does too). --states runs some of them, in the order given.
#
# --appearance switches the Mac to Light or Dark Mode for the walk, and back
# after; without it the walk runs in the Mac's. --incognito walks an
# incognito window, which it opens after each launch: it has no Spaces, so
# no Today split, and the split state is skipped.
#
# --recording launches Clair with sidebar-state.sh's --camera and turns the
# Today tab "Renamed tab" into pages/camera.html, which keeps the camera, so
# its row shows the recording dot; a state whose tree lacks clair.recordingDot
# while the sidebar shows fails. It doesn't go with --incognito.
#
# --media turns the Today tab "Renamed tab" into pages/media.html, which
# plays in the background, so the sidebar shows a media player's card; a state
# whose tree lacks clair.mediaPlayer while the sidebar shows fails. It doesn't
# go with --incognito or --recording, which uses the same tab.
#
# --selection Cmd+clicks the first two Today tabs after each launch, so they
# are selected with the active one; a state whose tree has fewer than three
# selected tab rows while the sidebar shows fails. It goes only with the states
# that keep a selection (shown, hidden, revealed, widest and narrowest), named
# with --states, and not with --incognito.
#
# Each fault is printed, and the exit status is 1 when there is any. A few
# that main has too, and that a later change fixes, are printed as known and
# fail nothing (`known`). It drives Clair through the probe and resizes its
# window through System Events: leave the Mac alone while it runs. It changes
# Clair's preferences, which it puts back, as compare.sh does.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

all_states="shown hidden revealed toolbar split developer no-tab blank peek command-bar find page-full-screen widest narrowest"
arguments=("$@")
app="" states="$all_states" steps=6 appearance="" incognito="" recording="" selection="" media=""
while (($# > 0)); do
  case "$1" in
    --app) app="${2-}"; shift 2 || die "--app needs a path" ;;
    --states)
      states="$(tr , ' ' <<<"${2-}")"
      [[ -n "$states" ]] || die "--states needs names"
      shift 2 ;;
    --steps) steps="${2-}"; shift 2 || die "--steps needs a number" ;;
    --appearance)
      appearance="${2-}"
      [[ "$appearance" == light || "$appearance" == dark ]] || die "--appearance needs light or dark"
      shift 2 ;;
    --incognito) incognito=1; shift ;;
    --recording) recording=1; shift ;;
    --selection) selection=1; shift ;;
    --media) media=1; shift ;;
    --list) tr ' ' '\n' <<<"$all_states"; exit 0 ;;
    *) sed -n '/^#   resize-walk.sh/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
  esac
done
[[ "$steps" =~ ^[1-9][0-9]?$ ]] || die "--steps needs a number from 1 to 99"
[[ -z "$recording" || -z "$incognito" ]] || die "--recording doesn't go with --incognito"
[[ -z "$media" || -z "$incognito$recording" ]] || die "--media doesn't go with --incognito or --recording"
for state in $states; do
  [[ " $all_states " == *" $state "* ]] || die "no state named $state; see --list"
done
# An incognito window has no Today tabs to select, and the other states'
# setup presses a row or changes the active tab, which ends the selection.
[[ -z "$selection" || -z "$incognito" ]] || die "--selection doesn't go with --incognito"
if [[ -n "$selection" ]]; then
  for state in $states; do
    case "$state" in
      shown | hidden | revealed | widest | narrowest) ;;
      *) die "--selection goes with the states shown, hidden, revealed, widest and narrowest: name them with --states" ;;
    esac
  done
fi

# One script at a time changes Clair's preferences: a second would save the
# first's test settings as the owner's (lib.sh).
hold_preferences ${arguments[@]+"${arguments[@]}"}
out="$work/resize-walk"
mkdir -p "$out"
build_tools

# --- preferences -------------------------------------------------------------------
# The Mac's appearance, read only when the walk changes it, and before the
# preferences are saved: a query that fails then leaves nothing to put back.
dark=""
if [[ -n "$appearance" ]]; then
  dark="$(osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode')" ||
    die "couldn't read the Mac's appearance"
fi
save_preferences
set_dark() {
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1" >/dev/null
}
put_back() {
  "$probe_dir/probe.sh" stop >/dev/null 2>&1 || true
  quit_test_clair
  "$probe_dir/serve.sh" stop >/dev/null 2>&1 || true
  put_back_preferences
  [[ -z "$appearance" ]] || set_dark "$dark" || true
}
trap put_back EXIT
case "$appearance" in
  light) set_dark false ;;
  dark) set_dark true ;;
esac

probe() { "$probe_dir/probe.sh" send "$@"; }
click() { "$probe_dir/click-element.sh" "$@"; }

# --- launching ---------------------------------------------------------------------
launched_width="" launched_pid=""
# Launches Clair in sidebar-state.sh's state with the sidebar `$1` points wide.
launch() {
  local options=(--width "$1")
  [[ -z "$app" ]] || options+=(--app "$app")
  [[ -z "$recording" ]] || options+=(--camera)
  "$probe_dir/sidebar-state.sh" "${options[@]}" >"$out/launch.log" 2>&1 ||
    { tail -3 "$out/launch.log" >&2; die "the state wasn't reached; see $out/launch.log"; }
  # The packaged copy, for the next launch.
  [[ -n "$app" ]] || app="$(test_clair)"
  launched_width="$1"
  # The log must show the layout check running in the Clair this launch
  # leaves running: sidebar-state.sh starts Clair twice, and the check of
  # the first says nothing of the second.
  launched_pid="$(clair_pid)"
  [[ -n "$launched_pid" ]] || die "the test copy doesn't run after its launch"
  if [[ -n "$recording" ]]; then
    # "Renamed tab", the first Today tab, which no state uses, keeps the
    # camera in the background, and the last Today tab shows again.
    click "Renamed tab"
    probe "sleep 1" "key l cmd" "sleep 1" "type localhost:8765/camera.html" "key return" "sleep 3" >/dev/null
    click clair.tabRow left 4
    probe "sleep 1" >/dev/null
  fi
  if [[ -n "$media" ]]; then
    # "Renamed tab", the first Today tab, which no state uses, plays in the
    # background, and the last Today tab shows again.
    click "Renamed tab"
    probe "sleep 1" "key l cmd" "sleep 1" "type localhost:8765/media.html" "key return" "sleep 3" >/dev/null
    click clair.tabRow left 4
    probe "sleep 1" >/dev/null
  fi
  if [[ -n "$incognito" ]]; then
    # In front of the window sidebar-state.sh set up: the probe's main
    # window, and System Events' first.
    probe "key n cmd,shift" "sleep 2.5" >/dev/null
    # Its sidebar's badge, read as its text, where a normal window shows
    # its Space.
    grep -qE "StaticText,.*value: Incognito(,|$)" <<<"$(probe tree)" ||
      die "the incognito window didn't open: no Incognito badge in the tree"
    # It opens with no tab and the command bar: every state starts from a page,
    # with the keyboard in it.
    probe "type localhost:8765/counter.html" "key return" "sleep 2" "click 700 600" "sleep 0.5" >/dev/null
  fi
  if [[ -n "$selection" ]]; then
    # The first two Today tabs, with the active one: three rows.
    local window spot n
    window="$(probe frame | tr -d '(),' | awk '{ printf "%d %d", $1, $2 }')"
    for n in 1 2; do
      spot="$(probe tree | awk -v nth="$n" -v origin="$window" '
        BEGIN { split(origin, o, " ") }
        /identifier: .clair\.tabRow./ && ++seen == nth && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
          s = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", s); split(s, f, " ")
          printf "%d %d", f[1] + f[3] / 2 - o[1], f[2] + f[4] / 2 - o[2]; exit }')"
      [[ -n "$spot" ]] || die "the sidebar has no Today tab number $n to select"
      probe "click $spot cmd" "sleep 0.5" >/dev/null
    done
    probe "hover 700 600" "sleep 0.5" >/dev/null
  fi
}

clair_pid() { pgrep -f "^$(test_clair)/Contents/MacOS/Clair( |$)" | head -1 || true; }

# --- the window's sizes --------------------------------------------------------------
# The main screen's visible frame, from its top-left corner as System Events
# counts: "x y width height".
read -r screen_x screen_y screen_w screen_h <<<"$(osascript -l JavaScript -e '
  ObjC.import("AppKit")
  var screen = $.NSScreen.mainScreen, f = screen.visibleFrame
  ;[f.origin.x, screen.frame.size.height - f.origin.y - f.size.height, f.size.width, f.size.height]
    .map(Math.floor).join(" ")')"
[[ "$screen_w" =~ ^[0-9]+$ ]] || die "couldn't read the screen's size"

# The sizes, "width height" a line: from the smallest up, and back down.
sizes() {
  local up
  up="$(awk -v n="$steps" -v w="$screen_w" -v h="$screen_h" 'BEGIN {
    for (i = 0; i <= n; i++) printf "%d %d\n", 500 + (w - 500) * i / n, 300 + (h - 300) * i / n }')"
  echo "$up"
  sed '$d' <<<"$up" | tail -r
}

# Sets the window's place and size through System Events, which quits when
# idle, so the first call after may fail while it starts again.
resize() {
  local script="tell application \"System Events\" to tell (first process whose unix id is $1) to tell window 1
    set position to {$screen_x, $screen_y}
    set size to {$2, $3}
  end tell"
  osascript -e "$script" >/dev/null 2>&1 || { sleep 2; osascript -e "$script" >/dev/null; } ||
    die "$state: couldn't resize the window"
}

# --- the checks --------------------------------------------------------------------
faults=0
fault() {
  faults=$((faults + 1))
  echo "$state: $1"
}

# Elements of the main window with a clair.* identifier that reach past its
# edges by more than a point, from the probe's tree: not those in a list that
# scrolls, which clips them, or in the page. A hidden sidebar leaves the tree
# with its collapsed split view item.
check_tree() {
  local tree outside
  tree="$(probe tree)"
  outside="$(awk '
    function frame(line, f,   s) {
      if (!match(line, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/)) return 0
      s = substr(line, RSTART, RLENGTH); gsub(/[{},]/, " ", s); split(s, f, " ")
      return 1
    }
    { match($0, /^ */); depth = RLENGTH }
    # The first window is the main one; its subtree ends with the next line
    # as shallow as it.
    !window && /^ *Window/ { window = 1; wdepth = depth; frame($0, w); next }
    !window { next }
    depth <= wdepth { exit }
    # What scrolls or is the page: skipped with what it holds.
    skip && depth > skipdepth { next }
    { skip = 0 }
    /^ *(ScrollView|WebView|Table|Outline),/ { skip = 1; skipdepth = depth }
    /identifier: .clair\./ && frame($0, f) && f[3] > 0 && f[4] > 0 {
      if (f[1] < w[1] - 1 || f[2] < w[2] - 1 || f[1] + f[3] > w[1] + w[3] + 1 || f[2] + f[4] > w[2] + w[4] + 1) {
        sub(/^ */, ""); sub(/, 0x[0-9a-f]+/, ""); print
      }
    }' <<<"$tree")"
  if [[ -n "$outside" ]]; then
    while IFS= read -r line; do
      if known "$line"; then
        echo "$state: known, at $1, past the window's edge: ${line:0:160}"
      else
        fault "at $1, past the window's edge: ${line:0:160}"
      fi
    done <<<"$outside"
  fi
}

# Whether the element on the tree's line `$1` is past the window's edge in a
# way a later change fixes, and `main` does too: it's printed, and fails
# nothing. Take each out with its fix.
known() {
  case "$state:$1" in
    # None is left. One a later change fixes goes here, as
    # <state>:*"identifier: '<identifier>'"*) return 0 ;;
    *) return 1 ;;
  esac
}

# The layout faults Clair logged since `$1`, the walk's start, that no state
# before has reported, as tests/runtime/run.sh reads them. Each state reads
# from the same start, so no fault falls between two reads. An empty read
# proves nothing, so a `log show` that fails is a fault, and so is a launch
# whose Clair logged no "The layout check is on": the check didn't run, as in
# a build from before it, or the log wasn't read.
check_log() {
  local log="$out/$state.log" read="$out/$state.read" seen="$out/seen.log"
  if ! /usr/bin/log show --start "$1" --style compact --info --predicate \
    'process == "Clair" AND ((subsystem == "com.apple.AppKit" AND category == "Layout" AND (messageType == error OR messageType == fault)) OR (subsystem == "com.clairbrowser.clair" AND (eventMessage BEGINSWITH "Layout check:" OR eventMessage BEGINSWITH "The layout check is on")))' \
    >"$read" 2>&1; then
    fault "couldn't read Clair's log, so its layout faults are unknown: $(tail -1 "$read")"
    return
  fi
  # The Clair launched last says the check is on, from its own process.
  if [[ -n "$launched_pid" ]]; then
    grep -q "Clair\[$launched_pid:.*The layout check is on" "$read" ||
      fault "Clair's log has no \"The layout check is on\" from the Clair launched last (process $launched_pid): the check didn't run, or the log wasn't read"
    launched_pid=""
  fi
  # A line already reported, with its time to the millisecond, is left out.
  touch "$seen"
  grep -v -e '^Timestamp' -e 'The layout check is on' "$read" | grep -vxF -f "$seen" >"$log" || true
  cat "$log" >>"$seen"
  if grep -qE 'Unable to|Layout check:|\[com\.apple\.AppKit:Layout\]' "$log"; then
    fault "Clair logged layout faults (all of them in $log):"
    grep -E 'Unable to|Layout check:|\[com\.apple\.AppKit:Layout\]' "$log" | cut -c1-200 | head -10
  fi
}

# With --recording, a fault unless the tree has the recording dot, while the
# sidebar shows.
check_recording() {
  [[ -n "$recording" && "$state" != hidden ]] || return 0
  grep -q "identifier: 'clair.recordingDot'" <<<"$(probe tree)" ||
    fault "the tree has no clair.recordingDot, though a tab keeps the camera"
}

# With --media, a fault unless the tree has a media player's card, while the
# sidebar shows.
check_media() {
  [[ -n "$media" && "$state" != hidden ]] || return 0
  grep -q "identifier: 'clair.mediaPlayer'" <<<"$(probe tree)" ||
    fault "the tree has no clair.mediaPlayer, though a tab plays in the background"
}

# With --selection, a fault unless three tab rows are selected, while the
# sidebar shows.
check_selection() {
  [[ -n "$selection" && "$state" != hidden ]] || return 0
  local count
  count="$(probe tree | grep -c "identifier: 'clair.tabRow'.*, Selected" || true)"
  ((count >= 3)) || fault "the tree has $count selected tab rows, not the three --selection selects"
}

# Resizes the window through its sizes, checking the tree at each, and gives
# it back its size, which the states' clicks are placed in.
walk() {
  local pid width height before sidebar=1
  pid="$(clair_pid)"
  [[ -n "$pid" ]] || die "$state: the test copy doesn't run"
  # The developer state walks with its sidebar hidden too.
  if [[ "$state" == developer ]] && ! grep -q "identifier: 'clair.sidebar'" <<<"$(probe tree)"; then
    sidebar=
  fi
  if [[ -n "$sidebar" ]]; then
    check_recording
    check_media
    check_selection
  fi
  before="$(probe frame | tr -d '(),' | awk '{ printf "%d %d", $3, $4 }')"
  while read -r width height; do
    resize "$pid" "$width" "$height"
    [[ -z "$sidebar" ]] || check_media
    sleep 0.8
    check_tree "$width × $height"
  done < <(sizes)
  read -r width height <<<"$before"
  resize "$pid" "$width" "$height"
  sleep 0.8
}

# --- the states ----------------------------------------------------------------------
# Fails the state unless the tree has an element identified as `$1`: its
# setup didn't reach it.
expect() {
  grep -q "identifier: '$1'" <<<"$(probe tree)" || die "$state: the state wasn't reached: nothing is identified as $1"
}

# Shift+clicks the page's link titled `$1` in its middle, wherever the page
# is in the window (the toolbar, the sidebar's width): a Peek.
shift_click_link() {
  local window link
  window="$(probe frame | tr -d '(),' | awk '{ printf "%d %d", $1, $2 }')"
  link="$(probe tree | awk -v title="title: '$1'" 'index($0, title) && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
    s = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", s); split(s, f, " ")
    printf "%d %d", f[1] + f[3] / 2, f[2] + f[4] / 2; exit }')"
  [[ -n "$link" ]] || die "$state: the page has no link titled $1"
  read -r wx wy <<<"$window"
  read -r lx ly <<<"$link"
  probe "click $((lx - wx)) $((ly - wy)) shift" >/dev/null
}

# Each sets its state up, walks, and puts the window back as it was.
run_state() {
  case "$state" in
    shown) walk ;;
    widest) walk ;;
    narrowest) walk ;;
    hidden)
      probe "key s cmd" "sleep 1.5" >/dev/null
      walk
      probe "key s cmd" "sleep 1.5" >/dev/null ;;
    revealed)
      probe "key s cmd" "sleep 1.5" "hover 1 120" "sleep 1" >/dev/null
      walk
      probe "hover 400 120" "sleep 1" "key s cmd" "sleep 1.5" >/dev/null ;;
    toolbar)
      probe "menu Show Toolbar" "sleep 1.5" >/dev/null
      expect clair.toolbar
      walk
      probe "menu Hide Toolbar" "sleep 1.5" >/dev/null ;;
    split)
      # An incognito window has no Spaces, so no Today split.
      if [[ -n "$incognito" ]]; then
        echo "$state: skipped in an incognito window, which has no Today split"
        return
      fi
      # The Today split, then the last Today tab again.
      click clair.splitChip.0 left 2
      probe "sleep 1.5" >/dev/null
      expect clair.pane.1
      walk
      click clair.tabRow left 4
      probe "sleep 1" >/dev/null ;;
    developer)
      probe "key d ctrl" "sleep 1.5" >/dev/null
      expect clair.developerBar
      walk
      probe "key s cmd" "sleep 1.5" >/dev/null
      walk
      probe "key s cmd" "sleep 1.5" "key d ctrl" "sleep 1.5" >/dev/null ;;
    no-tab)
      # In front of the window sidebar-state.sh set up, as an incognito window
      # is.
      probe "key n cmd${incognito:+,shift}" "sleep 2.5" "key escape" "sleep 0.8" >/dev/null
      expect new-tab-page
      walk
      probe "key w cmd,shift" "sleep 1.5" >/dev/null ;;
    blank)
      # The tab that plays, or keeps the camera, is another window's, which a
      # blank window's sidebar doesn't show.
      if [[ -n "$media$recording" ]]; then
        echo "$state: skipped with --media or --recording, whose tab isn't in a blank window"
        return
      fi
      # The pointer rests in the sidebar, which every size has under it, so
      # that "Move to…" takes its room beside the title.
      probe "key n cmd,ctrl" "sleep 2.5" "type localhost:8765/counter.html" "key return" "sleep 2" \
        "hover 100 200" "sleep 1" >/dev/null
      expect clair.blankWindowHeader
      expect clair.moveAllTabs
      walk
      probe "key w cmd,shift" "sleep 1.5" >/dev/null ;;
    peek)
      probe "key l cmd" "sleep 1.2" "type localhost:8765/colour.html" "key return" "sleep 2" >/dev/null
      shift_click_link "peek link A"
      probe "sleep 2" >/dev/null
      expect clair.peek
      walk
      probe "key escape" "sleep 1.2" "key [ cmd" "sleep 1.5" >/dev/null ;;
    command-bar)
      probe "key l cmd" "sleep 1" >/dev/null
      expect clair.commandBarField
      walk
      probe "key escape" "sleep 0.8" >/dev/null ;;
    find)
      probe "key f cmd" "sleep 1" "type Counter" "sleep 1" >/dev/null
      expect clair.findField
      walk
      probe "key escape" "sleep 0.8" >/dev/null ;;
    page-full-screen)
      # A page in full screen takes the screen: checked once, not resized.
      probe "key t cmd" "sleep 1" "type localhost:8765/fullscreen.html" "key return" "sleep 2" \
        "click 700 400" "sleep 3" >/dev/null
      check_tree "full screen"
      probe "click 700 400" "sleep 3" "key w cmd" "sleep 1" >/dev/null
      # The last Today tab again; an incognito window shows its one tab.
      if [[ -z "$incognito" ]]; then
        click clair.tabRow left 4
        probe "sleep 1" >/dev/null
      fi ;;
  esac
}

# Every state's log is read from the walk's start, before the first launch:
# AppKit reports a conflict once, as it first meets it, which may be as the
# window opens, and a fixed start leaves no time between two reads unread.
since="$(date '+%Y-%m-%d %H:%M:%S')"
rm -f "$out/seen.log"
for state in $states; do
  wanted=228
  [[ "$state" == widest ]] && wanted=500
  [[ "$state" == narrowest ]] && wanted=164
  [[ "$launched_width" == "$wanted" ]] || launch "$wanted"
  echo "$state"
  run_state
  check_log "$since"
done

echo "$faults faults"
((faults == 0))
