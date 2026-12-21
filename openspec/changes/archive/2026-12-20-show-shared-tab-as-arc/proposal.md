# Proposal

## Why

Sharing a tab in a video call, such as Google Meet, ended as soon as it started. Chromium puts a bar on every tab while a tab is shared, and stops sharing when the shared tab's bar goes. Clair's window can't show that kind of bar, so it dismissed it. Arc shows no bar: it marks the shared tab with its recording dot and a pulsing yellow border around the page.

## What Changes

- Sharing a tab works. Chromium's bar stays on the tabs without being shown.
- The shared tab shows the recording dot wherever a tab that uses the camera or the microphone does: its row, its favorite's tile, its split's chip and its card in the tab switcher. Its tooltip and VoiceOver label read "This tab is being shared".
- The card that shows the shared tab has a yellow border whose width pulses, as in Arc: a split's pane and a Peek's card too. With Reduce Motion on, it doesn't pulse. Page full screen has none.
- The shared tab no longer shows the screen-sharing indicator in the URL field and the toolbar. The tab that shares still does.
- A closed folder keeps a shared tab listed, as it does one that records.

Not in this change: a way to stop sharing, or to share another tab instead, from Clair's own window. The page that shares has them, as in Arc.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `browser-window`: sharing a tab, its border, and the bar that isn't shown.
- `sidebar`: the recording dot on a shared tab, what it says, and which tab shows the screen-sharing indicator.
- `favorites`, `split-view`, `tab-switcher`: the recording dot on a shared tab.
- `tab-folders`: a closed folder keeps a shared tab listed.

## Impact

- `native/ClairHost.h`: `ClairTabIndicators` gains a bit for a tab that's shared.
- `engine/overlay`: `clair_space_tabs.mm` sets the bit and leaves Chromium's tab-sharing infobar alone. The engine key changes; no patch does.
- `native/ClairUI`: a new `SharedTabBorderView`, the cards that hold it, `RecordingDotView` and what shows it, and one new string.
- Unit tests, a runtime test that shares a tab, and a probe page that shares the screen.
- A Changie fragment, since the change is user-facing.
