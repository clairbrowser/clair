# Proposal

## Why

A split's panes jump where the rest of the window moves, a pane can shrink to nothing as the window narrows, and a tab dragged over the page doesn't say what dropping it does. In Dark Mode the focused pane is told apart by its ring alone.

## What Changes

- The focused pane has a soft white glow around its ring in Dark Mode.
- The drop zone over a half of the page says "Add Left Split" or "Add Right Split" in a capsule.
- Over a split, the pane a drop would replace takes the focused pane's ring, in place of a drop zone laid over it.
- The first 40 points of the page beside the docked sidebar take no drop.
- The card a dragged tab turns into has rounder corners.
- Swapped panes slide to their new places.
- As the window narrows, each page keeps 210 points, taken from the wider pane, and the panes are equal where two such pages don't fit.
- The divider snaps to equal panes within 12 points of the centre, not 20, and a double-click slides it there with no bounce.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `split-view`: the changes above.

## Impact

`ClairUI` alone: the panes' split view, the pane's card, the page area's drop zone and the split's rules, with two new strings. No engine change.
