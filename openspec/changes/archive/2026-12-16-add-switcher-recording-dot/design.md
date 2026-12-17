# Design

## Context

See `proposal.md` for why, and `arc-reference/README.md` for Arc's measurements. What shapes the approach:

- `RecordingDotView` draws the sidebar's dot, 8 pt with a 6 pt core, and holds its pulse, its phase shared with every other dot, its Reduce Motion handling and its tooltip. Its sizes are static.
- `TabIndicators.isRecording` (camera or microphone) is what shows the dot, and the engine already sends it for any tab.
- The switcher makes its `SwitcherCard`s once, as it opens. Titles and favicons don't change while it's open; only previews and the selection do.
- `TabSwitcherCardView` is one button for VoiceOver, without children. Its `SwitcherPreviewView` clips to rounded corners. The panel's clicks go through the switcher's mouse monitor, which finds the card by its frame.

## Goals / Non-Goals

**Goals:**

- One dot view for the sidebar and the switcher, with the same pulse.
- No engine change, so no engine build.

**Non-Goals:**

- Following a capture that starts or stops while the switcher is open (D3).
- Matching Arc's own pulse period in the switcher (D2).

## Decisions

### D1. `RecordingDotView` takes a style

The dot's sizes move to a small `Style`, given when it's made: `.tab`, the 8 pt disc with the 6 pt core and the tooltip, and `.card`, a 20 pt disc with a 14 pt core, a soft shadow and no tooltip. The colours, the pulse and the label stay shared. The sidebar's callers keep `.tab` as the default, so nothing there changes.

The disc and the core each cast a faint shadow, a little downward, as in Arc: the disc's on the card, and the core's on the white ring, fading with the core since it's the same layer's. Both are the layers' own, with shadow paths. Their values were fitted to the profiles of Arc's crop, checked against Clair's own captures: the disc's is 20 % black, 2 pt radius, 1 pt down, and the core's is fainter and tighter, 12 %, 1 pt and 1 pt. Arc's were measured from a compressed recording, so they're within about 1 % of it rather than exact.

*Alternative:* scale the 8 pt dot up. Rejected: the proportions differ (a 1 pt ring would become 2.5 pt, and Arc's is 3 pt), and the sidebar's has no shadow.

*Alternative:* a second view for the card. Rejected: it would repeat the pulse, its phase and the Reduce Motion handling.

### D2. Clair's pulse, not Arc's switcher's

Arc's dot pulses every 1.4 s in every recording of its switcher, against the 1.5 s measured in its sidebar, and fades to the same 0.36. Clair keeps 1.5 s and 0.36 in both (the owner's decision, 2026-12-16), so a tab's two dots, which can show at once, pulse in step.

### D3. The card carries whether it records, set as the switcher opens

`SwitcherCard` gains `isRecording`, which `make(_:in:)` sets from its tab's indicators, or, for a split, from either pane's. It's set when the switcher opens, as the title and the favicons are, and the panel is open only while Ctrl is held.

A Peek's capture isn't counted, as on the tab's row.

*Alternative:* remake the cards when a tab changes. Rejected: it adds an update path for the seconds the panel shows, and the dot would be the only part of a card to follow it.

### D4. The card overlays the dot on the preview's corner

`TabSwitcherCardView` adds the dot above its preview and border, with two anchor constraints made once: its centre 4 pt in from the preview's leading and top edges. An overlap is what anchors are for under ADR 005. It can't go in `SwitcherPreviewView`, which would clip the 6 pt that overhang. `show(_:previews:isSelected:)` sets its `isHidden`. The inset goes in `SwitcherLayout`.

The disc stays inside the card, 6 pt from its highlight's edges, so the card's size, the panel's size and the click test don't change, and no neighbour is overlapped.

In a right-to-left language the corner follows the leading edge, as the rest of the card does.

### D5. A split gets one dot, on the card's corner

One dot whichever pane records (the owner's decision, 2026-12-16). The switcher chooses the split as a whole, and a dot for the trailing pane would otherwise sit in the middle of the preview. What Arc does for a split wasn't observed.

### D6. VoiceOver reads it as the card's value

The card's accessibility value is `RecordingDotView.label` while it shows the dot, and nil otherwise. The label stays the title, which the runtime suite reads, and no new string is needed. The string's comment for translators, which speaks only of the sidebar, gains the switcher. The dot isn't an element of its own there: the card, a button, has no children.

*Alternative:* join the title and the text in the label. Rejected: the localization rules forbid sentences joined from pieces.

## Risks / Trade-offs

- [The dot covers the corner of the preview, where many pages have their logo.] → It's what Arc does, and the favicon and the title below identify the page.
- [A capture that starts or stops while Ctrl is held shows only at the next opening.] → Accepted: the sidebar's dot is live, and the panel is open for seconds.
- [A white ring on a white page in Light Mode has little contrast.] → The shadow outlines it, and the red core shows on any page.
- [The pulse could start late, or not at all, in a panel that's hidden and shown again.] → The pulse is added once the view is in a window, which the panel's stays in. A task checks it on the second opening.

## Open Questions

- A split's card wasn't seen in Arc. The owner chose its dot (D5), so seeing it would only tell whether Clair differs.
