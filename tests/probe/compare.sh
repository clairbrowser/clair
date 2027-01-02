#!/bin/bash
# Compares two builds' windows: puts each in sidebar-state.sh's state,
# captures it in a list of states, and reports the pixels and the
# accessibility elements that differ (tests/probe/README.md).
#
#   compare.sh [--base <ref>] [--head <ref>] [--modes <mode>[,<mode>]...]
#              [--group <group>[,<group>]...] [--states <state>[,<state>]...]
#              [--keep-base] [--list]
#
# --base is the build to compare with (default: main). --head is the other
# (default: the checkout, with its uncommitted changes). The modes are light,
# dark and narrow (Light Mode with a sidebar narrow enough for the compact top
# row); all three by default. --group captures only the states of those
# groups, and --states only those states; given both, it captures each. --list
# prints every state with its group. --keep-base reuses the base's captures of
# an earlier run that finished their mode, in this script's format, and
# captures the base again for any other mode.
#
# Each difference is printed. Pixels are a report for a person to look
# through: where the window or a capture moved and how many pixels changed
# fail nothing. The exit status is 1 only when an accessibility element
# differs, in its identifier, label, title, value or role, or in its order
# among the others; their frames aren't compared. The captures are in
# build/probe/compare/<base|head>/<mode>/. It takes over the
# pointer and the keyboard: leave the Mac alone while it runs, and keep other
# windows from moving behind Clair's, as its sidebar shows them blurred. The
# dark mode switches the Mac to Dark Mode. Sound is muted meanwhile, and the
# appearance, the volume and Clair's preferences are put back.

set -euo pipefail
# shellcheck source=tests/probe/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

out="$work/compare"
# The captures' format. A mode's captures record it once finished, and
# --keep-base reuses only those in this one: before 2, the trees held frames
# and where a capture was taken; before 3, there were none of the states with
# nested folders; before 4, none of a pinned split's recording states or a
# pinned tab's away from its pinned URL; before 5, none of a closed folder's
# popover; before 6, none of the Space switcher under the pointer in a compact
# strip, with its tooltip or scrolling; before 7, none of rows selected
# together; before 8, `menu-new`, the system's menu, in place of
# `panel-menu-new`, the plus menu's popover; before 9, none of the media
# player's states; before 10, none of a window with no tab's page or toolbar,
# or of an incognito window's page; before 11, none of developer mode's; before
# 12, none of a blank window's.
capture_format=12
# How far apart two captures of the same thing may be in any of r, g and b.
tolerance=2

# --- the states --------------------------------------------------------------------
# One per line: the state's name, the modes it's captured in (L, D, N), and
# what it does, as functions below. A line [name] starts a group of states,
# which --group runs; a group may have several such lines, as footer's, whose
# states lie among the sidebar's. The pointer is away
# from the sidebar before and after each. The states with other favorites
# (with_favorites) or another of sidebar-state.sh's options (relaunched)
# relaunch Clair, and the state after them relaunches it as it was. The
# toolbar shows from its first state on, also after a relaunch. The rename is
# last: one leaves the sidebar without hover.
#
# What a state captures follows its name: the sidebar's strip, but for
#   top-…      the window's top, as the toolbar's states do, to show the page
#              headers and keep the tab rows' spinners out;
#   page-…     the page area: every page's card, a split's panes and a Peek;
#   panel-…    a child panel's own window, such as the tab switcher's;
#   popover-…  a popover's own window, such as the Site Control Center's;
#   bar-…      the command bar, with room for its shadow.
# Those of a window of their own, and the command bar, also record where they
# are from the browser window's corner, so a window that moves differs even if
# its pixels don't.
states() {
  cat <<'EOF'
[sidebar]
rest              LDN rest
hover-hide        LD  hover clair.hideSidebar
hover-back        LDN hover clair.back
hover-reload      LD  hover clair.reload
hover-copyURL     LDN hover_in_sidebar clair.copyURL
hover-controls    LDN hover_in_sidebar clair.siteControls
hover-topRowMenu  N   hover clair.topRowMenu
[footer]
hover-downloads   LD  hover clair.downloads
hover-new         LD  hover clair.footerNew
hover-space       LD  hover clair.space.2
hover-space-current LD hover clair.space.1
inactive-space    LD  inactive_hover clair.space.2
[sidebar]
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
hover-pinSplit    LDN hover clair.splitChip.0
hover-removePins  LD  hover_trailing clair.splitRow
hover-folderPin   LDN hover clair.pinRow 2
hover-newTab      LD  hover clair.newTabRow
hover-clear       LDN hover_clear
press-hide        LD  press clair.hideSidebar
press-reload      LD  press clair.reload
[footer]
press-downloads   LD  press clair.downloads
press-space       LD  press clair.space.2
[sidebar]
press-tab         LD  press_row clair.tabRow 4
sidebar-selection LDN selection
press-tabClose    LD  press_trailing clair.tabRow
press-speaker     LD  press clair.tabSpeaker
menu-tab          L   menu clair.tabRow
menu-pin          L   menu clair.pinRow
menu-folder       L   menu clair.folderRow
menu-split        L   menu clair.splitChip.1 2
menu-newTab       L   menu clair.newTabRow
[footer]
panel-menu-new    LD  plus_menu
[sidebar]
menu-more         LD  menu_more
menu-topRow       N   click_open clair.topRowMenu
controls          LD  controls
controls-press    LD  in_controls press clair.captureFullPage
inactive          LD  inactive
inactive-hover    LD  inactive_hover
folder-closed     LD  folder_closed
collapsed         LD  collapsed
command-bar       LD  command_bar
space-work        LD  space_work
muted             LD  toggles clair.tabSpeaker
pin-open          LD  with_pin 1 rest
pin-open-hover    LD  with_pin 1 hover clair.pinRow
pin-open-press    LD  with_pin 1 press_row clair.pinRow
pin-away          LDN with_pin 1 away_from_pin rest
pin-away-hover    LDN with_pin 1 away_from_pin hover clair.backToPinnedURL
pin-away-row-hover LDN with_pin 1 away_from_pin hover clair.pinRow
pin-away-behind   LDN with_pin 1 away_from_pin behind 1 rest
pin-away-behind-hover LDN with_pin 1 away_from_pin behind 1 hover clair.pinRow
pin-away-behind-back LDN with_pin 1 away_from_pin behind 1 hover clair.backToPinnedURL
folder-open-tab   LD  with_pin 2 folder_closed
folder-tab-hover  LD  with_pin 2 folder_closed_hover
panel-folder-popover LD folder_popover rest
panel-folder-popover-search LD folder_popover typed guide rest
nested-folders    LDN relaunched --nested-folders rest
nested-folders-closed LD relaunched --nested-folders with_pin 3 folder_closed
split-shown       LDN with_split rest
split-hover       LD  with_split hover clair.splitChip.1 2
split-press       LD  with_split press_row clair.splitChip.0 2
pinSplit-shown    LD  with_pin_split rest
pinSplit-hover    LDN with_pin_split hover clair.splitChip.0
press-newTab      LD  press clair.newTabRow
drop-line         LD  drop clair.tabRow 1 0 -16
drop-line-folder  LD  drop clair.folderRow 1 0 12
drop-band         LD  drop clair.folderRow 2 0 0
drop-header       LD  drop clair.spaceHeader 1 0 0
drop-split        LD  drop clair.tabRow 1 -60 0
drop-split-after  LD  drop clair.tabRow 1 60 0
drop-split-pin    LD  drop clair.pinRow 2 60 0
[footer]
drag-space        LD  drag_over clair.space.1 1 clair.space.2 1 0 0
[sidebar]
menu-favorite     L   menu clair.favoriteTile
favorite-shown    LD  with_favorite 2 rest
favorite-hover    LD  with_favorite 2 hover clair.favoriteTile 2
favorite-peek     LD  with_favorite 2 with_favorite_peek rest
drop-favorites    LD  drop clair.favoriteTile 1 0 0
drop-favorites-end LD drop clair.favoriteTile 2 30 0
drag-favorite     LD  drag_over clair.favoriteTile 1 clair.tabRow 1 0 0
drag-favorite-grid LD drag_over clair.favoriteTile 1 clair.favoriteTile 2 20 0
hover-chevron     LD  in_header hover clair.pinnedChevron
press-chevron     LD  in_header press clair.pinnedChevron
press-header      LD  press clair.spaceHeader
menu-header       L   menu clair.spaceHeader
collapsed-hover   LD  collapsed_hover
inactive-header   LD  inactive_hover clair.spaceHeader
space-work-hover  LDN in_work hover clair.spaceHeader
new-space         LDN new_space rest
new-space-filled  LDN new_space typed Elsewhere rest
new-space-hover   LD  new_space typed Elsewhere hover clair.createSpace
new-space-inactive LD new_space inactive
press-create      LD  new_space typed Elsewhere press clair.createSpace
press-cancel      LD  new_space press clair.cancelNewSpace
menu-profile      L   new_space click_open clair.profilePopup
peek              LD  with_peek rest
peek-hover        LD  with_peek hover clair.tabRow 4
incognito         LD  incognito rest
incognito-hover   LD  incognito hover clair.tabRow
page-incognito    LD  incognito rest
blank             LDN blank rest
blank-hover       LDN blank hover clair.tabRow
menu-blank        L   blank menu clair.blankWindowHeader
guest             LDN relaunched --guest rest
guest-hover       LD  relaunched --guest hover clair.tabRow
guest-new         LD  relaunched --guest hover clair.footerNew
new-window        LDN new_window rest
new-window-hover  LD  new_window hover clair.newTabRow
page-no-tab       LD  new_window rest
history-back      LDN in_new_tab counter.html?first loaded counter.html?second rest
hover-back-on     LD  in_new_tab counter.html?first loaded counter.html?second hover clair.back
press-back        LD  in_new_tab counter.html?first loaded counter.html?second press clair.back
menu-back         L   in_new_tab counter.html?first loaded counter.html?second menu clair.back
history-forward   LDN in_new_tab counter.html?first loaded counter.html?second go_back rest
top-loading       LDN in_new_tab counter.html?first loading rest
top-loading-hover LD  in_new_tab counter.html?first loading hover clair.reload
top-loading-menu  N   in_new_tab counter.html?first loading click_open clair.topRowMenu
insecure          LDN relaunched --insecure-host in_new_tab http://insecure.test:8765/colour.html rest
insecure-hover    LD  relaunched --insecure-host in_new_tab http://insecure.test:8765/colour.html hover clair.notSecure
insecure-buttons  LD  relaunched --insecure-host in_new_tab http://insecure.test:8765/colour.html hover_in_sidebar clair.copyURL
[toolbar]
developer         LDN developer_mode rest
top-split         LDN with_split rest
top-split-pane    LD  with_split hover clair.paneToolbar.1
top-split-reload  LD  with_split hover clair.reload
[sidebar]
extensions        LDN relaunched --extensions rest
extensions-hover  LD  relaunched --extensions hover clair.extensionAction 2
extensions-press  LD  relaunched --extensions press clair.extensionAction
extensions-inactive LD relaunched --extensions inactive
menu-extension    L   relaunched --extensions menu clair.extensionAction
favorites-1       LD  with_favorites 1 rest
favorites-4       LDN with_favorites 4 rest
favorites-5       LDN with_favorites 5 rest
favorites-5-hover LD  with_favorites 5 hover clair.favoriteSplitTile
drop-favorites-5  LD  with_favorites 5 drop clair.favoriteTile 4 30 0
favorites-split   LD  with_favorites 5 with_favorite_split rest
favorites-9       LDN with_favorites 9 rest
drop-favorites-9  LD  with_favorites 9 drop clair.favoriteTile 8 30 0
favorites-box     LDN with_favorites 0 rest
favorites-box-hover LD with_favorites 0 hover clair.favoritesHintDismiss
drop-box          LD  with_favorites 0 drop clair.favoritesHint 1 0 0
favorites-none    LD  with_favorites none rest
drop-zone         LD  with_favorites none drop_zone -22 -22
drop-zone-above   LD  with_favorites none drop_zone -22 -33
[footer]
spaces-1          LDN relaunched --spaces,1 rest
spaces-3          LDN relaunched --spaces,3 rest
spaces-3-hover    LD  relaunched --spaces,3 hover clair.space.3
spaces-9          LDN relaunched --spaces,9 rest
spaces-9-new      LD  relaunched --spaces,9 new_space rest
spaces-9-hover    LDN relaunched --spaces,9 hover clair.space.4
spaces-9-hover-icon LD relaunched --spaces,9 hover clair.space.2
panel-tooltip-space LD relaunched --spaces,9 space_tooltip clair.space.2
spaces-20         LDN relaunched --spaces,20 rest
spaces-20-end     LDN relaunched --spaces,20 scrolled_across clair.space.2 -400
downloading       LDN relaunched --download,running rest
downloading-hover LD  relaunched --download,running hover clair.downloads
downloading-press LD  relaunched --download,running press clair.downloads
downloading-inactive LD relaunched --download,running inactive
downloaded        LDN relaunched --download,done rest
downloaded-hover  LD  relaunched --download,done hover clair.downloads
downloaded-inactive LD relaunched --download,done inactive
downloaded-row    LD  relaunched --download,done hover_in_downloads clair.downloadRow
download-failed   LD  relaunched --download,failed hover clair.downloads
overflow          LDN relaunched --many-tabs rest
[sidebar]
banner-complete   LDN relaunched --update,complete rest
banner-close      LD  relaunched --update,complete hover clair.updateComplete.close
banner-whatsnew   LD  relaunched --update,complete hover clair.updateComplete.whatsNew
press-whatsnew    LD  relaunched --update,complete press clair.updateComplete.whatsNew
press-close       LD  relaunched --update,complete press clair.updateComplete.close
banner-inactive   LD  relaunched --update,complete inactive
banner-whatsnew-inactive LD relaunched --update,complete inactive_hover clair.updateComplete.whatsNew
banner-overflow   LDN relaunched --update,complete,--many-tabs rest
banner-waiting    LDN relaunched --update,waiting rest
banner-open       LDN relaunched --update,waiting hover clair.updateBanner
press-restart     LD  relaunched --update,waiting in_banner press clair.updateBanner.restart
banner-waiting-inactive LD relaunched --update,waiting inactive
banner-open-inactive LD relaunched --update,waiting inactive_hover clair.updateBanner
[overlays]
page-toast-link   LD  toast_link
page-status       LD  in_new_tab colour.html link_status
page-copied       LD  notice_key c cmd,shift
page-zoom         LD  zoom_notice
page-moved        LD  moved_notice
page-cursor       LD  in_new_tab pointer-lock.html cursor_notice
page-fullscreen   LD  in_new_tab fullscreen.html fullscreen_notice
page-crashed      LD  in_new_tab chrome://crash rest
page-drag-card    LD  drag_to_page clair.favoriteTile 1
panel-tooltip     LD  hover clair.downloads
panel-tooltip-key LD  hover clair.hideSidebar
panel-tooltip-two LD  hover_long clair.tabRow 4
page-infobar      LD  relaunched --automation rest
[foundations]
page-toast        LD  with_split key_shot = ctrl,shift
panel-switcher    LD  switcher
popover-controls  LD  in_controls rest
[switcher-peek]
panel-switcher-two LD incognito with_tabs 2 switcher
panel-switcher-five LD recent_five switcher
panel-switcher-nine LD incognito with_tabs 9 switcher
panel-switcher-selected LD recent_five switcher 3
panel-switcher-nopreview LD incognito with_crashed_tab switcher
page-peek         LD  with_peek rest
page-peek-close   LD  with_peek hover clair.peekClose
page-peek-expand  LD  with_peek hover clair.peekExpand
page-peek-split   LD  with_peek hover clair.peekSplit
page-peek-confirm LD  with_peek_on field confirm
page-peek-beside  LD  full_screen with_peek rest
page-peek-beside-hover LD full_screen with_peek hover clair.peekExpand
page-peek-beside-confirm LD full_screen with_peek_on field confirm
page-peek-in-split LD with_split with_peek_in_pane rest
page-peek-in-split-hover LD with_split with_peek_in_pane hover clair.peekClose
[popovers]
popover-controls-none LD in_controls rest
popover-controls-three LD relaunched --extensions,--more-extensions,1 in_controls rest
popover-controls-hover LD relaunched --extensions,--more-extensions,1 in_controls hover clair.siteControlsExtension 3
popover-controls-pinned LD relaunched --extensions,--more-extensions,1 in_controls hover clair.siteControlsExtension 1
popover-controls-badge LD relaunched --extensions,--more-extensions,1 in_controls hover pin.fill 1
popover-controls-menu L relaunched --extensions,--more-extensions,1 in_controls click_open clair.siteControlsMore
popover-controls-nine LD relaunched --extensions,--more-extensions,7 in_controls rest
popover-controls-many LD relaunched --extensions,--more-extensions,31 in_controls rest
popover-controls-internal LD in_new_tab chrome://version in_controls rest
[toolbar]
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
toolbar-history   LD  in_new_tab counter.html?first loaded counter.html?second rest
toolbar-loading   LD  in_new_tab counter.html?first loading rest
toolbar-insecure  LD  relaunched --insecure-host in_new_tab http://insecure.test:8765/colour.html rest
toolbar-no-tab    LD  new_window rest
toolbar-split-shown LD with_split rest
toolbar-split-reload LD with_split hover clair.reload
toolbar-split-menu L  with_split click_open clair.splitButton
toolbar-developer LD  developer_mode rest
toolbar-developer-hidden LD developer_mode sidebar_hidden rest
toolbar-developer-split LD with_split developer_mode rest
toolbar-host      LD  hover clair.urlField
toolbar-menu      L   menu_beside clair.reload 40
toolbar-host-menu L   menu clair.urlField
popover-toolbar-controls LD click_open clair.siteControls
page-toolbar-peek LD  with_link_peek rest
toolbar-narrow    LD  window_width 640 rest
toolbar-narrowest LD  window_width 500 rest
toolbar-narrow-split LD window_width 720 with_split rest
toolbar-narrow-split-hover LD window_width 720 with_split hover clair.pane.0
toolbar-truncated-split LD window_width 860 with_split rest
toolbar-extensions LD relaunched --extensions rest
toolbar-extensions-hover LD relaunched --extensions hover clair.extensionAction 2
toolbar-narrow-extensions LD relaunched --extensions window_width 600 rest
page-toolbar-peek-extensions LD relaunched --extensions with_link_peek rest
[recording]
recording-row     LD  relaunched --camera,--favorites,3 in_new_tab camera.html rest
recording-row-inactive LD relaunched --camera,--favorites,3 in_background_tab camera.html rest
recording-row-speaker LD relaunched --camera,--favorites,3 in_background_tab camera.html?tone rest
recording-pin     LD  relaunched --camera,--favorites,3 with_pin 1 recording camera.html rest
recording-split   LD  relaunched --camera,--favorites,3 with_split recording camera.html rest
recording-pinSplit LDN relaunched --camera with_pin_split recording camera.html rest
recording-pinSplit-hover LDN relaunched --camera with_pin_split recording camera.html hover clair.splitChip.0
recording-favorite LD relaunched --camera,--favorites,3 with_favorite 1 recording camera.html rest
recording-favorite-split LD relaunched --camera,--favorites,3 with_favorite_split recording camera.html rest
panel-switcher-recording LD relaunched --camera,--favorites,3 recent_five in_background_tab camera.html switcher
panel-switcher-recording-shown LD relaunched --camera,--favorites,3 recent_five in_new_tab camera.html switcher
panel-switcher-recording-split LD relaunched --camera,--favorites,3 recent_five with_split recording camera.html switcher
[media]
media-rest        LDN in_background_tab media.html?name=one with_card rest
media-hover       LDN in_background_tab media.html?name=one with_card hover clair.mediaPlayer
media-press       LD  in_background_tab media.html?name=one with_card press clair.mediaPlayer.playPause
media-paused      LD  in_background_tab media.html?name=one with_card clicked clair.mediaPlayer.playPause rest
media-muted       LD  in_background_tab media.html?name=one with_card clicked clair.mediaPlayer.mute rest
media-tracks      LD  in_background_tab media.html?tracks=prev,next with_card hover clair.mediaPlayer.next
media-two         LDN in_background_tab media.html?name=one in_background_tab media.html?kind=video with_card rest
media-two-fanned  LDN in_background_tab media.html?name=one in_background_tab media.html?kind=video with_card hover clair.mediaPlayer
media-overflow    LDN relaunched --many-tabs in_background_tab media.html?name=one with_card rest
media-two-overflow LDN relaunched --many-tabs in_background_tab media.html?name=one in_background_tab media.html?kind=video with_card rest
media-two-fanned-overflow LDN relaunched --many-tabs in_background_tab media.html?name=one in_background_tab media.html?kind=video with_card hover clair.mediaPlayer
media-pill        LDN relaunched --update,waiting in_background_tab media.html?name=one with_card rest
media-pill-open   LDN relaunched --update,waiting in_background_tab media.html?name=one with_card hover clair.updateBanner
media-pill-overflow LDN relaunched --update,waiting,--many-tabs in_background_tab media.html?name=one with_card rest
media-pill-open-overflow LDN relaunched --update,waiting,--many-tabs in_background_tab media.html?name=one with_card hover clair.updateBanner
media-notes       LDN relaunched --music-host in_background_tab http://music.apple.com:8765/media.html with_card rest
media-favorite-notes LDN relaunched --music-host,--favorites,3 with_favorite 1 on_page http://music.apple.com:8765/media.html rest
[popovers]
popover-toolbar-controls-three LD relaunched --extensions,--more-extensions,1 in_controls rest
popover-toolbar-controls-hover LD relaunched --extensions,--more-extensions,1 in_controls hover clair.siteControlsExtension 3
popover-toolbar-controls-menu L relaunched --extensions,--more-extensions,1 in_controls click_open clair.siteControlsMore
[command-bar-find]
bar-none          LD  incognito bar_typed -
bar-one           LD  incognito with_tabs 2 bar_typed -
bar-five          LD  incognito with_tabs 6 bar_typed -
bar-selected      LD  incognito with_tabs 6 bar_typed - down
bar-hover         LD  bar_typed one hover_row 2
bar-hint          LD  bar_typed duckduckgo.com
bar-keyword       LD  bar_typed duckduckgo.com keyword clair
page-find-empty   LD  in_new_tab find.html find_typed -
page-find-count   LD  in_new_tab find.html find_typed needle
page-find-none    LD  in_new_tab find.html find_typed zzzz
page-find-hover   LD  in_new_tab find.html find_hovered needl xmark
page-find-split   LD  with_split find_typed Counter
[sidebar]
header-rename     LDN header_edit rest
header-typed      LD  header_edit typed Elsewhere rest
header-empty      L   header_edit emptied rest
header-long       LD  header_long
rename-pin        LD  rename clair.pinRow 3
rename-folder     LD  rename clair.folderRow
rename-split      LD  rename clair.splitChip.0 2
rename-double     LD  rename_double clair.tabRow
rename            LD  rename clair.tabRow 2
EOF
}

# The states' lines, without the groups' lines.
state_lines() { states | grep -v '^\['; }
# Each state's name and group, one per line.
state_groups() {
  states | awk '/^\[/ { group = substr($1, 2, length($1) - 2); next } { print $1, group }'
}

# --- arguments ---------------------------------------------------------------------
arguments=("$@")
base_ref=main head_ref="" modes=light,dark,narrow only="" groups="" keep_base=""
while (($# > 0)); do
  case "$1" in
    --base) base_ref="${2-}"; shift 2 || die "--base needs a ref" ;;
    --head) head_ref="${2-}"; shift 2 || die "--head needs a ref" ;;
    --modes) modes="${2-}"; shift 2 || die "--modes needs light, dark or narrow" ;;
    --group)
      groups="${2-}"
      [[ -n "$groups" ]] || die "--group needs names"
      shift 2 ;;
    --states) only=",${2-},"; shift 2 || die "--states needs names" ;;
    --keep-base) keep_base=1; shift ;;
    --list) state_groups | awk '{ printf "%-26s %s\n", $1, $2 }'; exit 0 ;;
    *) sed -n '/^#   compare.sh/,/^#  *\[--keep-base/p' "${BASH_SOURCE[0]}" | sed 's/^# *//' >&2; exit 2 ;;
  esac
done
[[ "$modes" =~ ^(light|dark|narrow)(,(light|dark|narrow))*$ ]] || die "--modes takes light, dark and narrow"
if [[ -n "$only" ]]; then
  IFS=, read -r -a names <<<"${only:1:${#only}-2}"
  for name in "${names[@]}"; do
    grep -qxF -- "$name" <<<"$(state_lines | awk '{ print $1 }')" || die "no state named $name; see --list"
  done
fi
if [[ -n "$groups" ]]; then
  IFS=, read -r -a group_names <<<"$groups"
  for group in "${group_names[@]}"; do
    members="$(state_groups | awk -v group="$group" '$2 == group { print $1 }')"
    [[ -n "$members" ]] || die "no group named $group; see --list"
    only="${only:-,}$(tr '\n' , <<<"$members")"
  done
fi

mkdir -p "$out"
# One script at a time changes Clair's preferences: a second would save the
# first's test settings as the owner's (lib.sh).
hold_preferences ${arguments[@]+"${arguments[@]}"}
build_tools

# --- preferences and sound ---------------------------------------------------------
save_preferences
dark="$(osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode')"
set_dark() {
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1"
}
muted="$(osascript -e 'output muted of (get volume settings)')"
put_back() {
  # The switcher's keys go to the test copy, which stays until they're done:
  # its last are Esc and Ctrl's release.
  [[ -z "${keys_pid-}" ]] || wait "$keys_pid" || true
  "$probe_dir/probe.sh" stop || true
  quit_test_clair
  "$probe_dir/serve.sh" stop || true
  put_back_preferences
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

# The window's corner and size on the screen, the sidebar's strip with room
# for what reaches over the page (tooltips, menus, the Site Control Center),
# and the window's top inside the page's card, with the toolbar. The window's
# edges around the card stay out: what's behind the window shows through
# them.
place_window() {
  local frame
  frame="$(probe frame)"
  read -r wx wy ww wh <<<"$(tr -d '(),' <<<"$frame" | awk '{ printf "%d %d %d %d", $1, $2, $3, $4 }')"
  strip="$wx,$wy,520,$wh"
  top="$wx,$((wy + 12)),$((ww - 16)),160"
  # Past the window's trailing edge, where a drag drops nothing.
  outside_x=$((wx + ww + 60))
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

# The page area on the screen, "x,y,w,h": every page's card, a split's
# panes and a Peek.
page_rect() {
  probe tree | awk '
    /identifier: .clair\.(card|pane\.[0-9]+|peek)., / && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      if (f[3] == 0 || f[4] == 0) next
      if (!n++) { left = f[1]; top = f[2]; right = f[1] + f[3]; bottom = f[2] + f[4]; next }
      if (f[1] < left) left = f[1]
      if (f[2] < top) top = f[2]
      if (f[1] + f[3] > right) right = f[1] + f[3]
      if (f[2] + f[4] > bottom) bottom = f[2] + f[4]
    }
    END { if (n) printf "%d,%d,%d,%d\n", left, top, right - left, bottom - top }'
}

# The frontmost window of the test copy on the screen other than the browser
# windows, such as a child panel or a popover, "x,y,w,h". Another browser
# window, as the one an incognito window opened over, has the same size, and
# may be listed before a child panel of the one in front.
own_window_rect() {
  local pid
  pid="$(pgrep -f "^$(test_clair)/Contents/MacOS/Clair( |$)" | head -1 || true)"
  [[ -n "$pid" ]] || return 0
  "$bin/windows" "$pid" | awk -v size="$ww,$wh" '
    $3 == "on" { split($2, f, ","); if (f[3] "," f[4] != size) { print $2; exit } }'
}

# The popover that shows, as its window is on the screen, "x,y,w,h", or
# else the frontmost window of the test copy that isn't a browser window.
# With `menu`, it reaches over the menu open from the popover too, which is
# in a window of its own: the menu's items, the only ones the tree gives a
# size, and the menu around them.
popover_rect() {
  local rect
  rect="$(probe tree | awk -v menu="${1-}" '
    function add(x, y, w, h) {
      if (!n++) { left = x; top = y; right = x + w; bottom = y + h; return }
      if (x < left) left = x
      if (y < top) top = y
      if (x + w > right) right = x + w
      if (y + h > bottom) bottom = y + h
    }
    (/ Popover, / && !popover++) || (menu != "" && / (Menu|MenuItem), /) {
      if (!match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/)) next
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      if (f[3] > 0 && f[4] > 0) add(f[1], f[2], f[3], f[4])
    }
    END { if (n) printf "%d,%d,%d,%d\n", left, top, right - left, bottom - top }')"
  [[ -n "$rect" ]] || rect="$(own_window_rect)"
  echo "$rect"
}

# The command bar on the screen, "x,y,w,h", with room for its shadow, which
# reaches 30 pt and falls 12 pt down.
bar_rect() {
  probe tree | awk '
    /identifier: .clair\.commandBar., / && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      printf "%d,%d,%d,%d\n", f[1] - 40, f[2] - 32, f[3] + 80, f[4] + 84
      exit
    }'
}

# Captures the window now, twice: what blinks is in the same phase in one of
# the two. With the toolbar, it's the window's top; a state's name can ask for
# another part (states).
shoot() {
  local rect="$strip" x y w h
  [[ ("$state" == toolbar* && "$state" != toolbar-sidebar) || "$state" == top-* ]] && rect="$top"
  case "$state" in
    page-*) rect="$(page_rect)" ;;
    panel-*) rect="$(own_window_rect)" ;;
    # The popover and the menu open from it.
    popover-*-menu) rect="$(popover_rect menu)" ;;
    # The popover's own window, not a tooltip's in front of it.
    popover-*) rect="$(popover_rect)" ;;
    bar-*) rect="$(bar_rect)" ;;
  esac
  # A surface the change adds, such as a new panel, isn't in the base: a
  # state that says so with `absent_ok=1 shoot` is reported as new (compare).
  # Any other state that captures nothing fails.
  if [[ -z "$rect" && "$side" == base && -n "${absent_ok-}" ]]; then
    touch "$dir/$state.absent"
    return 0
  fi
  [[ -n "$rect" ]] || die "$mode, $state: nothing to capture"
  screencapture -x -R "$rect" "$dir/$state.1.png"
  # The tree is read as the second capture waits, not after it: what shows
  # for a moment, as a notice, is still there (reading it takes a second or
  # two).
  probe tree | elements >"$dir/$state.tree" &
  local reading=$!
  sleep 0.6
  screencapture -x -R "$rect" "$dir/$state.2.png"
  wait "$reading" || die "$mode, $state: couldn't read the tree"
  if [[ "$state" == page-* || "$state" == panel-* || "$state" == popover-* || "$state" == bar-* ]]; then
    IFS=, read -r x y w h <<<"$rect"
    echo "captured: {{$((x - wx)), $((y - wy))}, {$w, $h}} from the browser window's corner" >"$dir/$state.where"
  fi
}

# The tree's elements that have an identifier, a label, a title or a value,
# with their roles and in their order, without their frames, the numbers each
# run makes up and the page's content: what VoiceOver and the runtime suite
# read. Where an element is may change.
elements() {
  awk '
    /^ *Path to element/ { exit }
    /MenuBar,/ { exit }
    /WebView,/ { match($0, /^ */); web = RLENGTH; next }
    web { match($0, /^ */); if (RLENGTH > web) next; web = 0 }
    /Application,/ { next }
    / (identifier|label|title|value|placeholderValue): / {
      sub(/, 0x[0-9a-f]+/, ""); sub(/ID\(id: [0-9]+\)/, "ID"); sub(/^ */, "")
      sub(/[0-9]+ (second|minute)s? ago/, "a while ago")
      sub(/, \{\{[-0-9.]+, [-0-9.]+\}, \{[-0-9.]+, [-0-9.]+\}\}/, ""); print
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
# In the downloads list, which shows while the pointer is on its button or on it. A
# base from before it did opens a popover instead, with a click.
hover_in_downloads() {
  find_spot clair.downloads
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  if [[ "$side" == base && -z "$(spot "$1")" ]]; then
    probe "click $x $y" "sleep 1" tree >"$tree_file"
    hover "$@"
    probe "key escape" "sleep 0.5" >/dev/null
  else
    hover "$@"
  fi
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
# A row that's shown already, pressed and released where it is.
press_row() {
  local shots="$out/press"
  find_spot "$@"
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
# The footer's plus menu, Clair's own popover, opened with a click. A base from
# before it opens the system's menu, which isn't a panel: the state is new
# there.
plus_menu() {
  find_spot clair.footerNew
  probe "hover $x $y" "sleep 0.8" "click $x $y" "sleep 1" >/dev/null
  if [[ -n "$(own_window_rect)" ]]; then shoot; else absent_ok=1 shoot; fi
  probe "key escape" "sleep 0.5" >/dev/null
  away
}
# Presses the key `$1` with the modifiers `$2` and captures at once what
# shows only for a moment, such as a notice, then waits for it to go.
key_shot() {
  probe "key $1 ${2-}" "sleep 0.5" >/dev/null
  shoot
  sleep 5
}
# The popup in the page's corner: presses the key `$1` with the modifiers `$2`,
# captures the popup once its spring has settled, and waits for it to go, 5 s
# after it came, so that the next one springs in rather than replacing it.
notice_key() {
  probe "key $1 ${2-}" "sleep 1" >/dev/null
  shoot
  sleep 5
}
# The zoom level's popup, then the page's own size again.
zoom_notice() {
  probe "key = cmd" "sleep 1" >/dev/null
  shoot
  probe "key 0 cmd" "sleep 5.5" >/dev/null
}
# "Tab was moved to Work": a new tab, not the one shown, moved to the Space
# Work. The tab shown would take the window along. Then the moved tab is
# closed there.
moved_notice() {
  probe "key t cmd" "sleep 1" "type localhost:8765/counter.html?moved" "key return" "sleep 2" >/dev/null
  away
  tree
  # The new tab is listed first, so the last one is fifth.
  find_spot clair.tabRow 5
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
  find_spot clair.tabRow 1
  probe "rclick $x $y" "sleep 0.8" "menu Move to" "sleep 0.8" "menu 💼 Work" "sleep 0.2" \
    "hover $away_x $away_y" "sleep 0.8" >/dev/null
  shoot
  tree
  find_spot clair.space.2
  probe "click $x $y" "sleep 1.5" "key w cmd" "sleep 1.5" "key escape" "sleep 0.8" >/dev/null
  tree
  find_spot clair.space.1
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
  show_last_tab
  sleep 3
}
# The hidden pointer's popup, on pointer-lock.html: a click hides the
# pointer, and Esc shows it again.
cursor_notice() {
  probe "click $away_x $away_y" "sleep 1" "hover $away_x $away_y" >/dev/null
  shoot
  probe "key escape" "sleep 5" >/dev/null
}
# The full-screen popup, on fullscreen.html: a click puts the page in full
# screen, which takes the window there, and a second click takes it back.
fullscreen_notice() {
  probe "click $away_x $away_y" "sleep 2.5" >/dev/null
  shoot
  probe "click $away_x $away_y" "sleep 3" >/dev/null
  place_window
  away
  tree
  sleep 2
}
# The confirmation in the page's corner: Copy Link in the menu of the tab shown.
toast_link() {
  find_spot clair.tabRow 4
  probe "rclick $x $y" "sleep 0.8" "menu Copy Link" "hover $away_x $away_y" "sleep 0.5" >/dev/null
  shoot
  sleep 5
}
# The link's address in the capsule at the page's bottom-leading corner, on
# colour.html: the pointer rests on its first link.
link_status() {
  probe "hover 490 330" "sleep 0.3" "hover 496 332" "sleep 1.2" >/dev/null
  shoot
  away
  sleep 1
}
# A Space switcher item's tooltip, above the item, which the base may not
# have.
space_tooltip() {
  find_spot "$@"
  probe "hover $x $y" "sleep 1.2" >/dev/null
  absent_ok=1 shoot
  away
}
# Scrolls sideways by `$2` points over the element with the identifier `$1`,
# as the Space switcher with more Spaces than fit, captures it at rest there,
# and scrolls back. With real wheel events (tools/mouse.swift): the probe's
# scroll doesn't reach the switcher.
scrolled_across() {
  find_spot "$1"
  "$bin/mouse" scroll "$((wx + x))" "$((wy + y))" "$2" 0
  sleep 1
  away
  shoot
  "$bin/mouse" scroll "$((wx + x))" "$((wy + y))" "$((-$2))" 0
  sleep 1
  away
}
# A tooltip that waits 2 s, as a row's title's.
hover_long() {
  find_spot "$@"
  probe "hover $x $y" "sleep 2.6" >/dev/null
  shoot
  away
}
# The drag of the `$2`th element with the identifier `$1` over the page's
# trailing half, where it shows as a card and the page slides aside, captured
# there. It lets go where it began, which drops nothing.
drag_to_page() {
  local shots="$out/press" rect px py
  find_spot "$1" "$2"
  rect="$(page_rect)"
  IFS=, read -r px py _ _ <<<"$rect"
  px=$((px - wx + 650)) py=$((py - wy + 450))
  # The window at rest: the card isn't in the tree, and the tile settles
  # back for a while after the drag.
  probe tree | elements >"$dir/$state.tree"
  echo "captured: $rect" >"$dir/$state.where"
  rm -rf "$shots"
  probe "hover $x $y" "sleep 0.5" >/dev/null
  # The page slides aside over 0.2 s, so the pointer waits there a few times.
  "$bin/drag" "shots:$shots:$rect" "$((wx + x))" "$((wy + y))" "$((wx + px))" "$((wy + py))" \
    "$((wx + px))" "$((wy + py))" "$((wx + px))" "$((wy + py))" "$((wx + x))" "$((wy + y))" >/dev/null
  set -- "$shots"/*.png
  cp "$2" "$dir/$state.1.png"
  cp "$3" "$dir/$state.2.png"
  probe "sleep 1.5" >/dev/null
  away
  tree
}
# Holds Ctrl and presses Tab, `$1` times or once, which shows the tab
# switcher's panel with that card selected, captures it, and cancels it with
# Esc, still holding Ctrl, so the tab shown stays.
switcher() {
  local keys=(ctrldown tab) n
  for ((n = 1; n < ${1:-1}; n++)); do keys+=(sleep:0.2 tab); done
  probe activate "sleep 0.8" >/dev/null
  "$bin/keys" "${keys[@]}" sleep:6 esc ctrlup >/dev/null &
  keys_pid=$!
  sleep 1.5
  shoot
  wait "$keys_pid"
  keys_pid=""
  probe "sleep 0.8" >/dev/null
  away
}
# The menu a right-click opens.
# Two Today tabs selected with the active one, by Cmd+click. A click on the
# active tab's row, the fourth, ends the selection. A build from before it
# takes each Cmd+click as a click, which the last click puts right too.
selection() {
  find_spot clair.tabRow 1
  probe "click $x $y cmd" "sleep 0.4" >/dev/null
  find_spot clair.tabRow 2
  probe "click $x $y cmd" "sleep 0.4" >/dev/null
  away
  shoot
  find_spot clair.tabRow 4
  probe "click $x $y" "sleep 0.6" >/dev/null
  away
}
menu() {
  find_spot "$@"
  probe "hover $x $y" "sleep 0.8" "rclick $x $y" "sleep 1" >/dev/null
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
# Opens the Site Control Center from the toolbar's button, or from the URL
# field's, which shows while the pointer is over the sidebar, runs the rest of
# the line, and closes it with Esc.
in_controls() {
  tree
  if [[ -z "$(spot clair.siteControls)" ]]; then
    find_spot clair.urlField
    probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  fi
  find_spot clair.siteControls
  probe "hover $x $y" "sleep 0.8" "click $x $y" "sleep 1" tree >"$tree_file"
  "$@"
  probe "key escape" "sleep 0.8" >/dev/null
  away
  tree
}
inactive() {
  osascript -e 'tell application "Finder" to activate'
  sleep 1.2
  shoot
  probe activate "sleep 1" >/dev/null
}
inactive_hover() {
  find_spot "${1:-clair.downloads}"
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
  find_spot "$@"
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
  # A Space with no tabs opens with none, and the command bar.
  probe "click $x $y" "sleep 1" "key escape" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  shoot
  find_spot clair.space.1
  probe "click $x $y" "sleep 1" >/dev/null
  away
}

# Runs the rest of the line with the pointer over the update banner's pill,
# which opens its card.
in_banner() {
  find_spot clair.updateBanner
  probe "hover $x $y" "sleep 1" tree >"$tree_file"
  "$@"
  tree
}

# Runs the rest of the line with the pointer over the Space header, which
# shows its chevron and More button.
in_header() {
  find_spot clair.spaceHeader
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  "$@"
  tree
}
collapsed_hover() {
  find_spot clair.spaceHeader
  probe "click $x $y" "sleep 0.8" >/dev/null
  hover_at "$x" "$y"
  probe "click $x $y" "sleep 0.8" >/dev/null
  away
}
# Runs the rest of the line in the Space Work, which has an icon and no
# pinned tabs.
in_work() {
  find_spot clair.space.2
  probe "click $x $y" "sleep 1" "key escape" "sleep 0.8" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  tree
  "$@"
  find_spot clair.space.1
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
}
# Runs the rest of the line with the New Space form open, then closes it.
new_space() {
  probe "menu New Space…" "sleep 1.2" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 0.8" >/dev/null
  tree
  if grep -q clair.cancelNewSpace "$tree_file"; then
    find_spot clair.cancelNewSpace
    probe "click $x $y" "sleep 0.8" >/dev/null
  fi
  away
  tree
}
# Types the word `$1` into the field that has the keyboard, and runs the rest
# of the line.
typed() {
  probe "type $1" "sleep 0.5" >/dev/null
  "${@:2}"
}
# Empties the field that has the keyboard, and runs the rest of the line.
emptied() {
  probe "key a cmd" "key delete" "sleep 0.5" >/dev/null
  "$@"
}
# Runs the rest of the line while the Space's name is a field, then cancels.
header_edit() {
  find_spot clair.spaceHeader
  probe "rclick $x $y" "sleep 0.8" "menu Rename Space…" "sleep 1" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 0.5" >/dev/null
  away
  tree
}
# A name too long for the header, then the name it had.
header_long() {
  find_spot clair.spaceHeader
  probe "rclick $x $y" "sleep 0.8" "menu Rename Space…" "sleep 1" "type A name long enough to truncate" \
    "key return" "sleep 0.8" >/dev/null
  away
  tree
  shoot
  probe "rclick $x $y" "sleep 0.8" "menu Rename Space…" "sleep 1" "type Home" "key return" "sleep 0.8" >/dev/null
  away
  tree
}

# Clear, which shows while the pointer is over the sidebar.
hover_clear() {
  find_spot clair.newTabRow
  probe "hover $x $y" "sleep 0.8" tree >"$tree_file"
  hover clair.clearToday
  tree
}
# Closes "Docs", rests on its row until its popover shows, runs the rest of
# the line, then closes the popover and opens the folder again.
folder_popover() {
  find_spot clair.folderRow
  probe "click $x $y" "sleep 1" "hover $away_x $away_y" "sleep 0.8" >/dev/null
  # The real pointer onto the row: the probe's hover jumps there, and the row
  # doesn't always hear it. Then up to 3 s for the popover.
  local k points=() shown=""
  for k in 0 1 2 3 4 5 6 7 8 9 10; do
    points+=("$((wx + away_x + (x - away_x) * k / 10))" "$((wy + away_y + (y - away_y) * k / 10))")
  done
  "$bin/mouse" path 16 "${points[@]}" >/dev/null
  for k in 1 2 3 4 5 6; do
    sleep 0.5
    shown="$(own_window_rect)"
    [[ -z "$shown" ]] || break
  done
  # Without the popover (a base from before it), nothing types into the
  # sidebar: shoot marks the state absent.
  if [[ -n "$shown" ]]; then "$@"; else absent_ok=1 shoot; fi
  # Esc with the pointer away: with it on the row, no popover shows until the
  # pointer has left the row.
  probe "hover $away_x $away_y" "sleep 0.5" "key escape" "sleep 0.5" "click $x $y" "sleep 1" >/dev/null
  away
}
folder_closed_hover() {
  find_spot clair.folderRow
  probe "click $x $y" "sleep 1" >/dev/null
  hover clair.folderRow
  probe "click $x $y" "sleep 1" >/dev/null
  away
}
# Shows the last Today tab, which the state began with, again.
show_last_tab() {
  find_spot clair.tabRow 4
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
}
# Opens the `$1`th pinned tab, runs the rest of the line, and closes its page
# again with its −.
with_pin() {
  local pin="$1"
  find_spot clair.pinRow "$pin"
  probe "click $x $y" "sleep 1.5" >/dev/null
  away
  tree
  "${@:2}"
  find_spot clair.pinRow "$pin"
  probe "hover $x $y" "sleep 0.6" "click $tx $y" "sleep 1" >/dev/null
  tree
  show_last_tab
}
# Loads another page in the tab that's shown, and runs the rest of the line.
load() {
  probe "key l cmd" "sleep 0.8" "type localhost:8765/$1" "key return" "sleep 2" >/dev/null
  away
  tree
}
away_from_pin() { load "counter.html?away"; "$@"; }
# Shows the last Today tab, so the `$1`th pinned tab stays open behind it,
# runs the rest of the line, and shows the pinned tab again.
behind() {
  local pin="$1"
  show_last_tab
  "${@:2}"
  find_spot clair.pinRow "$pin"
  probe "click $x $y" "sleep 1.5" >/dev/null
  away
  tree
}
# Loads the page `$1` in the tab that's shown, which can then go back, and
# runs the rest of the line.
loaded() { load "$1"; "${@:2}"; }
# Goes back in the tab that's shown, and runs the rest of the line.
go_back() {
  probe "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
  "$@"
}
# Starts loading a page that takes 30 s in the tab that's shown, and runs the
# rest of the line while it loads.
loading() {
  probe "key l cmd" "sleep 0.8" "type localhost:8765/slow?ms=30000" "key return" "sleep 2" >/dev/null
  away
  tree
  "$@"
}
# Opens the page `$1`, a page of the server or a full URL, in a new tab, runs
# the rest of the line, and closes the tab.
in_new_tab() {
  local url="$1"
  [[ "$url" == http* || "$url" == chrome:* ]] || url="localhost:8765/$url"
  probe "key t cmd" "sleep 1" "type $url" "key return" "sleep 2" >/dev/null
  away
  tree
  "${@:2}"
  probe "key w cmd" "sleep 1" >/dev/null
  show_last_tab
}
# Loads pages/`$1` in the tab that shows, which keeps the camera, runs the
# rest of the line, and goes back to the page before, which lets it go.
recording() {
  load "$1"
  "${@:2}"
  probe "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Opens pages/`$1`, or a full URL, in a new tab, at the top of Today, and
# shows the fifth row, the last Today tab unless another call opened a tab
# before, so the new tab is in the background; runs the rest of the line,
# then closes the new tab.
in_background_tab() {
  local url="$1"
  [[ "$url" == http* ]] || url="localhost:8765/$url"
  probe "key t cmd" "sleep 1" "type $url" "key return" "sleep 3" >/dev/null
  tree
  find_spot clair.tabRow 5
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
  "${@:2}"
  find_spot clair.tabRow 1
  probe "click $x $y" "sleep 1" "key w cmd" "sleep 1" >/dev/null
  away
  tree
  show_last_tab
}
# Runs the rest of the line while the sidebar shows a media player's card. A
# build from before the player has none: its state is reported as new.
with_card() {
  tree
  if [[ -z "$(spot clair.mediaPlayer)" ]]; then
    [[ "$side" == base ]] || die "$mode, $state: the sidebar shows no media player's card"
    touch "$dir/$state.absent"
    return 0
  fi
  "$@"
}
# Clicks the element `$1`, as a card's pause or mute, and runs the rest of
# the line.
clicked() {
  find_spot "$1"
  probe "click $x $y" "sleep 1" >/dev/null
  away
  tree
  "${@:2}"
}
# Loads the full URL `$1` in the tab that shows, runs the rest of the line,
# and goes back to the page before.
on_page() {
  probe "key l cmd" "sleep 0.8" "type $1" "key return" "sleep 3" >/dev/null
  away
  tree
  "${@:2}"
  probe "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Opens the command bar with Cmd+T, types `$1` (- for nothing), and captures
# it with the pointer below it, then closes it. After the text, `down` selects
# the second row, `hover_row <n>` rests the pointer on the nth row, coming
# from the row before it (on `main` a row took the hover only of a pointer
# that came from another row), and `keyword <text>` presses Tab, which enters
# keyword mode, and types the text.
bar_typed() {
  probe "key t cmd" "sleep 1" >/dev/null
  [[ "$1" == - ]] || probe "type $1" "sleep 1.5" >/dev/null
  case "${2-}" in
    down) probe "key down" >/dev/null ;;
    keyword) probe "key tab" "sleep 0.5" "type $3" "sleep 1.5" >/dev/null ;;
  esac
  if [[ "${2-}" == hover_row ]]; then
    tree
    find_spot clair.suggestion "$(($3 - 1))"
    probe "hover $x $y" "sleep 0.3" "hover $x $((y + 25))" "sleep 0.3" "hover $x $((y + 45))" "sleep 0.3" \
      "hover $x $((y + 50))" "sleep 1.2" >/dev/null
  else
    probe "hover $away_x $((wh - 40))" "sleep 1.2" >/dev/null
  fi
  shoot
  # The first Esc only leaves keyword mode.
  [[ "${2-}" == keyword ]] && probe "key escape" "sleep 0.5" >/dev/null
  probe "key escape" "sleep 0.8" >/dev/null
  away
}
# Opens find with Cmd+F on the focused pane's page, types `$1` over the text
# it opened with, or empties it for -, captures it, and closes it. Each state
# types its own text: find opens with the text typed last.
find_typed() {
  probe "key f cmd" "sleep 1" >/dev/null
  if [[ "$1" == - ]]; then probe "key delete" "sleep 1" >/dev/null; else probe "type $1" "sleep 1.5" >/dev/null; fi
  shoot
  probe "key escape" "sleep 0.8" >/dev/null
  away
}
# The same, with the pointer over the bar's button `$2`.
find_hovered() {
  probe "key f cmd" "sleep 1" "type $1" "sleep 1.5" tree >"$tree_file"
  hover "$2"
  probe "key escape" "sleep 0.8" >/dev/null
  away
}
# Runs the rest of the line in a new window, with no tab and the command bar
# closed, then closes the window.
new_window() {
  probe "key n cmd" "sleep 2.5" "key escape" "sleep 0.8" >/dev/null
  place_window
  away
  tree
  "$@"
  probe "key w cmd,shift" "sleep 1.5" >/dev/null
  place_window
  away
  tree
}
# Shows the Today split, focuses its leading pane, and runs the rest of the
# line. Which pane a relaunch restores focused varies, so the state says it:
# a click near the bottom of the leading pane's page, where the page shows
# nothing that reacts to it.
with_split() {
  local px py
  find_spot clair.splitChip.0 2
  probe "click $x $y" "sleep 1.5" >/dev/null
  tree
  read -r px py <<<"$(awk -v id="identifier: 'clair.pane.0'" -v ox="$wx" -v oy="$wy" '
    index($0, id) && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      printf "%d %d\n", f[1] + f[3] / 2 - ox, f[2] + f[4] - 30 - oy
      exit
    }' "$tree_file")"
  [[ -n "$px" ]] || die "$mode, $state: the split shows no clair.pane.0"
  probe "click $px $py" "sleep 0.8" >/dev/null
  away
  tree
  "$@"
  show_last_tab
}
# Opens the pinned split, runs the rest of the line, and closes its pages.
with_pin_split() {
  find_spot clair.splitChip.0
  probe "click $x $y" "sleep 2" >/dev/null
  away
  tree
  "$@"
  find_spot clair.splitRow
  probe "hover $x $y" "sleep 0.6" "click $tx $y" "sleep 1" >/dev/null
  tree
  show_last_tab
}
# Opens a Peek from the last Today tab, and runs the rest of the line.
with_peek() {
  load colour.html
  probe "click 496 332 shift" "sleep 2" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 1.2" "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Opens a Peek of esc.html?`$1` from esc-links.html in the last Today tab, and
# runs the rest of the line. A text field (field) keeps each Esc, so Close
# shows Confirm; the second Esc closes the Peek.
with_peek_on() {
  load esc-links.html
  link_spot "$1"
  probe "click $x $y shift" "sleep 2" >/dev/null
  away
  tree
  "${@:2}"
  probe "key escape" "sleep 0.3" "key escape" "sleep 1.2" "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Opens a Peek from the focused pane of the split that shows, and runs the
# rest of the line.
with_peek_in_pane() {
  load colour.html
  link_spot "peek link A"
  probe "click $x $y shift" "sleep 2" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 1.2" "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Sets x and y to a point in the page's link labelled `$1`, near its leading
# edge, in the window's points.
link_spot() {
  local found
  found="$(probe tree | awk -v label="label: '$1'" -v ox="$wx" -v oy="$wy" '
    /Link,/ && index($0, label) && match($0, /\{\{[-0-9.]+, [-0-9.]+\}, \{[0-9.]+, [0-9.]+\}\}/) {
      frame = substr($0, RSTART, RLENGTH); gsub(/[{},]/, " ", frame); split(frame, f, " ")
      printf "%d %d\n", f[1] + 20 - ox, f[2] + f[4] / 2 - oy
      exit
    }')"
  [[ -n "$found" ]] || die "$mode, $state: the page has no link labelled $1"
  read -r x y <<<"$found"
}
# Opens a Peek from the page that shows, by its link, which the toolbar has
# moved down, and runs the rest of the line.
with_link_peek() {
  load colour.html
  link_spot "peek link A"
  probe "click $x $y shift" "sleep 2" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 1.2" "key [ cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# Runs the rest of the line in a window `$1` points wide, as narrow as the
# toolbar's leaving controls out needs, then gives the window its width back.
window_width() {
  local pid width="$ww"
  pid="$(pgrep -f "^$(test_clair)/Contents/MacOS/Clair( |$)" | head -1 || true)"
  [[ -n "$pid" ]] || die "$mode, $state: the test copy doesn't run"
  resize_window "$pid" "$1"
  "${@:2}"
  resize_window "$pid" "$width"
}
resize_window() {
  local script="tell application \"System Events\" to tell (first process whose unix id is $1) to set size of window 1 to {$2, $wh}"
  # System Events quits when idle, and the first call after may fail while
  # it starts again.
  osascript -e "$script" >/dev/null 2>&1 || { sleep 2; osascript -e "$script" >/dev/null; } ||
    die "$mode, $state: couldn't resize the window"
  sleep 1
  place_window
  away
  tree
}
# Runs the rest of the line with developer mode on for the page server's
# pages, which sidebar-state.sh turns off. A base from before it is reported
# as having nothing to capture.
developer_mode() {
  probe "key d ctrl" "sleep 1.5" >/dev/null
  away
  tree
  if [[ "$side" == base ]] && ! grep -q "clair.devToolsConsole" "$tree_file"; then
    touch "$dir/$state.absent"
    return 0
  fi
  "$@"
  probe "key d ctrl" "sleep 1.5" >/dev/null
  away
  tree
}
# Runs the rest of the line with the sidebar hidden.
sidebar_hidden() {
  probe "key s cmd" "sleep 1.5" >/dev/null
  away
  tree
  "$@"
  probe "key s cmd" "sleep 1.5" >/dev/null
  away
  tree
}
# The menu a right-click `$3` points beside the `$2`th element with the
# identifier `$1` opens, such as on a blank part of the toolbar.
menu_beside() {
  find_spot "$1"
  probe "hover $((x + $2)) $y" "sleep 0.8" "rclick $((x + $2)) $y" "sleep 1" >/dev/null
  shoot
  probe "key escape" "sleep 0.5" >/dev/null
  away
}
# Close's Confirm, which shows for a second from half a second after an Esc the
# page keeps: the accessibility elements after one Esc, and once it has gone,
# the pixels after another, captured once.
confirm() {
  local rect
  rect="$(page_rect)"
  [[ -n "$rect" ]] || die "$mode, $state: nothing to capture"
  probe "key escape" "sleep 0.8" tree | elements >"$dir/$state.tree"
  IFS=, read -r x y w h <<<"$rect"
  echo "captured: {{$((x - wx)), $((y - wy))}, {$w, $h}} from the browser window's corner" >"$dir/$state.where"
  sleep 1.5
  probe "key escape" "sleep 0.8" >/dev/null
  screencapture -x -R "$rect" "$dir/$state.1.png"
  sleep 1.5
}
# Runs the rest of the line in the window in full screen, where the Peek's
# buttons have room for Confirm beside them, then leaves full screen.
full_screen() {
  probe "key f cmd,ctrl" "sleep 2.5" >/dev/null
  place_window
  away
  tree
  "$@"
  probe "key f cmd,ctrl" "sleep 2.5" >/dev/null
  place_window
  away
  tree
}
# Shows four other Today rows, the split among them, then the last Today tab
# again, so that the window's five most recent tabs are those, and runs the
# rest of the line.
recent_five() {
  local row
  tree
  for row in "clair.tabRow 1" "clair.tabRow 2" "clair.tabRow 3" "clair.splitChip.0 2"; do
    # shellcheck disable=SC2086 # The identifier and which of them.
    find_spot $row
    probe "click $x $y" "sleep 1.2" >/dev/null
    away
    tree
  done
  show_last_tab
  "$@"
}
# Loads counter.html?w1 to w`$1` in as many tabs of the window, which has
# one, and runs the rest of the line. The command bar may be open at first.
with_tabs() {
  local n
  probe "key escape" "sleep 0.5" "key l cmd" "sleep 0.8" "type localhost:8765/counter.html?w1" "key return" \
    "sleep 1.5" >/dev/null
  for ((n = 2; n <= $1; n++)); do
    probe "key t cmd" "sleep 1" "type localhost:8765/counter.html?w$n" "key return" "sleep 1.5" >/dev/null
  done
  away
  tree
  "${@:2}"
}
# Crashes the window's one tab, then shows a page in a second one, and runs
# the rest of the line: a crashed page has no preview.
with_crashed_tab() {
  probe "key escape" "sleep 0.5" "key l cmd" "sleep 0.8" "type chrome://crash" "key return" "sleep 2" \
    "key t cmd" "sleep 1" "type localhost:8765/counter.html?w2" "key return" "sleep 1.5" >/dev/null
  away
  tree
  "$@"
}
# Runs the rest of the line in an incognito window, on a tab opened on
# chrome://newtab from the command bar it opens with, which closes with Esc.
incognito() {
  probe "key n cmd,shift" "sleep 2.5" "type chrome://newtab" "key return" "sleep 2" "key escape" "sleep 0.5" >/dev/null
  place_window
  away
  tree
  "$@"
  probe "key w cmd,shift" "sleep 1.5" >/dev/null
  place_window
  away
  tree
}
# Runs the rest of the line in a blank window, on a page opened from the command
# bar it opens with. A base from before blank windows opens none: the state is
# new there.
blank() {
  probe "key n cmd,ctrl" "sleep 2.5" >/dev/null
  if ! grep -q "identifier: 'clair.blankWindowHeader'" <<<"$(probe tree)"; then
    [[ "$side" == base ]] || die "$mode, $state: no blank window opened"
    touch "$dir/$state.absent"
    return
  fi
  probe "type localhost:8765/counter.html" "key return" "sleep 2" >/dev/null
  place_window
  away
  tree
  "$@"
  probe "key w cmd,shift" "sleep 1.5" >/dev/null
  place_window
  away
  tree
}
# The drag of the last Today tab over the `$2`th element with the identifier
# `$1`, `$3` and `$4` points from its centre. It lets go where it began.
drop() { drag_over clair.tabRow 4 "$@"; }
# The drag of the `$2`th element with the identifier `$1` over the `$4`th
# with the identifier `$3`, `$5` and `$6` points from its centre. It lets go
# where it began.
drag_over() {
  local shots="$out/press" fx fy
  find_spot "$1" "$2"
  fx="$x" fy="$y"
  shift 2
  find_spot "$1" "$2"
  rm -rf "$shots"
  probe "hover $fx $fy" "sleep 0.5" >/dev/null
  # The lifted row trails the pointer, so it waits there a few times.
  "$bin/drag" "shots:$shots:$strip" "$((wx + fx))" "$((wy + fy))" "$((wx + x + $3))" "$((wy + y + $4))" \
    "$((wx + x + $3))" "$((wy + y + $4))" "$((wx + x + $3))" "$((wy + y + $4))" "$((wx + fx))" "$((wy + fy))" \
    >/dev/null
  set -- "$shots"/*.png
  cp "$2" "$dir/$state.1.png"
  cp "$3" "$dir/$state.2.png"
  probe "sleep 0.8" >/dev/null
  away
  tree
}
# The drag of the last Today tab up from the Space header, `$1` points from
# its centre, which opens the favorites' drop zone, then to `$2` points from
# it, where it's captured. It lets go outside the window, which drops nothing:
# with the zone open, the rows have moved down from where it began.
drop_zone() {
  local shots="$out/press" fx fy p1 p2
  find_spot clair.tabRow 4
  fx="$x" fy="$y"
  find_spot clair.spaceHeader
  p1="$((wx + x)) $((wy + y + $1))" p2="$((wx + x)) $((wy + y + $2))"
  rm -rf "$shots"
  probe "hover $fx $fy" "sleep 0.5" >/dev/null
  # shellcheck disable=SC2086 # Each point is its x and its y.
  "$bin/drag" "shots:$shots:$strip" "$((wx + fx))" "$((wy + fy))" $p1 $p1 $p2 $p2 $p2 "$outside_x" "$((wy + 200))" \
    >/dev/null
  set -- "$shots"/*.png
  cp "$4" "$dir/$state.1.png"
  cp "$5" "$dir/$state.2.png"
  probe "sleep 0.8" >/dev/null
  away
  tree
}
# Shows the `$1`th favorite, runs the rest of the line, and closes its page
# again.
with_favorite() {
  local tile="$1"
  find_spot clair.favoriteTile "$tile"
  probe "click $x $y" "sleep 1.5" >/dev/null
  away
  tree
  "${@:2}"
  find_spot clair.favoriteTile "$tile"
  probe "rclick $x $y" "sleep 0.8" "menu Close Tab" "sleep 1" >/dev/null
  tree
  show_last_tab
}
# Opens a Peek from the favorite that's shown, and runs the rest of the line.
with_favorite_peek() {
  load colour.html
  probe "click 496 332 shift" "sleep 2" >/dev/null
  away
  tree
  "$@"
  probe "key escape" "sleep 1.2" >/dev/null
  away
  tree
}
# Shows the favorited split, and runs the rest of the line.
with_favorite_split() {
  find_spot clair.favoriteSplitTile
  probe "click $x $y" "sleep 2" >/dev/null
  away
  tree
  "$@"
}
# Runs the rest of the line with the profile's favorites `$1`: that many, or
# "none", none with their box dismissed. It relaunches Clair with them unless
# it shows them already.
with_favorites() {
  if [[ "$1" != "$favorites" ]]; then
    if [[ "$1" == none ]]; then launch_state --favorites 0 --no-hint; else launch_state --favorites "$1"; fi
    favorites="$1"
  fi
  "${@:2}"
}
# Runs the rest of the line in Clair launched with sidebar-state.sh's options
# `$1`, joined by commas, such as --extensions or --spaces,3, relaunching it
# unless it runs that way already.
relaunched() {
  local options
  if [[ "$favorites" != "$1" ]]; then
    IFS=, read -r -a options <<<"$1"
    launch_state "${options[@]}"
    favorites="$1"
  fi
  "${@:2}"
}
# Launches the build of `capture` in sidebar-state.sh's state, with the
# options given, and the toolbar if a state showed it already.
launch_state() {
  "$probe_dir/sidebar-state.sh" "${args[@]}" "$@" >"$out/$side-$mode.log" 2>&1 ||
    { tail -3 "$out/$side-$mode.log" >&2; die "the state wasn't reached; see $out/$side-$mode.log"; }
  place_window
  [[ -z "${toolbar-}" ]] || probe "menu Show Toolbar" "sleep 1.5" >/dev/null
  away
  tree
}
# A double-click's field, which leaves the row's button.
rename_double() {
  find_spot "$@"
  "$bin/mouse" doubleclick "$((wx + x - 30))" "$((wy + y))"
  sleep 1
  shoot
  probe "key escape" "sleep 0.5" >/dev/null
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
  names="$(state_lines | awk -v letter="$letter" -v only="$only" \
    'index($2, letter) && (only == "" || index(only, "," $1 ",")) { print $1 }')"
  [[ -n "$names" ]] || return 0
  echo "$side: $mode"
  rm -rf "$dir"
  mkdir -p "$dir"
  launch_state
  # The favorites the state has: sidebar-state.sh's, or the option it was
  # relaunched with, with those two.
  favorites=2
  local toolbar="" line words
  while read -r -u 3 line; do
    read -r -a words <<<"$line"
    state="${words[0]}"
    grep -qxF -- "$state" <<<"$names" || continue
    if [[ "${words[2]}" != with_favorites && "${words[2]}" != relaunched && "$favorites" != 2 ]]; then
      launch_state
      favorites=2
    fi
    # The toolbar's states, whatever they capture, such as page-toolbar-peek.
    if [[ "$state" == *toolbar* && -z "$toolbar" ]]; then
      toolbar=1
      probe "menu Show Toolbar" "sleep 1.5" "hover $away_x $away_y" "sleep 0.8" >/dev/null
      tree
    fi
    "${words[@]:2}"
  done 3< <(state_lines)
  # A mode captured to the end, in this format: what --keep-base reuses.
  echo "$capture_format" >"$dir/format"
}

# Whether --keep-base reuses the base's captures of mode `$1`: those of a run
# that finished the mode, in this script's format.
reuses_base() {
  [[ -n "$keep_base" && "$(cat "$out/base/$1/format" 2>/dev/null)" == "$capture_format" ]]
}

# --- comparing ---------------------------------------------------------------------
# Pixels that differ, and captures that moved, are reported; elements that
# differ fail.
moved=0 differences=0 compared=0
# Compares one state's captures: the closest pair of the two builds' counts.
compare() {
  local name="$1" a b pair result="" best="" found=""
  compared=$((compared + 1))
  if [[ -f "$out/base/$name.absent" ]]; then
    moved=$((moved + 1))
    echo "$name: new: the base has nothing to capture; look through $out/head/$name.1.png"
    return 0
  fi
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
    moved=$((moved + 1))
    echo "$name: pixels: ${best:-no captures}"
  fi
  if [[ -f "$out/base/$name.where" || -f "$out/head/$name.where" ]] &&
    ! diff -q "$out/base/$name.where" "$out/head/$name.where" >/dev/null 2>&1; then
    moved=$((moved + 1))
    echo "$name: moved: $(cat "$out/base/$name.where" 2>/dev/null) -> $(cat "$out/head/$name.where" 2>/dev/null)"
  fi
  if [[ -f "$out/base/$name.tree" || -f "$out/head/$name.tree" ]] &&
    ! diff -U0 "$out/base/$name.tree" "$out/head/$name.tree" >"$out/tree.diff" 2>&1; then
    differences=$((differences + 1))
    echo "$name: the accessibility elements differ"
    sed -n '/^[-+][^-+]/p' "$out/tree.diff" | cut -c1-200 | head -12
  fi
}

IFS=, read -r -a mode_list <<<"$modes"
base_app=""
for m in "${mode_list[@]}"; do
  reuses_base "$m" || { [[ -n "$base_app" ]] || base_app="$(build base "$base_ref")"; }
done
head_app="$(build head "$head_ref")"
for m in "${mode_list[@]}"; do
  reuses_base "$m" || capture base "$base_app" "$m"
  capture head "$head_app" "$m"
done
for m in "${mode_list[@]}"; do
  while read -r name; do
    [[ -z "$only" || "$only" == *",$name,"* ]] || continue
    [[ -f "$out/base/$m/$name.1.png" || -f "$out/head/$m/$name.1.png" ]] || continue
    compare "$m/$name"
  done < <(state_lines | awk '{ print $1 }')
done
((compared > 0)) || die "nothing was compared"
echo "$compared captures compared: $moved pixel or place differences to look through, $differences element differences"
((differences == 0))
