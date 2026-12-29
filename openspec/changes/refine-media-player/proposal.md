## Why

The sidebar's media player shows a card for every tab that ever played something, even one the user paused and left, brings a card to the front each time its media resumes, and drops one the moment a track ends, although the next one often follows. Its cards also come and go in one frame, and the title is the one part of an open card that does nothing.

## What Changes

- Only a tab left playing, or that starts out of sight, gets a card. One left with its media paused gets none.
- When a tab's media ends, its card shows as paused and goes 2.5 seconds later, unless the page plays something else by then.
- The stack keeps its order: the tab whose media started last is in front, and resuming one doesn't move it.
- At rest, the stack shows the edges of up to two more cards, each 7 points above the one before it.
- Clicking a card's title goes back to its tab.
- Cards fade in over 0.2 seconds and out over 0.15. One card and several open and close in the same 0.2 seconds, faster at the start, and the title row fades on its own time.
- The cards' corners are 6 points.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `media-player`: which tabs have a card, when it goes, the stack's order and look at rest, the title's click, and the cards' motion.

## Impact

- `ClairUI` only: `MediaPlayerLogic.swift`, `MediaPlayerViews.swift` and `Metrics.MediaPlayer`. No engine input changes.
- The runtime test of the player gains a step for media that ends.
