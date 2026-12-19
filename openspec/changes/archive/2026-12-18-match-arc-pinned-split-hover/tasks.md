# Tasks

## 1. The pinned split row

- [x] 1.1 Give every chip but the last its share of the pill and let the last take the rest (design D1); verify with a `TabListRowLayoutTests` test that the row's button narrows the trailing chip alone, by the button and its gap, and that the row comes back as it was
- [x] 1.2 Draw no title in a chip without room for an ellipsis (design D2); verify with a test that the trailing chip of a 178-point row, recording, shows its dot and no title under the pointer, and its title again after
- [x] 1.3 Show a split's row hovered through `showHover(_:)` in the unit tests (design D3); verify `aSplitsRowIsSound`, `theDeepestRowsAreSound` and `aRecordingSplitsRowIsSound` pass with the button showing
- [x] 1.4 Add a `NamedSplitTests` test that a named split whose page records shows no dot; verify it passes

## 2. The row away from its pinned URL

- [x] 2.1 Fill a hovered row that isn't selected only after its icon, without its "/", and hide the row's button under Back to Pinned URL (design D4, `PinCell.HoverLook`); verify with a `TabListRowLayoutTests` test of each case
- [x] 2.2 Make Back to Pinned URL the pill's leading 36 points, tinted with a straight edge on the selected row, and the "/" medium; verify the button's frame in `aRecordingPinsBackButtonLeavesTheDotUncovered` and its press in `TabListPressTests`
- [x] 2.3 Add the `pin-away-row-hover`, `pin-away-behind`, `pin-away-behind-hover` and `pin-away-behind-back` states to `tests/probe/compare.sh`; run them with `pin-open-hover,pin-away,pin-away-hover,recording-pin` in every mode, compare them with `arc-reference/`, and put the report in the pull request

- [x] 2.4 Slide the title and fade the line in an animation group (design D5); verify with the line's test that an animated show leaves the line there and a plain hide ends it
- [x] 2.5 Darken Back to Pinned URL while the mouse is down, with the measured fills in both modes; verify by hand in the test copy, Light and Dark
- [x] 2.6 End a hovered row's title at its button's frame and draw the − 13 points across (design D6); verify the row suites pass and measure the − in a capture

## 3. Checks

- [x] 3.1 Add the `recording-pinSplit` and `recording-pinSplit-hover` states to `tests/probe/compare.sh`'s `recording` group, in light, dark and narrow, and to `tests/probe/README.md`
- [x] 3.2 Run `tests/probe/compare.sh --states pinSplit-shown,pinSplit-hover,hover-pinSplit,split-hover,recording-split,recording-pinSplit,recording-pinSplit-hover` in every mode; verify only the hovered pinned split's row changed, compare it with `arc-reference/`, and put the report in the pull request
- [x] 3.3 Run `tests/probe/resize-walk.sh --recording --states shown,split`; verify it reports no layout fault
- [x] 3.4 Update `docs/native-window.md` where it describes a split's chips, and add the Changie fragment
