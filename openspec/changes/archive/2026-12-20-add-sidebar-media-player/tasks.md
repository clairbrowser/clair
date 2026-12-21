# Tasks

## 1. Groundwork

- [x] 1.1 Add `tests/probe/pages/media.html`: audio or video by `?kind=`, playing on a click or at once under the test copy's autoplay switch, with `?tracks=prev,next` registering those media session handlers and showing in its title which were called, and `?short` for a one-second sound; document it in `tests/probe/README.md`; verify each variant plays in the test copy, read over the DevTools protocol (the protocol can't call a media session handler, so the title's counts are verified in task 2.4, through the host's calls)
- [x] 1.2 Add `--music-host` to `tests/probe/sidebar-state.sh`, mapping `music.apple.com` and `open.spotify.com` to the page server as `--insecure-host` maps its host, documented in `tests/probe/README.md` (`music.youtube.com` can't be mapped: Chromium's HSTS preload list makes it HTTPS-only, and the page server speaks HTTP); verify `http://music.apple.com:8765/media.html` loads from the page server in the test copy
- [x] 1.3 Probe Arc for what `arc-reference/README.md` lists as not measured (corner radius, shadow, Dark Mode colours, a card's arrival and leaving, the title row's and the fan's opening, the × tooltip, and whether a dismissed card returns) and write the numbers there; if a dismissed card's return differs from `media-player`'s "Dismissing a card", stop and ask the author; verify the README's "Not measured yet" section is gone (a return after a pause in the background couldn't be probed in Arc; the return after showing the tab matches)
- [x] 1.4 Record Arc's notes at 60 fps on a card and on a favorite's tile with `tests/probe/record.sh` and write each note's path, size, opacity over time and the period into `arc-reference/README.md`; verify the numbers reproduce the recording within one frame when replayed in a scratch layer (not done: Arc's notes come at irregular intervals, and the owner asked on 2026-12-20 for a best effort rather than an exact copy, so the README has their ranges and Clair uses the average)

## 2. Contract and engine

- [x] 2.1 Add `mediaPlayback` and `mediaActions` to `ClairTab` and the four playback calls to `ClairHost` in `native/ClairHost.h` (design D1), with the fake host and fake browser in `native/ClairUITests`; verify `ClairUI` and its tests build
- [x] 2.2 Add the per-tab media session observer and the bridge's reporting and calls in `engine/overlay/chrome/browser/clair/` (design D2), with a patch only if the overlay's target needs the media session dependency; verify by pushing the branch and running `gh workflow run engine.yml -f ref=<branch>` to a published engine
- [ ] 2.3 Add a runtime test class `MediaPlayerTests` to `tests/runtime` and to a group in `.github/scripts/quality/runtime-test-group.sh`, with a media page in `tests/runtime/pages`: a background tab that plays reports playing, pause from the host pauses the page, and a one-second sound reports nothing; verify it passes in the quality checks, and compare the three groups' durations (unticked: the suite runs only on hosted runners, so this waits for the merge queue's quality checks; the class builds, and is in group 1, the shortest of the last run at 26 m 41 s against group 3's 32 m 33 s)
- [x] 2.4 In the test copy, open `media.html` as audio, as video, with tracks and as a short sound, and the same pages in Arc, and confirm from Clair's log that playback and actions are reported when Arc shows, updates and drops its card; if they differ, update `design.md` D2 and its risks before going on; verify the comparison is noted in the pull request

## 3. Which cards show

- [x] 3.1 Add the music-site list and its host match (design D4); verify with a unit test over each listed domain, a subdomain, a look-alike prefix and suffix, `www.youtube.com` and a URL without a host
- [x] 3.2 Add the cards' logic (design D3): which tabs have a card, their order, and dismissing and its reset; verify with unit tests for none, one and several tabs, the shown tab, a pane of the shown split, a tab in another Space, an incognito window, paused, closed, navigated away, dismissed then resumed, and dismissed then shown and left
- [x] 3.3 Record in the window's model when each tab's playback last started and its dismissed flag, driven by tab changes; verify with a unit test that feeds the model tab changes and reads the cards in order

## 4. The card and the stack

- [x] 4.1 Add `MediaPlayerCardView` (design D5) with its five buttons, the title row, the dimmed state, the six new strings with translators' comments and the reused mute tooltips, its accessibility labels and `clair.mediaPlayer.*` identifiers, and its numbers in `Metrics`; verify with `expectSoundLayout(of:sizes:)` at the 164 pt and the widest sidebar, at rest and hovered, a unit test of the accessibility order with a dimmed control, and `scripts/check-localization.sh`
- [x] 4.2 Add the card's observation test: change the tab's playback, actions, mute, title and favicon in the model and find the card updated after a layout pass with nothing telling it; verify it passes
- [x] 4.3 Add `MediaPlayerStackView` to `SidebarViewController` between the tab list and the banner's slot, with the edge of the card behind at rest, the fan under the pointer capped to the room there is, and the jump when the banner opens (design D5 and D6); verify with `expectSoundLayout(of:sizes:)` for none, one, two and nine cards at 500 × 300 and at the 164 pt sidebar, with and without the update pill and card, an observation test that adds and removes a card, and a test that the stack's frame has its final value in the same layout pass in which the banner's slot opens
- [x] 4.4 Wire the buttons to the host and the window's actions: play, pause, previous, next, mute, back to the tab (switching Space) and dismiss; verify with unit tests against the fake host that each click makes its one call for its own card's tab and that a dimmed button makes none
- [x] 4.5 Animate the title row, the fan, and a card's arrival and leaving with the durations from task 1.3, none under Reduce Motion; verify with unit tests of the animations' values in both Reduce Motion states
- [x] 4.6 Give the stack 8 pt above its topmost card and the overflow line at its top, and `UpdateBannerView` the same 8 pt above its pill or card, with the line owned by the topmost of the stack, the banner and the footer (design D5); verify with unit tests that the list's bottom is 8 pt above the card, and above the pill and each update card with no player, that exactly one line shows while the list overflows in each combination of card and banner, and none when it fits, and update the banner's existing layout tests for the new room

## 5. The notes

- [x] 5.1 Add `MusicNotesView` (design D7) with the path and timing from task 1.4, hidden from accessibility, taking no clicks, and showing nothing under Reduce Motion; verify with unit tests of the animation's values, both Reduce Motion states and that it takes no clicks
- [x] 5.2 Show the notes on a card for a music site while it plays and isn't under the pointer or fanned; verify with an observation test over playing, paused, hovered and a site off the list
- [x] 5.3 Show the notes on `FavoriteTileView` while its page plays on a music site, selected or not; verify with `expectSoundLayout(of:sizes:)` at the smallest and largest tile, an observation test, a test that the icon's frame is the same with and without the notes, and a test that a favorite that left for another site shows none

## 6. Docs and release notes

- [x] 6.1 Describe the player's slot, the stack and the notes in `docs/native-window.md` where it describes the sidebar's bottom views, and the media calls where it describes the contract; verify the docs name the same views and identifiers as the code
- [x] 6.2 Add the Changie fragment (`changie new`); verify the merge gate's Changie check passes

## 7. Checks against the window and Arc

- [x] 7.1 Add a `media` group to `tests/probe/compare.sh`: one card at rest, hovered, paused, with a control hovered and pressed, dimmed tracks, muted, two cards at rest and fanned, a card above the update pill and above the open update card, each of those and one card alone with a list that scrolls (the line and its 8 pt), a music site's card and a favorite's tile with notes (captured twice), in the narrow mode too; document it in `tests/probe/README.md`; verify `compare.sh --list` shows the group and the script passes `shellcheck` (the owner dropped the run and its pixel report on 2026-12-20: `main` has no player, so every state would be reported as new; the states haven't been run)
- [x] 7.2 Give `tests/probe/resize-walk.sh` a `--media` option that plays `media.html` in a background tab and fails a state whose tree lacks `clair.mediaPlayer` while the sidebar shows, documented in `tests/probe/README.md`; verify `resize-walk.sh --media --states shown,narrowest,widest,revealed` reports no fault
- [x] 7.3 Record the card, its hover, the fan, the notes and the update card's opening in the test copy with `tests/probe/record.sh` and compare with `arc-reference/README.md` in Light and Dark Mode; verify by eye against Arc's captures in Light Mode, and note the result in the pull request (the owner asked on 2026-12-20 for a best effort rather than an exact copy, so no frame-by-frame comparison was made)
- [x] 7.4 Run `scripts/engine/engine-key.sh` on the branch and confirm that key's engine is published before queueing the merge; verify the pull request's engine check passes

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request, once the tasks are ticked.
