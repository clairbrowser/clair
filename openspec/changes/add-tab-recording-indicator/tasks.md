# Tasks

## 1. Groundwork

- [ ] 1.1 Add `tests/probe/pages/mic.html`, which keeps the microphone, and a `--microphone` option to `tests/probe/sidebar-state.sh` beside `--camera` (fake device, allowed for the page server), documented in `tests/probe/README.md`; verify the page reads "On" in the test copy
- [ ] 1.2 In the test copy, open `camera.html` and `mic.html` in background tabs and confirm from Clair's log or a debugger that `ClairUI` receives each tab with its camera or microphone bit when capture starts, and without it both when the page stops its stream without navigating and when the tab navigates away; if it doesn't, stop and update `design.md` (D7 and the risks) before going on
- [ ] 1.3 Add `TabIndicators.isRecording` (camera or microphone) with a unit test over every combination of bits

## 2. The dot

- [ ] 2.1 Add `RecordingDotView` (design D1): the 8 pt white disc, the 6 pt red core, the fixed colours, the accessibility label and identifier, and the new string "This tab is using your camera or microphone" in `Localizable.xcstrings` with its translator comment; verify with a unit test of its intrinsic size, layers, label and that it takes no clicks, and with `scripts/check-localization.sh`
- [ ] 2.2 Add the pulse (design D3): 1 to 0.36 and back in 1.5 s, in phase across dots, none under Reduce Motion, following the setting's changes; verify with unit tests of the animation's values, its begin time for two dots added at different times, and both Reduce Motion states

## 3. Tab rows

- [ ] 3.1 Show the dot on `TabCell` and `PinCell` rows and make room for it (design D4), with the numbers in `Metrics.Row`; verify with `expectSoundLayout(of:sizes:)` at the narrowest and widest sidebar, with and without the speaker, and a test that the favicon and title are 14 pt further in
- [ ] 3.2 Add the observation test: change a tab's indicators in the model and find the row showing and hiding the dot after a layout pass with nothing telling it, with no animation on the favicon's constraint
- [ ] 3.3 Add the dot's tooltip on the row and its place in the row's accessibility order, before the favicon; verify with a unit test of the order and the tooltip's text
- [ ] 3.4 Show the dot in a split row's chips (`SplitCell`), each chip for its own page; verify with layout and observation tests as in 3.1 and 3.2, for the leading chip, the trailing chip and both

## 4. Favorite tiles

- [ ] 4.1 Show the dot on `FavoriteTileView`, its centre 10 pt from the trailing and bottom edges (design D5), with its tooltip; verify with `expectSoundLayout(of:sizes:)` at the smallest and largest tile, an observation test, and a test that the icon's frame is the same with and without the dot
- [ ] 4.2 Add a test that a favorited split's tile shows no dot while either of its pages records; verify it passes

## 5. Removing the indicators

- [ ] 5.1 Remove the camera, microphone and location entries from `URLFieldView.indicatorSymbols` and their three strings from the catalog (design D6); update the URL field, toolbar, pane header and anchor tests that use the camera indicator to use screen sharing, and add tests that a tab with the camera, microphone and location bits shows no indicator in the URL field or the toolbar and that a popover for those indicators anchors to the site-controls button; verify `ClairUI`'s unit tests and `scripts/check-localization.sh` pass
- [ ] 5.2 Update `docs/native-window.md` where it describes the indicators and the tab rows, and add the Changie fragment (`changie new`); verify the merge gate's Changie check passes

## 6. Checks against the window and Arc

- [ ] 6.1 In `tests/probe/compare.sh`, replace the `toolbar-camera` state with states for a Today row recording, selected and not, with the speaker, a pinned row, a split row, a favorite's tile and a favorited split's tile, in a new `recording` group, and document it in `tests/probe/README.md`; verify `compare.sh --group recording` runs and put its pixel report in the pull request
- [ ] 6.2 Give `tests/probe/resize-walk.sh` a `--recording` option, documented in `tests/probe/README.md`: it passes `--camera` to `sidebar-state.sh`, opens `camera.html` in the launched copy, and fails a state whose tree lacks `clair.recordingDot` while the sidebar shows; verify `resize-walk.sh --recording --states shown` passes with the dot and fails with task 3.1's dot hidden by hand
- [ ] 6.3 Run `tests/probe/resize-walk.sh --recording --states shown,widest,toolbar,split` and verify it reports no fault
- [ ] 6.4 Record the dot in the test copy with `tests/probe/record.sh` and compare its size, place, colours and pulse with `arc-reference/README.md`, in Light and Dark Mode; verify each is within 1 px and the period within one frame, and note the result in the pull request
- [ ] 6.5 Run `scripts/engine/engine-key.sh` on the branch and on `main` and verify the key is the same

## Workflow follow-up

- After the implementation pull request merges, one docs-only pull request ticks the remaining tasks, syncs the delta specs and archives the change.
