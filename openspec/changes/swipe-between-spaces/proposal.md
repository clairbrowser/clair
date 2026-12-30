# Proposal

## Why

Clair switches Spaces from the footer, the Spaces menu and the keyboard, but not by the gesture people coming from Arc use most: two fingers sideways over the sidebar. Without it, switching never feels direct, with the Space moving under the fingers.

## What Changes

- Swiping sideways with two fingers anywhere on the sidebar, docked or revealed, moves the Space's header and list with the fingers and brings the neighbouring Space's in beside them.
- Letting go past halfway, or with a flick, switches to that Space; otherwise it springs back. One swipe moves one Space at most.
- Before the first Space and after the last, the content resists and springs back. A swipe never wraps around, as Next and Previous Space do, and never opens the New Space form.
- A strip of Spaces that scrolls keeps sideways scrolling for itself. Swiping over the page still goes back and forward.
- With Reduce Motion on, nothing follows the fingers, and the Space changes at once as they lift.
- The Space that slides out keeps its scroll position after a swipe, and its own pinned section's collapse in every slide: today it takes the new Space's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spaces`: a swipe over the sidebar becomes a way to switch Spaces, with rules for following the fingers, letting go, the ends of the list and where it applies.

## Impact

- `ClairUI` only: the Space pager, the sidebar's root, the window's model and its handling of a Space change. No patch, overlay or `ClairHost.h` change, so no engine build.
- No new text, setting or stored data.
