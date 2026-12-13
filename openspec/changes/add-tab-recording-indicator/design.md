# Design

## Context

See `proposal.md` for why. What shapes the approach:

- The engine already gives every tab its `ClairTabIndicators` (`native/ClairHost.h`), computed from Chromium's capture indicator for any tab, active or not, and sends the tab again when Chromium reports a change to it. `ClairUI` reads the camera and microphone bits only for the active tab's URL field and toolbar.
- `URLFieldView.indicatorSymbols` is the one list of indicators, read by the URL field, `PageToolbar` and `PageHeaderView`. `AnchorResolver` already sends a popover whose indicator isn't shown to the site-controls button.
- Tab rows are cells of the tab list (`TabCell`, `PinCell`, `SplitCell`), which read a tab's state as they lay out (`TabRowState`), and a favorite is a `FavoriteTileView`. A row's favicon frame starts 9 pt into its pill, the same place as Arc's.
- The window's layout and observation rules (ADR 005) apply: constraints made once, the model read in a layout pass, animation only as a layer animation.
- `arc-reference/README.md` has Arc's measurements.

## Goals / Non-Goals

**Goals:**

- One dot view, used by rows, split chips and favorite tiles, that matches Arc's dot in size, place and pulse.
- No engine change, so no engine build.

**Non-Goals:**

- A dot for a tab whose Peek records. The row reads its tab's indicators only; a Peek's capture shows nowhere today either.
- A dot on the tab switcher's cards or in the command bar's tab rows.
- Removing `ClairTabIndicatorsLocation`, or the bridge's route from an indicator to its permission controls, from the engine.

## Decisions

### D1. One `RecordingDotView`, drawn with two layers

A small `NSView` with an 8 × 8 pt `intrinsicContentSize`: its own layer is the white disc, and a 6 pt sublayer, centred, is the red core. The colours are fixed, white and sRGB (255, 27, 26) as measured, and don't follow the appearance. Setting sublayer frames in the view's own bounds is one of the layout rules' exceptions.

It is an accessibility image whose label is the tooltip's text, with the identifier `clair.recordingDot`. It takes no clicks (`hitTest` returns nil for it), so the row, chip or tile under it does.

*As built:* its tooltip is its own, not a tooltip rectangle its owner adds: AppKit's tooltips never show in Chromium's window, so Clair draws its own through `TooltipCenter`, which gives the tooltip to the innermost hovered view. The dot keeps a `HoverTracker`, which tracks the pointer whatever `hitTest` says, and reports to `TooltipCenter`, so its tooltip shows over its row's.

*Alternative:* a template image or an SF Symbol. Rejected: the ring must stay still while the core fades, which needs two layers anyway.

### D2. What shows the dot

A tab shows it when its indicators hold the camera or the microphone: one computed property on `TabIndicators`, `isRecording`, used everywhere. Screen capture and location aren't part of it.

### D3. The pulse is a layer animation on the core

A repeating, autoreversing `CABasicAnimation` of the core's `opacity`, from 1 to 0.36, 0.75 s each way with ease-in-ease-out timing, added when the view enters a window and removed when it leaves. Its `beginTime` is set back to a multiple of 1.5 s of the layer's clock, so every dot in every window pulses together, whenever it appeared.

With Reduce Motion on (`NSWorkspace`'s setting, injected as elsewhere so tests can set it), no animation is added, and the view follows the setting's change notification.

*Alternative:* a timer changing the alpha. Rejected: it would wake the app 60 times a second for each dot; Core Animation runs this in the render server.

### D4. Rows make room by a constraint's constant, set in layout

`TabListTitleCell` keeps one leading constraint for its favicon, made once. The cell reads `isRecording` from its tab's row state in its layout pass, as it reads the speaker's state, and sets the constant to 9 pt, or 23 pt with the dot, and the dot's `isHidden`. No animation group wraps the change, so nothing slides, as in Arc; the speaker's own slide is untouched. The dot is made the first time a row needs it, as the speaker is, 9 pt into the pill and centred on it, and comes first in the row's accessibility order.

The new numbers go in `Metrics.Row`: the dot's 8 pt size and the 6 pt from it to the favicon.

`SplitCell`'s chips do the same inside each chip, with the dot 5 pt into the chip and the favicon 6 pt after it, as measured in Arc. The dot resists compression at `.control`, as the favicon does, so the title is what truncates.

*As built:* a chip's dot lies in the row's box over the chip, anchored to it, as the chip's × does, so VoiceOver reads it among the row's elements, before its chip; the chip moves its icon in by its stack's leading inset, which it sets in `updateConstraints()`, where a stack view's insets change. And since the speaker's slide lays the row out inside its animation group, the speaker's change lays the row out first, so a dot that comes with the sound takes its place at once.

### D5. A tile overlays the dot

`FavoriteTileView` adds the dot above its content with two anchor constraints: its centre 10 pt from the tile's trailing and bottom edges. An overlap is what anchors are for under the layout rules. A favorited split's tile gets no dot, as in Arc.

### D6. The indicator list shrinks to screen sharing

The camera, microphone and location entries leave `URLFieldView.indicatorSymbols`, which removes their buttons from the URL field, the toolbar and the pane headers at once, with their three tooltips in the catalog. `AnchorResolver`'s list of indicators to look for stays: it finds no control for them and uses the site-controls button, which is the behaviour wanted for a permission popover that used to hang from one.

### D7. The engine stays as it is

`ClairHost.h` keeps all five bits. The location bit and the bridge's `showPageInfo` branches for the camera and the microphone lose their only caller in `ClairUI`, and stay as unused contract for now: removing them changes the engine key for no change in behaviour. A later change that touches the engine can drop them.

## Risks / Trade-offs

- [With the sidebar hidden, nothing in the window says a tab is recording.] → Accepted by the owner: macOS shows its own camera and microphone indicators in the menu bar.
- [The shortcut from an indicator to its permission's controls is gone.] → The site-controls button opens the Site Control Center, whose Site Info lists the permissions.
- [A dot that appears shifts a row's title under the pointer.] → It is what Arc does, and it happens only when capture starts or stops.
- [The engine may not send a background tab again when only its capture state changes.] → Task 1.2 checks this in the test copy before any view work; if it doesn't, the fix is in `clair_space_tabs.mm` and this change gains an engine build.

## Open Questions

- Dark Mode in Arc wasn't probed. The dot is specified as the same in both modes, so this only confirms the colours.
