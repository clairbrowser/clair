#!/bin/bash
# Shows that two builds' sidebars look and read the same: puts each in
# sidebar-state.sh's state, captures it in a list of states, and reports the
# pixels and the accessibility elements that differ (tests/probe/README.md,
# migrate-sidebar-to-appkit D23).
#
#   compare.sh [--base <ref>] [--head <ref>] [--modes <mode>[,<mode>]...]
#              [--states <state>[,<state>]...] [--keep-base] [--list]
#
# --base is the build to compare with (default: main). --head is the other
# (default: the checkout, with its uncommitted changes). The modes are light,
# dark and narrow (Light Mode with a sidebar narrow enough for the compact top
# row); all three by default. --states captures only those states, and --list
# prints them. --keep-base reuses the base's captures of an earlier run.
#
# Each difference is printed and the exit status is 1 when there is any. The
# captures are in build/probe/compare/<base|head>/<mode>/. It takes over the
# pointer and the keyboard: leave the Mac alone while it runs, and keep other
# windows from moving behind Clair's, as its sidebar shows them blurred. The
# dark mode switches the Mac to Dark Mode. Sound is muted meanwhile, and the
# appearance, the volume and Clair's preferences are put back.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

out="$work/compare"
# How far apart two captures of the same thing may be in any of r, g and b.
tolerance=2

# --- the states --------------------------------------------------------------------
# One per line: the state's name, the modes it's captured in (L, D, N), and
# what it does, as functions below. The pointer is away from the sidebar
# before and after each. The toolbar shows from its first state on. The rename
# is last: one leaves the sidebar without hover.
states() {
  cat <<'EOF'
rest              LDN rest
hover-hide        LD  hover clair.hideSidebar
hover-back        LDN hover clair.back
hover-reload      LD  hover clair.reload
hover-copyURL     LDN hover_in_sidebar clair.copyURL
hover-controls    LDN hover_in_sidebar clair.siteControls
hover-topRowMenu  N   hover clair.topRowMenu
hover-downloads   LD  hover clair.downloads
hover-new         LD  hover clair.footerNew
hover-header      LD  hover clair.spaceHeader
hover-more        LD  hover_more
hover-favorite    LD  hover clair.favoriteTile
hover-tab         LDN hover clair.tabRow
hover-tabClose    LD  hover_trailing clair.tabRow
hover-speaker     LD  hover clair.tabSpeaker
hover-pin         LD  hover clair.pinRow
hover-pinClose    LD  hover_trailing clair.pinRow
hover-folder      LD  hover clair.folderRow
hover-split       LD  hover clair.splitChip.0 2
hover-splitClose  LD  hover_trailing clair.splitChip.0 2
hover-newTab      LD  hover clair.newTabRow
press-hide        LD  press clair.hideSidebar
press-reload      LD  press clair.reload
press-downloads   LD  press clair.downloads
press-tab         LD  press_row 4
press-tabClose    LD  press_trailing clair.tabRow
press-speaker     LD  press clair.tabSpeaker
menu-new          LD  click_open clair.footerNew
menu-more         LD  menu_more
menu-topRow       N   click_open clair.topRowMenu
controls          LD  controls
inactive          LD  inactive
inactive-hover    LD  inactive_hover
folder-closed     LD  folder_closed
collapsed         LD  collapsed
command-bar       LD  command_bar
space-work        LD  space_work
toolbar           LD  rest
toolbar-sidebar   LD  rest
toolbar-hide      LD  hover clair.hideSidebar
toolbar-back      LD  hover clair.back
toolbar-reload    LD  hover clair.reload
toolbar-copyURL   LD  hover clair.copyURL
toolbar-controls  LD  hover clair.siteControls
toolbar-split     LD  hover clair.splitButton
toolbar-press     LD  press clair.hideSidebar
toolbar-inactive  LD  inactive
rename            LD  rename
EOF
}

# --- arguments ---------------------------------------------------------------------
base_ref=main head_ref="" modes=light,dark,narrow only="" keep_base=""
while (($# > 0)); do
  case "$1" in
    --base) base_ref="${2-}"; shift 2 || die "--base needs a ref" ;;
    --head) head_ref="${2-}"; shift 2 || die "--head needs a ref" ;;
    --modes) modes="${2-}"; shift 2 || die "--modes needs light, dark or narrow" ;;
    --states) only=",${2-},"; shift 2 || die "--states needs names" ;;
    --keep-base) keep_base=1; shift ;;
    --list) states | awk '{ print $1 }'; exit 0 ;;
    *) sed -n '/^#   compare.sh/,/^#  *\[--states/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
  esac
done
[[ "$modes" =~ ^(light|dark|narrow)(,(light|dark|narrow))*$ ]] || die "--modes takes light, dark and narrow"
if [[ -n "$only" ]]; then
  IFS=, read -r -a names <<<"${only:1:${#only}-2}"
  for name in "${names[@]}"; do
    states | awk '{ print $1 }' | grep -qxF -- "$name" || die "no state named $name; see --list"
  done
fi

mkdir -p "$out"
build_tools

# --- preferences and sound ---------------------------------------------------------
# One run at a time: a second would save the first's test preferences as the
# owner's.
lock="$out/lock"
take_lock() { (set -o noclobber && echo $$ >"$lock") 2>/dev/null; }
if ! take_lock; then
  kill -0 "$(cat "$lock")" 2>/dev/null && die "another compare.sh runs, with the process ID $(cat "$lock")"
  # Left by a run that was killed.
  rm -f "$lock"
  take_lock || die "another compare.sh just started"
fi
saved="$out/defaults.plist"
defaults export "$clair_id" "$saved" || die "couldn't save Clair's preferences"
plutil -lint -s "$saved" || die "couldn't save Clair's preferences"
dark="$(osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode')"
set_dark() {
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"
}
muted="$(osascript -e 'output muted of (get volume settings)')"
put_back() {
  "$probe_dir/probe.sh" stop || true
  quit_test_clair
  "$probe_dir/serve.sh" stop || true
  # import adds to what's there, so the domain is emptied first, once the
  # saved copy is known to read.
  if plutil -lint -s "$saved"; then
    defaults delete "$clair_id" >/dev/null 2>&1 || true
    defaults import "$clair_id" "$saved" || echo "compare.sh: Clair's preferences are saved in $saved" >&2
  fi
  rm -f "$lock"
  osascript -e "set volume output muted $muted" || true
  set_dark "$dark" || true
}
trap put_back EXIT
osascript -e 'set volume output muted true'

# --- the two builds ----------------------------------------------------------------
# Packages the ref `$2`, or the checkout when it's empty, as `$1` and prints
# the app's path.
build() {
  local side="$1" ref="$2" tree="$root" dir="$out/$1-build" log="$out/$1.log" app
  mkdir -p "$dir"
  if [[ -n "$ref" ]]; then
    tree="$out/$side-tree"
    if [[ -e "$tree/.git" ]]; then
      git -C "$tree" checkout --quiet --detach --force "$(git -C "$root" rev-parse --verify "$ref^{commit}")"
    else
      git -C "$root" worktree prune
      git -C "$root" worktree add --quiet --detach "$tree" "$ref"
    fi
  fi
  # The engines launch-clair.sh downloaded.
  mkdir -p "$work/clair/engines"
  ln -sfn "$work/clair/engines" "$dir/engines"
  "$tree/scripts/run-local.sh" --no-launch --work "$dir" >"$log" 2>&1 ||
    { tail -5 "$log" >&2; die "packaging $side failed; see $log"; }
  app="$(tail -1 "$log")"
  [[ -d "$app" ]] || die "packaging $side printed no app; see $log"
  echo "$app"
}

# --- capturing ---------------------------------------------------------------------
probe() { "$probe_dir/probe.sh" send "$@"; }

# The window's corner on the screen, the sidebar's strip with room for what
# reaches over the page (tooltips, menus, the Site Control Center), and the
# window's top inside the page's card, with the toolbar. The window's edges
# around the card stay out: what's behind the window shows through them.
place_window() {
  local frame ww wh
  frame="$(probe frame)"
  read -r wx wy ww wh <<<"$(tr -d '(),' <<<"$frame" | awk '{ printf "%d %d %d %d", $1, $2, $3, $4 }')"
  strip="$wx,$wy,520,$wh"
  top="$wx,$((wy + 12)),$((ww - 16)),160"
  # A place that reacts to no pointer, on the page.
  away_x=700 away_y=600
}

tree() { probe tree >"$tree_file"; }

# Prints the centre, trailing button's centre and corner of the `$2`th element
# with the identifier `$1`, in the window's points: "cx cy tx left top right
# bottom".
spot() {
  awk -v id="identifier: '$1'" -v nth="${2:-1}" -v ox="$wx" -v oy="$wy" '
    index($0, id) && !/\{0\.0, 0\.0\}\}/ && ++n == nth {
      match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/)
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      printf "%d %d %d\n", f[1] + f[3] / 2 - ox, f[2] + f[4] / 2 - oy, f[1] + f[3] - 18 - ox
      exit
    }' "$tree_file"
}

# Sets x, y and tx to the element's spot.
find_spot() {
  local found
  found="$(spot "$@")"
  [[ -n "$found" ]] || die "$mode, $state: nothing is identified as $1"
  read -r x y tx <<<"$found"
}

# Captures the window now, twice: what blinks is in the same phase in one of
# the two. With the toolbar, it's the window's top.
shoot() {
  local rect="$strip"
  [[ "$state" == toolbar* && "$state" != toolbar-sidebar ]] && rect="$top"
  screencapture -x -R "$rect" "$dir/$state.1.png"
  sleep 0.6
  screencapture -x -R "$rect" "$dir/$state.2.png"
  probe tree | elements >"$dir/$state.tree"
}

# The tree's elements that have an identifier, a label, a title or a value,
# without the numbers each run makes up and the page's content: what VoiceOver and the
# runtime suite read.
elements() {
  awk '
    /^ *Path to element/ { exit }
    /MenuBar,/ { exit }
    /WebView,/ { match($0, /^ */); web = RLENGTH; next }
    web { match($0, /^ */); if (RLENGTH > web) next; web = 0 }
    /Application,/ { next }
    / (identifier|label|title|value|placeholderValue): / {
      sub(/, 0x[0-9a-f]+/, ""); sub(/ID\(id: [0-9]+\)/, "ID"); sub(/^ */, ""); print
    }'
}

away() { probe "hover $away_x $away_y" "sleep 0.8" >/dev/null; }

rest() { shoot; }
hover_at() { probe "hover $1 $2" "sleep 1.2" >/dev/null; shoot; away; }
hover() { find_spot "$@"; hover_at "$x" "$y"; }
# The trailing button of a row, which shows under the pointer.
hover_trailing() {
  find_spot "$@"
  [[ "$1" == clair.splitChip.* ]] && tx=$((tx + 4))
  probe "hover $x $y" "sleep 0.6" >/dev/null
  hover_at "$tx" "$y"
}
# A button that shows while the pointer is over the sidebar.
hover_in_sidebar() {
  find_spot clair.urlField
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  hover "$@"
  tree
}
hover_more() {
  find_spot clair.spaceHeader
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  hover clair.spaceMore
  tree
}
# Holds the button down on it, then lets go away from it, which does nothing.
# Not for a disabled button of the top row: the press would move the window.
press_at() {
  local shots="$out/press"
  rm -rf "$shots"
  probe "hover $1 $2" "sleep 0.8" >/dev/null
  "$bin/drag" "shots:$shots:$strip" "$((wx + $1))" "$((wy + $2))" "$((wx + $1))" "$((wy + $2))" \
    "$((wx + $1))" "$((wy + away_y))" "$((wx + away_x))" "$((wy + away_y))" >/dev/null
  set -- "$shots"/*.png
  cp "$1" "$dir/$state.1.png"
  cp "$2" "$dir/$state.2.png"
  away
}
press() { find_spot "$@"; press_at "$x" "$y"; }
press_trailing() {
  find_spot "$@"
  probe "hover $x $y" "sleep 0.6" >/dev/null
  press_at "$tx" "$y"
}
# The `$1`th Today tab, pressed where it is; the press selects it.
press_row() {
  local shots="$out/press"
  find_spot clair.tabRow "$1"
  rm -rf "$shots"
  probe "hover $x $y" "sleep 0.8" >/dev/null
  "$bin/drag" "shots:$shots:$strip" "$((wx + x))" "$((wy + y))" "$((wx + x))" "$((wy + y))" >/dev/null
  set -- "$shots"/*.png
  cp "$1" "$dir/$state.1.png"
  away
}
click_open() {
  find_spot "$@"
  probe "hover $x $y" "sleep 0.8" "click $x $y" "sleep 1" >/dev/null
  shoot
  probe "key escape" "sleep 0.5" >/dev/null
  away
}
menu_more() {
  find_spot clair.spaceHeader
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  click_open clair.spaceMore
  tree
}
controls() {
  find_spot clair.urlField
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  click_open clair.siteControls
  tree
}
inactive() {
  osascript -e 'tell application "Finder" to activate'
  sleep 1.2
  shoot
  probe activate "sleep 1" >/dev/null
}
inactive_hover() {
  find_spot clair.downloads
  osascript -e 'tell application "Finder" to activate'
  "$bin/mouse" move "$((wx + x))" "$((wy + y))"
  sleep 1.2
  shoot
  probe activate "sleep 1" >/dev/null
  away
}
toggles() {
  find_spot "$1"
  probe "click $x $y" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  shoot
  probe "click $x $y" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
}
folder_closed() { toggles clair.folderRow; }
collapsed() { toggles clair.spaceHeader; }
rename() {
  find_spot clair.tabRow 2
  probe "rclick $x $y" "sleep 0.8" "menu Rename…" "sleep 0.8" >/dev/null
  shoot
  probe "key escape" "sleep 0.5" >/dev/null
  away
}
command_bar() {
  find_spot clair.newTabRow
  probe "click $x $y" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  shoot
  probe "key escape" "sleep 0.8" >/dev/null
  away
}
space_work() {
  find_spot clair.space.2
  # A Space with no tabs opens the command bar.
  probe "click $x $y" "sleep 1" "key escape" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  shoot
  find_spot clair.space.1
  probe "click $x $y" "sleep 1" >/dev/null
  away
}

# Captures every state of one mode of one build.
capture() {
  local side="$1" app="$2" letter names args=(--app "$2")
  mode="$3"
  dir="$out/$side/$mode"
  tree_file="$out/$side.tree"
  case "$mode" in
    light) letter=L ;;
    dark) letter=D ;;
    narrow) letter=N; args+=(--width 180) ;;
  esac
  if [[ "$mode" == dark ]]; then set_dark true; else set_dark false; fi
  names="$(states | awk -v letter="$letter" -v only="$only" \
    'index($2, letter) && (only == "" || index(only, "," $1 ",")) { print $1 }')"
  [[ -n "$names" ]] || return 0
  echo "$side: $mode"
  rm -rf "$dir"
  mkdir -p "$dir"
  "$probe_dir/sidebar-state.sh" "${args[@]}" >"$out/$side-$mode.log" 2>&1 ||
    { tail -3 "$out/$side-$mode.log" >&2; die "the state wasn't reached; see $out/$side-$mode.log"; }
  place_window
  away
  tree
  local toolbar="" line words
  while read -r -u 3 line; do
    read -r -a words <<<"$line"
    state="${words[0]}"
    grep -qxF -- "$state" <<<"$names" || continue
    if [[ "$state" == toolbar* && -z "$toolbar" ]]; then
      toolbar=1
      probe "menu Show Toolbar" "sleep 1.5" "hover $away_x $away_y" "sleep 0.8" >/dev/null
      tree
    fi
    "${words[@]:2}"
  done 3< <(states)
}

# --- comparing ---------------------------------------------------------------------
differences=0 compared=0
# Compares one state's captures: the closest pair of the two builds' counts.
compare() {
  local name="$1" a b pair result="" best="" found=""
  compared=$((compared + 1))
  for pair in "1 1" "2 2" "1 2" "2 1"; do
    read -r a b <<<"$pair"
    [[ -f "$out/base/$name.$a.png" && -f "$out/head/$name.$b.png" ]] || continue
    if result="$("$bin/measure" diff "$out/base/$name.$a.png" "$out/head/$name.$b.png" "$tolerance")"; then
      found=1
      break
    fi
    # A result that counts pixels beats one that says the sizes differ.
    if [[ -z "$best" ]] || [[ "$result" != size* && ("$best" == size* || "${result%% *}" -lt "${best%% *}") ]]; then
      best="$result"
    fi
  done
  if [[ -z "$found" ]]; then
    differences=$((differences + 1))
    echo "$name: ${best:-no captures}"
  fi
  if [[ -f "$out/base/$name.tree" || -f "$out/head/$name.tree" ]] &&
    ! diff -U0 "$out/base/$name.tree" "$out/head/$name.tree" >"$out/tree.diff" 2>&1; then
    differences=$((differences + 1))
    echo "$name: the accessibility elements differ"
    sed -n '/^[-+][^-+]/p' "$out/tree.diff" | cut -c1-200 | head -12
  fi
}

IFS=, read -r -a mode_list <<<"$modes"
[[ -n "$keep_base" && -d "$out/base" ]] || base_app="$(build base "$base_ref")"
head_app="$(build head "$head_ref")"
for m in "${mode_list[@]}"; do
  [[ -n "$keep_base" && -d "$out/base/$m" ]] || capture base "${base_app:-$(build base "$base_ref")}" "$m"
  capture head "$head_app" "$m"
done
for m in "${mode_list[@]}"; do
  while read -r name; do
    [[ -z "$only" || "$only" == *",$name,"* ]] || continue
    [[ -f "$out/base/$m/$name.1.png" || -f "$out/head/$m/$name.1.png" ]] || continue
    compare "$m/$name"
  done < <(states | awk '{ print $1 }')
done
((compared > 0)) || die "nothing was compared"
echo "$compared captures compared, $differences differences"
((differences == 0))
