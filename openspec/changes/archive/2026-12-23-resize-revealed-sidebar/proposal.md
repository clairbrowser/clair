# Proposal

## Why

A user who keeps the sidebar hidden, and uses it revealed over the page, can't change its width there: the edge that resizes the sidebar exists only while the sidebar is docked. To resize it they have to show the sidebar, drag its edge and hide it again. Dia lets the revealed sidebar be resized where it is, and Arc did too.

## What Changes

- The hidden sidebar, while it's revealed over the page, can be resized by dragging its trailing edge, where the resize pointer shows, between the same limits as the docked sidebar's, and never wider than leaves the page its minimum.
- A double-click on that edge sets the default width, as on the docked sidebar's.
- The width chosen there is the sidebar's width from then on: at the next reveal, once it's docked again, and in new windows.
- The revealed sidebar stays for as long as its edge is being dragged, wherever the pointer goes. When the drag ends it stays or slides out by where the pointer is, as after any move.

Not in this change: closing the sidebar by dragging its edge far inwards, as Dia does (no drag hides Clair's sidebar), and an animation of the reset.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: the revealed sidebar's edge resizes it and resets its width; a revealed sidebar stays while its edge is dragged.

## Impact

- `native/ClairUI`: `BrowserRootViewController.swift` (the revealed panel's edge and its drag), `BrowserSplitViewController.swift` (the limits and the stored width, shared with the docked edge), `SidebarRevealController.swift` (holding the reveal during a drag).
- `native/ClairUITests`: `SidebarPaneTests`.
- `docs/native-window.md`: the map of the window names the new edge.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
