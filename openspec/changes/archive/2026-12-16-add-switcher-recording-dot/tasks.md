# Tasks

## 1. The dot's second size

- [x] 1.1 Give `RecordingDotView` a `Style` (design D1), `.tab` as the default and `.card` with the 20 pt disc, the 14 pt core, the shadows of both and no tooltip; verify with unit tests of each style's intrinsic size, core frame, corner radii, shadow and tooltip, that both have the same pulse and phase and neither pulses under Reduce Motion, and that the existing `RecordingDotTests` pass unchanged

## 2. The card

- [x] 2.1 Add `isRecording` to `SwitcherCard`, set by `make(_:in:)` (design D3, D5); verify with unit tests for the camera, the microphone, screen capture alone, a recording Peek, and a split whose leading page, trailing page, both or neither record
- [x] 2.2 Show the dot on `TabSwitcherCardView` (design D4), with its inset in `SwitcherLayout`; verify with unit tests that its centre is 4 pt in from the preview's leading and top edges, that the preview, the label, the card and the panel have the same frames with and without it, that a click on it finds its card, and with `expectSoundLayout(of:sizes:)` for a panel of one card and of five
- [x] 2.3 Add the observation test: change the model's cards and find the dot shown and hidden after a layout pass with nothing telling it, on a card view that's kept; verify it passes
- [x] 2.4 Set the card's accessibility value (design D6) and extend the string's translators' comment to the switcher, syncing the catalog; verify with a unit test of the value with and without the dot, that the label is the title alone, and with `scripts/check-localization.sh`
- [x] 2.5 Update `docs/native-window.md` where it describes the switcher's cards or the recording dot, and add the Changie fragment (`changie new`); verify `openspec validate --all --strict` and the merge gate's Changie check pass

## 3. Checks against the window and Arc

- [x] 3.1 Add states to `compare.sh`'s `recording` group for the switcher with a recording card that is selected, one that isn't, and a recording split's, and document them in `tests/probe/README.md` if it lists the group's states; verify they run in Light and Dark Mode, and put their pixel report in the pull request with that of the existing `panel-switcher-five` and `recording-row`, which must not change
- [x] 3.2 Capture the card's dot in the test copy with `tests/probe/record.sh`, opening the switcher twice, and compare its size, place and shadow with `arc-reference/README.md`; verify the size and place are within 1 px, the shadows look the same beside Arc's crops, and the dot pulses on both openings, in step with the sidebar's, and note the result in the pull request
- [x] 3.3 Run `scripts/engine/engine-key.sh` on the branch and on `main`; verify the key is the same

## Workflow follow-up

- The owner reviews this plan in a draft pull request before any task starts.
- Before the pull request is marked ready, tick the tasks, sync the delta spec and archive the change, all in that pull request.
