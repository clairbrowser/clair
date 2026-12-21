# The probe: driving Arc and Clair side by side

These tools compare Clair with Arc, and check UI changes by hand, from scripts:
an XCUITest **probe** that clicks, hovers and types in either app, a test copy
of Clair, a page server, screen recordings at 60 fps, and pixel measurements
of screenshots and frames. Synthetic mouse events don't work, since Arc
ignores them; XCUITest's do.

Everything they make goes to `build/probe/` (ignored by git). Never commit
screenshots or recordings.

**Run them as they are, from bash.** The scripts are bash 3.2. Don't inline
their loops in zsh (the agent's shell): zsh doesn't word-split `$var`, so a
loop over `"name 10 20"` passes one argument, and the probe gets a command
without its coordinates.

## One-time setup

- **Automation mode.** XCUITest needs it. If `probe.sh start` says macOS
  refused UI testing ("Timed out while enabling automation mode"), the owner
  runs, once:

  ```
  sudo automationmodetool enable-automationmode-without-authentication
  ```

  `automationmodetool` with no arguments shows the setting.
- **Permission prompts.** The first probe run, and the first debugger attach,
  each show a macOS prompt on the owner's screen. A run that hangs is waiting
  for one: ask the owner to approve it. Never kill an attached `lldb`: that
  kills the app.
- **The engine.** `launch-clair.sh` packages with `scripts/run-local.sh`, so
  the engine for the checkout's key must be published.

## Quick start

```
tests/probe/serve.sh start                         # pages on http://localhost:8765/
tests/probe/launch-clair.sh http://localhost:8765/colour.html
tests/probe/probe.sh start com.clairbrowser.clair    # or no argument for Arc
tests/probe/probe.sh send "click 496 332 shift" "sleep 1.5" "key escape"
tests/probe/probe.sh stop
tests/probe/serve.sh stop
```

- `launch-clair.sh [--port <n>] [--flag <switch>]... [--env <NAME=value>]...
  [--language <id>[,<id>]...] [--double-strings] [--keep-profile]
  [--first-run] [--app <path>] [url]...`
  packages the checkout's ClairUI into `build/probe/clair/` and launches it
  with a fresh throwaway profile and the mock keychain, then prints its
  windows. It runs in English with the United States region, whatever the
  Mac's language; `--language fr`, `fr-CA` or `it,fr` runs it in those
  languages, in order, with the first one's region, Chromium's menus
  included. `--double-strings` shows every string Clair looks up twice, for
  the doubled-strings pass (`docs/native-window.md`, "Localization"). These
  are written into Clair's preferences for the launch, since Chromium opens
  arguments such as `(en)` as tabs, and the earlier values go back once the
  test copy has started; an installed Clair started in those seconds would
  read them too. `--flag` passes a Chromium switch, such as
  `--extension-mime-request-handling=always-prompt-for-install` to let a CRX
  from a local server ask to install. `--env` sets an environment variable in
  Clair, such as `CLAIR_TEST_FEED_URL` for a local appcast
  (`docs/updates.md`). The test copy always runs with its layout check on
  (`CLAIR_LAYOUT_CHECK`, `docs/native-window.md`, "Checks"), which logs an
  error for each ambiguous layout it finds in the window, and its updater
  checks a feed that doesn't answer, unless `--env` gives
  `CLAIR_TEST_FEED_URL`: from the real feed, it would download a newer release
  and install it over the test copy as the copy quits. Launching again
  quits the previous test copy, and the probe stops with it: start the probe
  again.
  `--first-run` launches it as Chromium's first run of its profile, passing
  `--force-first-run` in place of `--no-first-run`, so onboarding shows
  instead of a browser window ([`docs/native-window.md`](../../docs/native-window.md),
  "Onboarding"). Relaunch with `--keep-profile` alone to see it again until
  Get Started. With `--first-run` as well, the launch is a first run again,
  which marks onboarding unfinished even after Get Started.
  `launch-clair.test.sh` checks the arguments each option gives Clair.
  `--app <path>` launches an already packaged Clair, and several URLs open as
  that many tabs.
- `probe.sh start [bundle id]` builds the probe once, starts it, and attaches
  it to the app (Arc, `company.thebrowser.Browser`, by default). For Clair it
  insists that the test copy runs. It also unregisters every other copy of
  Clair from Launch Services (except installed ones in `/Applications`):
  otherwise XCUITest may launch one, such as the runner's
  `build/src/out/Default/Clair.app`, with the owner's real profile, which
  raises a "Clair Safe Storage" keychain prompt.
- `probe.sh send <line>...` runs lines in order and prints their output. It
  fails when a line failed (`error: …`) or the probe stopped.
- `probe.sh status` and `probe.sh stop`.
- `click-element.sh <identifier|title|label> [left|right] [n]` clicks (or
  right-clicks) the first element of that name in the tree that has a size,
  or the nth, such as a list's second row's button, at its centre, so a
  script needn't know where a window opened. An open
  menu's items have a size; the menu bar's closed ones don't.

**When the owner's own Clair is running** (for example a `run-local.sh` build
they're trying), never attach the probe to Clair: with two copies running,
XCUITest may drive theirs, so `probe.sh start com.clairbrowser.clair` refuses.
Drive the test copy over the DevTools protocol instead, which reaches only
that copy: launch it with `launch-clair.sh --port 9333`, then
`build/probe/bin/cdp 9333 <url part> click <x> <y> 8` Shift+clicks at CSS
pixels (x, y), and `cdp` sends any other protocol command. Capture its window
by ID (`screencapture -l`, IDs from `build/probe/bin/windows <pid>`), since
the windows may overlap. The scripts never unregister a running copy from
Launch Services.

## Commands

Coordinates are in points from the top-left corner of the app's main window
(`app.windows.firstMatch`). `tree` prints frames in screen points.

| Command | Does |
|---|---|
| `app <bundle id>` | attach to another app (start it first) |
| `app-path <path>` | attach to the app at that path, as `probe.sh start` does for the test copy of Clair, since an installed Clair shares its bundle ID |
| `activate` | bring the app forward; this may switch Spaces |
| `click x y [mods]` | click, holding `shift`, `cmd`, `opt`, `ctrl` (comma-separated) |
| `rclick x y`, `dclick x y`, `hover x y` | right-click, double-click, move the pointer |
| `scroll x y dy` | scroll by `dy` |
| `drag x1 y1 x2 y2 [hold]` | click and hold, then drag at a hand's speed and hold before letting go, 0.3 s or `hold` seconds; Clair takes it as a drag of the mouse |
| `key <name> [mods]` | a single character, or `return`, `escape`, `tab`, `space`, `delete`, `forwarddelete`, `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown` |
| `type <text>` | type text |
| `paste <text>` | put text on the pasteboard and press Cmd+V, for emoji, which `type` doesn't type reliably |
| `tree` | the accessibility tree, with identifiers, labels and frames |
| `element <identifier>` | the first such element's label, value and title in full, which `tree` shortens, and whether XCUITest finds it hittable |
| `eclick <identifier> [label]` | click the first such element (with that label) as a runtime test does, through XCUITest's hit point and scrolling |
| `frame` | the main window's frame |
| `sleep <s>` | wait |
| `menu <title>` | click a menu item; with several of that title, the one in the open menu |
| `quit` | stop the probe |

## Recording and measuring

```
tests/probe/record.sh peek 22,52,1200,1006 4 -- "click 496 332 shift" "sleep 1.2" "key escape"
build/probe/bin/sheet build/probe/rec/peek/sheet.png 6 build/probe/rec/peek/frames/f013*.png
build/probe/bin/measure track build/probe/rec/peek/frames white 0 0 2400 2012 80
```

- `record.sh <name> <x,y,w,h> <seconds> [-- <probe line>...]` records a
  screen rectangle with `screencapture -v -R`, runs the lines 0.8 s in, and
  saves frames every 1/60 s as `build/probe/rec/<name>/frames/f<ms>.png`, at
  2 px per point. Take the rectangle from `build/probe/bin/windows <owner>`
  (Arc, Clair). `measure` works in the image's pixels: halve them for points.
  With `--run <command> [<argument>...]` in place of `-- <probe line>...`, it
  runs a command 0.8 s in instead, such as `build/probe/bin/drag` for a press
  or a drag with the mouse's own events (a drag from a point to the same point
  is a press held for the hold time).
- `tools/` holds small Swift tools, compiled into `build/probe/bin/` on first
  use (or by `tools/build.sh`); each describes its arguments at the top:
  `windows` (window IDs and frames, by app name or process ID, and whether
  each is on screen, off screen or ordered in but transparent), `drag` (a drag
  with real mouse events, in screen points), `mouse` (a real pointer move, a timed path of moves, click, double-click,
  middle click, right-click or scroll, sideways too, in screen points, a click with Cmd, Shift, Option or
  Control held, and where the pointer is), `keys` (real key events with Ctrl, Shift or Esc held
  across steps, as for holding Esc to leave full screen, letters, Return, Tab and
  Delete that an input method sees, and screenshots between them), `reveal` (times the
  hidden sidebar's reveal after real pointer moves, in Arc or Clair, over
  repeated trials, and traces its slide frame by frame), `cdp` (DevTools
  protocol commands for the test copy), `frames` (a movie's frames), `sheet` (a
  labelled contact sheet), `crop` (a pixel rectangle; `sips --cropOffset`
  centres instead), and `measure`:
  - `pixel`, `line` (every pixel along a row or column, for profiles such as a
    shadow's falloff), `bbox`, `runs` on one image, picking pixels with a
    test: `white`, `light` (a light surface, such as a popover, over
    `pages/colour.html`), `blue`, `accent` or `dark`;
  - `diff` on two images: how many pixels differ, by how much at most, and
    where;
  - `track` (a bounding box per frame), `lum` (the darkest pixel in a
    rectangle per frame) and `match` (where each frame sits between two
    templates, such as reload and stop) over a recording, printing only
    changes.
- Screenshots: `screencapture -x -R <x,y,w,h>` (2 px per point) or
  `-l <window id>`. An XCUITest window screenshot captures only the web
  content.

### Worked examples

These come from the add-peek change (its design.md has the numbers):

- **Geometry against a coloured page.** `pages/colour.html` is blue with
  yellow links, so a Peek's white page, the washed parent and the window
  background separate cleanly: `measure bbox shot.png blue` gives the parent
  card's edges, `measure track … white … 80` the Peek's (rows with a white
  run of 80 px, 40 pt, or more, which skips the buttons), and `measure bbox … accent`
  a button's glyph.
- **Shadows.** `measure line` along a row through a card, outward from its
  edge, against the washed page further out gives the shadow's darkening per
  pixel; compare both apps' profiles side by side.
- **Animation curves.** Record the open and close, `track` the Peek's height
  per frame, and fit a curve to it.
- **Load timing.** `/slow-links` links to pages the server sends after 200 ms
  to 3 s. Record the toolbar while Shift+clicking one, and `measure match`
  each frame between a reload frame and a stop frame to time the button.
- **Downloads.** `/download?bytes=N&hold=S` sends a text file of N bytes to
  download: half of it, then the rest S seconds later, so a download can be
  held at 50%. With `&fail=1` it closes the connection after the first
  half, so the download fails, and `&name=F` names the file F.
  `downloads.html` links to four: one held at 50% for 30 s, one that fails
  halfway, a quick one, and one with `target="_blank"`, whose new tab closes
  as the download starts; its title counts the presses that reach it.
- **Clicks.** `clicks.html` counts the presses that reach the page in its
  title, which `tree` shows as the window's, so a probe can tell whether
  something over the page took a click. Its first link shows the link
  status; its second, Shift+clicked, opens it in a Peek, which counts its own
  presses, for the clicks around Peek's buttons. With
  `?tick` its title also changes every 50 ms, which makes the window update
  what it shows over the page, for a press held through those updates.
- **Sharing a tab.** `share.html`'s button shares a tab, a window or the screen, as a
  video call does, and plays it; its state line gives the captured size and
  the frames shown, or the error. `launch-clair.sh --flag
  "--auto-select-tab-capture-source-by-title=<part of a title>"` shares that
  tab without Chromium's picker.
- **A site's permission buttons.** `permission-element.html` has the buttons
  that Chromium draws for a site, as Google Meet uses for the camera and the
  microphone; a press on one opens a prompt over the dimmed page.
- **Find.** `find.html` has "needle" three times, twice far down the page,
  and titles itself with how far it's scrolled (`find y=<points>`), so a
  probe can tell whether a search moved to a match.
- **Input methods.** The probe's `type` inserts text past an input method.
  To compose, select the input source and type with `build/probe/bin/keys
  letters:kana`, then `keys return`, `keys esc`, `keys tab` or `keys delete`,
  which the input method sees as typing.
- **Where new tabs go.** `links.html` is titled by the name in its query
  (`root` without one) and links to three children named after it (`A`, `B`
  and `C` from root, `A1`, `A2` and `A3` from A), so the sidebar's order, read
  from `tree`, shows which tab opened which after Cmd-clicks and reorders.
- **The hidden sidebar's reveal.** With the app in front, its sidebar hidden
  and 300 points free to its left, `build/probe/bin/windows Arc` gives the
  window's frame, here `$f`, and `build/probe/bin/reveal $f`:
  - `--trials 20 0:3` times an arrival at the edge, and `0:3 --stay 500` also
    the hiding after the pointer goes back to the page;
  - `0:40 8:20 8:4 @8:-8 8:-11 8:-14 8:-17 …` times a pointer that crosses the
    edge and keeps moving, from the crossing. Try these as well as paths that
    stop: a hand rarely stops at the edge, and paths that all ended at rest
    once hid that Clair never revealed for one that kept moving;
  - `--trace` prints the slide frame by frame.

  Arc's numbers are in the `sidebar` spec, "The hidden sidebar's timing, as
  measured in Arc", so there's no need to measure Arc again. Sometimes macOS
  refuses the screen capture as the tool starts, and it stops with "declined
  TCCs": run it again.
- **Media.** `media.html` plays media the browser can control, for the
  sidebar's media player: a ten-second tone that loops, or with `?kind=video`
  `media.webm`, a test card with a tone. It plays at once in the test copy
  (`sidebar-state.sh` passes `--autoplay-policy=no-user-gesture-required`) and
  on a click elsewhere, and a click while it plays pauses it. With
  `?tracks=prev,next` it registers those media session handlers, either or
  both; with `?short` it plays a one-second tone once, which is too short for
  a browser to offer controls for; `?name=<text>` names it. Its title says
  what happens (`Probe media <name> playing prev=0 next=1`, the counts being
  the calls to each handler), so a probe reads from the window whether a
  control reached the page. A tab that never showed plays nothing: show it
  once.
- **Esc cases.** `esc-links.html` opens `esc.html?<case>` (a field, a
  dialog, a cross-origin frame…) from `127.0.0.1`, so its `localhost` frames
  are cross-origin.

## Resizing the window through its states

```
tests/probe/resize-walk.sh                          # every state
tests/probe/resize-walk.sh --states split,peek --steps 3
tests/probe/resize-walk.sh --appearance dark --incognito
tests/probe/resize-walk.sh --states shown,narrowest --selection
tests/probe/resize-walk.sh --media --states shown,narrowest,widest,revealed
tests/probe/resize-walk.sh --list
```

`resize-walk.sh` checks that the window's layout holds at every size
(adopt-idiomatic-appkit-window D12). It launches the checkout's Clair, or
`--app`'s, in `sidebar-state.sh`'s state, and in each state (the sidebar
shown at its default width, at its widest and at its narrowest, hidden and revealed; the
toolbar; a split; a Peek; the command bar; find; a page in full screen)
resizes the window from 500 × 300 to the screen's visible size and back, in
`--steps` steps each way. After each step it reads the tree, and an element
with a `clair.*` identifier past the window's edge fails, unless it's in a
list that scrolls or in the page; at the end of each state it reads Clair's
log from the walk's start, and an AppKit layout error ("Unable to
simultaneously satisfy constraints") or a layout check's report that no
state before reported fails. It prints each fault and
exits 1 when there is any; each state's log is in `build/probe/resize-walk/`.
`--selection` Cmd+clicks the first two Today tabs after each launch, so the
walk runs with three rows selected (add-sidebar-multi-select), and fails a
state whose tree doesn't show them selected. It goes only with the states
`shown`, `hidden`, `revealed`, `widest` and `narrowest`, whose setup keeps a
selection, and not with `--incognito`. The state `narrowest` has the
sidebar at 164 points, its least.
`--media` plays `pages/media.html` in a Today tab in the background, so the
walk runs with a media player's card in the sidebar
(add-sidebar-media-player), and fails a state whose tree has no
`clair.mediaPlayer` while the sidebar shows. It doesn't go with `--incognito`
or `--recording`.
`--appearance light` or `dark` switches the Mac to that mode for the walk and
back after it, and `--incognito` walks an incognito window, which it opens
after each launch; it has no Spaces, so the `split` state is skipped there.
A fault `main` has too, which a later phase of the change fixes, is listed in
the script's `known` and printed as known without failing; take each out with
its fix. None is listed now.
It moves the window through System Events and drives Clair with the probe,
so leave the Mac alone while it runs, and puts Clair's preferences back as
`compare.sh` does. A page in full screen takes the screen and is checked
once, not resized. The whole walk takes about ten minutes.

## Comparing two builds

```
tests/probe/compare.sh                          # main against the checkout
tests/probe/compare.sh --head main              # main against itself: the noise
tests/probe/compare.sh --modes light --states rest,hover-tab --keep-base
tests/probe/compare.sh --group foundations      # one group of states
```

`compare.sh` shows what a change moved in the window, for a person to look
through (adopt-idiomatic-appkit-window D12). It builds both sides (a ref in a
worktree under `build/probe/compare/`, or the checkout with its uncommitted
changes), puts each in `sidebar-state.sh`'s state, captures it at rest,
hovered, pressed, with menus open, not key, and so on (`--list`), in Light
Mode, Dark Mode and with a narrow sidebar, and compares the captures with
`measure diff` and the accessibility elements without their frames. It
prints each capture whose pixels differ, and each window or capture that
moved, as a report, and fails on neither. It exits 1 only when the
accessibility elements differ: an identifier, a label, a title, a value or a
role, or their order. The whole list takes about an hour and
three quarters, `--keep-base` about half that. `--keep-base` reuses a mode's
base captures only when a run finished that mode in the script's current
capture format (`capture_format`), and captures it again otherwise; bump the
format when a change to the captures would make older ones compare falsely.

- **Leave the Mac alone while it runs.** It moves the real pointer and
  activates Finder, and the sidebar shows what moves behind its window.
- **Groups.** The states are in named groups: a line `[name]` in `states`
  starts one, and a group may have several such lines, since the states run
  in the list's order. `--group <name>[,<name>]…` runs only those groups'
  states, so a change checks its own surfaces in minutes; with `--states` as
  well, it runs both. `--list` prints each state with its group. `sidebar` is
  the sidebar, but for its footer; `footer` the footer's states, among the
  sidebar's (its buttons hovered and pressed, the plus menu's popover, the downloads
  list, the Space switcher with one, three and nine Spaces, a Space's item
  hovered, pressed and dragged, an item of nine under the pointer, where the
  strip is compact and the item widens, with and without an icon, and its
  tooltip above it (match-arc-space-indicators), twenty Spaces, which scroll,
  at the strip's start and scrolled to its end, a download running and done,
  and the line above it while the list scrolls); `toolbar` the toolbar above the page, a split's pane headers
  and the Peek's toolbar (at rest, each button hovered and pressed, the host
  under the pointer, its menus, a page loading, one that isn't secure,
  pinned extensions, the Site Control Center opened from
  it, and windows narrow enough to leave controls out, with and without a
  split); `recording` the recording dot (add-tab-recording-indicator), with
  `--camera` and three favorites: a Today tab using the camera, selected,
  in the background, and in the background with the speaker, a pinned tab, a
  split's pane, a pinned split's pane at rest and under the pointer, whose −
  narrows the trailing chip alone (match-arc-pinned-split-hover, also in the
  narrow mode, where that chip has no room for a title), a favorite and a
  favorited split's pane, which shows no dot,
  and the tab switcher's panel with the larger dot on a card
  (add-switcher-recording-dot): the selected one, the shown tab's, which
  isn't selected, and a split's, each of them on `pages/camera.html` (its two
  captures 0.6 s apart catch the dot's pulse at two points); `media` the sidebar's media player (add-sidebar-media-player): one
  card at rest, under the pointer with its title row, with pause pressed,
  paused, muted and with its track buttons enabled; two cards at rest and
  fanned out; a card above the update pill and above the open update card;
  each of those and one card alone with twelve more tabs, where the list's
  line shows 8 points above the topmost card; and, on a music site
  (`--music-host`), a card and a favorite's tile with the notes, whose two
  captures 0.6 s apart catch them at two points. On `main`, which has no
  player, they are reported as new; `foundations` has one state of each kind of
  capture below; `overlays` what shows over the page and in the tooltip: a
  toast, the link status, each notice in the page's corner (Copied Current
  URL, the zoom level, a tab moved to another Space, the hidden pointer's
  and full screen's, the last in a window that goes full screen), the
  crashed page, an infobar, three tooltips and a favorite dragged over the
  page as a card; `switcher-peek` the tab switcher's panel (two cards, five
  with a split's, nine recent tabs, which show five, the third card selected,
  and a crashed page's card, which has no preview; the ones in an incognito
  window, whose tabs go with it) and Peek's buttons (at rest, each hovered,
  Confirm, which a text field in the Peek's page arms on each Esc, and the
  same in full screen, where Confirm has room beside the buttons, and in a
  split's pane); `popovers` the downloads list (empty, with a download
  running, done and failed) and the Site Control Center, opened from the
  sidebar and from the toolbar (with no extensions, three, nine and 33, which
  scroll, also scrolled to the end; a tile hovered, a pinned one, a pin badge,
  the "…" menu open, and on an internal page, which has no Site Info);
  `command-bar-find` the command bar (with no rows, one and five, which are
  an incognito window's other tabs, as an empty query lists them in the
  order they were shown, the second row selected, a page's history row
  under the pointer with its ×, a search engine's hint, and keyword mode
  with its chip) and find (empty, with a count, with none, and in a split's
  pane). A query that lists several pages from history orders those it
  scores the same differently from one launch to the next.
- **What a state captures** follows its name. The sidebar's strip by default;
  `top-…` the window's top, as the toolbar's states do: the page headers of a
  split, and the top row without the tab rows, whose spinners turn while a
  page loads; `page-…` the page area, the frames of every page's card, a
  split's panes and a Peek, for what shows over the page, such as a toast; `panel-…` a child panel's own
  window, such as the tab switcher's; `popover-…` a popover's own window,
  such as the downloads list's; and `bar-…` the command bar, with room for
  its shadow. A child panel is the frontmost window of the
  test copy that isn't the browser window, and a popover the one the
  accessibility tree lists, so that a tooltip in front of it isn't taken for
  it, and a `popover-…-menu` state the menu open from it as well. With the
  page area and the command bar they
  write where they captured, from the browser window's corner, beside the
  state's accessibility elements, so the report says when a window or a card
  moved even when its pixels didn't.
- **A new state** is a line in `compare.sh`'s `states`, in its group, and, if
  needed, a function beside the others. Each ends as it began, with the
  pointer away. A state whose surface the base doesn't have, such as a new
  panel, captures with `absent_ok=1 shoot` there and is reported as `new`,
  with the head's capture to look through. `key_shot <key> <modifiers>` presses a key and captures at
  once what shows only for a moment, such as a toast, and `switcher [n]` holds
  Ctrl and presses Tab, once or `n` times, captures, and cancels with Esc.
  `confirm` reads the tree while Peek's Confirm shows and captures it after a
  second Esc, since it shows for a second. `window_width <points>` runs the
  rest of the line in a window that wide, and `menu_beside <identifier>
  <points>` right-clicks that far beside an element, such as on a blank part
  of the toolbar. `relaunched <options>` runs a state
  in Clair launched with `sidebar-state.sh`'s options, joined by commas, such
  as `--extensions` or `--spaces,3`, and the state after it relaunches Clair
  as it was.
- **A pixel may differ by 2 of 255** between two captures of the same thing,
  which the tool allows. What blinks, such as a caret, is captured twice.
- **The drop states** (`drop-…`) hold a dragged row over a place and let go
  where it began. Where the lifted row sits under the pointer varies by a few
  points between runs.
- **Don't edit `compare.sh` while it runs:** bash reads a script as it goes.
- **Animations aren't compared:** record them (`record.sh`).
- **`sidebar-state.sh`** also works alone, to look at a build in that state by
  hand. It seeds Local State (`clair.spaces`, `clair.pins`) in the throwaway
  profile, and makes the rename and the Today split by driving Clair, then
  relaunches it: after a rename in place, `main`'s sidebar stops showing hover
  until Clair is activated again, which also makes `rename` the last state.
  It also stops the text caret from blinking in the test copy: a caret fades
  as it blinks, so two captures of the same field could differ.
  `--favorites <n>` gives the profile 0 to 9 favorites in place of two (the
  third is a split), and `--no-hint` dismisses the "Drag to add Favorites"
  box. The `favorites-…` states relaunch Clair that way, and the state after
  them relaunches it as it was. `--extensions` loads and pins two
  extensions: `extensions/icon-badge`, which draws its own icon and has a
  coloured badge, and the runtime suite's `popup-badge`. `--more-extensions
  <n>` loads 1 to 40 more, unpinned, made on the fly with no icon and named
  "Probe extension 01" and on. `--insecure-host`
  makes `http://insecure.test:8765/` the page server, a page Clair marks not
  secure (localhost counts as secure); Chromium then shows a bar about the
  switch above every page, which is why only the states that need it use it.
  `--music-host` makes `http://music.apple.com:8765/` and
  `http://open.spotify.com:8765/` the page server as well, with the same bar,
  so `pages/media.html` plays on a music site and shows the notes
  (add-sidebar-media-player). `music.youtube.com` and `soundcloud.com` can't
  be mapped: Chromium loads them over HTTPS only, which the page server
  doesn't speak.
  `--spaces <n>` gives the profile 1 to 20 Spaces in place of two; from the
  third on they have no icon, so their switcher items are dots, and twenty
  are more than the switcher has room for, so it scrolls.
  `--nested-folders` has "Mail" and "Docs" pinned alone, "Docs" holding a tab
  and a folder in a folder down to the seventh, the deepest, which holds a tab.
  `--camera` gives Clair a fake camera, which macOS doesn't ask about, and
  allows it for the page server, so `pages/camera.html` keeps the camera
  and its tab records. `--microphone` does the same for the microphone and
  `pages/mic.html`, though macOS asks, on the owner's screen, whether the
  test copy may use the microphone, and may ask again after the copy is
  rebuilt: the scripted states use the camera. Either page, given `?stop=<s>`,
  stops using its device that many seconds after it started, and given
  `?leave=<s>`, goes to another page then, which a tab in the background
  does too.
  `--many-tabs` adds twelve Today tabs, so the list scrolls and the line
  above the footer shows. `--guest` opens the Today tabs in a guest window
  instead, which has no Spaces, pinned tabs or favorites (Chromium's `--guest`
  switch). `--automation` launches Clair as automated test software
  (Chromium's `--enable-automation`), which shows an infobar saying so above
  every page. `--download running` starts a download that the
  page server holds at 50%, `--download done` one that has finished and
  that no one has looked at yet, and `--download failed` one whose
  connection the server closes halfway; downloads go to
  `build/probe/downloads/`.
  `--update complete` shows the "Update Complete!" card, by saying an older
  version ran last. `--update waiting` shows the pill of an update that
  waits to install. That update is real: it needs `--app`, and launches a
  copy of that app under `build/probe/update/` that trusts the test-only key
  (`tests/runtime/update-key/`) and reads a test feed from the page server
  (`CLAIR_TEST_FEED_URL`). Sparkle downloads and unpacks the update, a test
  copy of Clair with a newer version, which takes up to a minute. Quitting
  the copy installs that update into the copy, never into the app itself.
- **Sound** goes to no device (`--disable-audio-output`): a real one makes
  macOS ask whether Clair may use the microphone, for each new build. A tab
  that never showed loads no sound, so the state shows it once.

## Clair's preferences

The test copy shares the owner's Clair's preferences, one domain per user
whatever the checkout or work directory. So the scripts that change them
(`compare.sh`, `resize-walk.sh`, `sidebar-state.sh`, `launch-clair.sh` and
`preferences.sh`) take one lock, `~/Library/Caches/clair-probe/preferences.lock`,
for as long as they run; a second one started meanwhile stops at once,
saying another changes them. A script run by one that holds the lock runs
under it.

`compare.sh` and `resize-walk.sh` save Clair's preferences as they start, in
`~/Library/Caches/clair-probe/preferences.plist`, and put them back and
remove the copy as they end. A copy still there was left by a run that
didn't finish. It holds the preferences from before that run, but Clair may
have been used since, so the next run stops on it until the owner decides,
with `preferences.sh`:

```
tests/probe/preferences.sh status     # is a copy waiting, from which run
tests/probe/preferences.sh restore    # put it back over the preferences as they are
tests/probe/preferences.sh discard    # keep the preferences; set the copy aside
```

Restore when nothing was changed in Clair by hand since the run stopped, so
the preferences still hold its test settings; otherwise discard, and set the
test settings right by hand. A discarded copy stays beside the lock as
`preferences.plist.discarded-<time>`.

## Traps

- **zsh**: see the top. A crashed probe used to leave a stale command file;
  `probe.sh start` clears it.
- **A stray Clair and a keychain prompt**: if one appears, quit that copy and
  Deny the leftover prompt:
  `osascript -e 'tell application "System Events" to tell process "SecurityAgent" to click button "Deny" of window 1'`.
- **The probe stops** when the app it's attached to quits or relaunches, or
  when macOS withdraws UI-testing authorization ("Not authorized for
  performing UI testing actions"). `probe.sh start` again.
- **Spaces**: `activate` can switch to the app's Space; record only after it
  settles, or the recording shows the owner's other windows. Record with
  `-R`: `screencapture -v -l` adds the window's shadow and scales the frame.
- **Clicks during a recording**: `record.sh` takes a second or two to start,
  and on the owner's Mac, clicks and keys sent while it records may not reach
  the app at all, in Clair and in `main`'s build alike. Check the frames show
  the change before you compare them. For an animation that's short or hard
  to catch, build a throwaway copy with its duration made long, and take
  screenshots partway through instead.
- **Arc's windows**: the owner's blank test window is a
  `standaloneBrowserWindow`. Shift+click inside a Peek there opens the link as
  a tab in the owner's main window (their Personal space): close it there
  afterwards. Cmd+W on a blank window's last tab closes the window. A drag
  that misses Arc's sidebar edge moves the window.
- **Arc's Developer Mode**: with Arc's toolbar on (⇧⌘D), `localhost`
  pages, so `serve.sh`'s, show Arc's striped Developer Mode toolbar, with
  the full URL and developer tools, in place of the normal one. To compare
  with Arc's normal toolbar, use a public site.
- **Cmd+T in Dia**: the new tab doesn't take Cmd+L, so a following
  `key l cmd` and `type` load the URL in the tab that was showing, which
  may be the owner's. Then a closing Cmd+W closes that tab, not yours.
  Check which tab is selected in a screenshot before navigating or closing.
- **Drags in Clair and Arc**: the probe's `drag` is XCUITest's held click and
  drag (`click(forDuration:thenDragTo:…)`), which Clair takes as the mouse's
  own drag: a row moved in the list or dropped on the page. XCUITest's
  `press(forDuration:thenDragTo:)`, which it used before, reached Clair with
  no events at all. Arc takes real mouse drags from `build/probe/bin/drag`
  (a tab dragged onto the page, into a folder), and whether it takes the
  probe's isn't checked. To drag with the mouse's own events:
  `build/probe/bin/drag x1 y1 x2 y2`, in screen points, after `activate`.
  More points after the first two make it pass through each, so a drag can go
  somewhere and back, and an odd last number is how long it holds before
  letting go (0.3 s by default): with `drag … 2` in the background, a
  `screencapture -C` 1.5 s later shows the drag in progress, pointer
  included. With `shots:<dir>:<x,y,w,h>` as its first argument it stops at
  each point after the first and captures that screen rectangle with the
  button down, so a path that crosses a row in small steps shows the drop
  feedback at each place; end where it began and nothing is dropped. It moves
  the real pointer and needs the shell to have permission
  to post events. The XCUITest runner has no such permission, so the probe
  can't do this itself.
- **A window that isn't key** takes a real press as a drag of the window: after
  moving or resizing Arc's window from a script, click in it once before
  `build/probe/bin/drag`, or the drag moves the window (and macOS may tile it at
  the screen's top) instead of the row.
- **A drag that reflows the list**, as one that opens the favorites drop zone,
  moves the row it began on. A path that ends "where it began" then drops
  somewhere else: end it on the row's place as the list stands during the drag.
- **A full-screen sidebar** stays in its darker material while the probe
  drives Clair, so hover flicker doesn't show; reproduce pointer bugs with
  real `CGEvent` mouse moves instead.
- **Clair's green button** is `XCUIIdentifierFullScreenWindow` in the tree,
  not `ZoomWindow`.
- **A dialog becomes the main window.** While a page's alert or another
  Views dialog shows, `app.windows.firstMatch` is that dialog, so the probe's
  coordinates (and `click-element.sh`'s) start at its corner, and its `hover`
  doesn't bring up a sidebar row's close button. Use `build/probe/bin/mouse
  move|click x y` in screen points instead.
- **Modifier clicks in Arc**: Arc's sidebar takes `build/probe/bin/mouse click
  <x> <y> cmd` and `… shift` as Cmd+click and Shift+click, and `mouse
  rightclick <x> <y>` opens a row's menu. They move the real pointer in the
  owner's own Arc, by fixed coordinates: read `mouse where` before each step
  and stop when it isn't where the last step left it, since the owner moving
  the mouse, or switching Space, puts the next click on another row.
- **Held modifiers**: the probe's `key` releases its modifiers after each key,
  so it can't hold Ctrl across Tabs for the tab switcher. Use
  `build/probe/bin/keys` after `activate`, for example
  `keys ctrldown tab sleep:0.5 shot:build/probe/s.png:0,30,963,976 tab ctrlup`:
  `shot:` captures a screen rectangle in points while Ctrl is still held, and
  the tool lets go of Ctrl and Shift at the end. Arc takes these events.
- **Read a frame before clicking**: a button can disappear after the click,
  failing a later query.
- **The emoji picker takes typing.** A field that opens macOS's emoji picker,
  such as a Space's icon field, loses keys to it while it's open, as its
  search field: `type`, `paste` and Return go to the picker. Send
  `key escape` once to close it; the field keeps editing.
- **The probe shares Clair's defaults**: the test copy uses the bundle ID's
  user defaults domain (sidebar width and state), as an installed Clair does.
