# Proposal

## Why

A page that uses the camera or the microphone shows only in the URL field or the toolbar, and only for the active tab: a background tab that records looks like any other row. Arc marks the tab itself with a pulsing red dot, which shows which tab is recording wherever it is in the sidebar.

## What Changes

- A tab whose page uses the camera, the microphone or both shows a recording dot on its row, left of its favicon: a red core that pulses inside a steady white ring, the same in Light and Dark Mode. The favicon and title sit further right while it shows, without a slide, as in Arc.
- A favorite whose page records shows the same dot at the bottom-trailing corner of its tile.
- A split's row shows the dot in the chip of the page that records. A favorited split's tile shows none, as in Arc.
- The dot's tooltip and VoiceOver label read "This tab is using your camera or microphone". It isn't a button.
- With Reduce Motion on, the dot shows without pulsing.
- **BREAKING** The camera, microphone and location indicators leave the URL field, the page toolbar and a split's pane headers, with their shortcut to that permission's controls. macOS's own indicator in the menu bar still shows capture, and the Site Control Center still opens the site's permissions. The screen-sharing indicator stays as it is.

Not in this change: a dot for a tab whose Peek records, for screen sharing, or on the tab switcher's cards.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: the URL field's indicators become the screen-sharing indicator alone, and tab rows gain the recording dot.
- `favorites`: a favorite's tile shows the recording dot.
- `split-view`: a split's row shows the recording dot in the chip of the page that records, and a favorited split's tile shows none.
- `page-toolbar`: the toolbar's trailing controls are described with the screen-sharing indicator, the only one left.

## Impact

- `native/ClairUI`: `URLFieldView.indicatorSymbols` (shared with `PageHeaderView` and `PageToolbar`), the tab list's cells (`TabCell`, `PinCell`, `SplitCell`), `FavoriteTileView`, `Metrics`, a new dot view, and `Localizable.xcstrings` (three tooltips removed, one added).
- `native/ClairUITests`: the toolbar, URL field and sidebar tests that use the camera indicator, and new layout and observation tests.
- `tests/probe`: a microphone page, the `toolbar-camera` state of `compare.sh`, and new states for the dot.
- No change to `native/ClairHost.h` or `engine/`: `ClairTabIndicators` keeps its bits, which the dot reads, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
