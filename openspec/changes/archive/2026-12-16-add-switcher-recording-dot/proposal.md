# Proposal

## Why

The recording dot marks a tab that uses the camera or the microphone in the sidebar, but not in Ctrl+Tab's switcher, where the user picks a tab by its preview and may be looking for the one with the call. Arc shows the dot there too. `add-tab-recording-indicator` left the switcher's cards out.

## What Changes

- A card in the tab switcher shows the recording dot while its tab's page uses the camera, the microphone or both: a larger dot than the sidebar's, over the top-left corner of the card's preview, as in Arc. The preview, the favicon and the title keep their places.
- A split's card shows one dot, at the same corner, when either of its pages, or both, records.
- The dot pulses as the sidebar's does, in step with it, and stays still under Reduce Motion.
- VoiceOver reads "This tab is using your camera or microphone" with the card's title.

Not in this change: a dot for screen sharing or for a tab whose Peek records, which the sidebar doesn't show either; a tooltip on the card's dot; a dot in the command bar's tab rows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-switcher`: a card shows the recording dot, and VoiceOver reads it.

## Impact

- `native/ClairUI`: `RecordingDotView` (a second size), `SwitcherCard` and `SwitcherLayout` (`TabSwitcherLogic.swift`), `TabSwitcherCardView` (`TabSwitcher.swift`), and the translators' comment of the dot's string.
- `native/ClairUITests`: the dot's and the switcher's tests.
- `tests/probe/compare.sh`: new states for a recording card.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
