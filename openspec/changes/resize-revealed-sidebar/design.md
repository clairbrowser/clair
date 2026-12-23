# Design

## Context

The docked sidebar is the first item of the window's split view, and its divider's 6-point grip resizes it (`BrowserSplitViewController`, adopt-idiomatic-appkit-window D3). While the sidebar is hidden, `BrowserRootViewController` moves it into `RevealedSidebarPanel`, a view of the root's, 5 points in from the window's edges, when `SidebarRevealController` reveals it. The panel has no divider: its width is a constraint at the chosen width's priority, which follows `model.sidebar.width`, under one just below required that leaves the page its minimum, and a required one at the sidebar's least width. `SidebarRevealController` hides the sidebar when the pointer leaves a tracking area that reaches 75 points past the panel, and rebuilds the area when the panel's frame changes.

Dia's behavior is in `dia-reference/README.md`.

## Goals / Non-Goals

**Goals:**

- One set of rules for a drag of the sidebar's edge, docked or revealed: the limits, the page's minimum, what a drag held by the page chooses, the stored width.

**Non-Goals:**

- Moving the docked divider's drag off the split view's own tracking.
- A drag that hides the sidebar.

## Decisions

### D1. The edge is a view of the root's over the panel's trailing edge

`RevealedSidebarEdge`, a sibling of the panel just above it in the root view and below the overlays, which let presses through: 6 points wide, centred on the panel's trailing edge and as tall as the panel, by constraints to the panel, and hidden whenever the panel is. It's the docked divider's grip (`BrowserSplitViewController.dividerGrip`), so the edge feels the same wherever the sidebar is; Dia's is 2 points wide, just inside the edge. It can't be a subview of the panel, since half of it lies outside the panel's bounds, where a subview takes no press.

It shows the resize pointer through a cursor rectangle: left and right, or one way only where the sidebar is at a limit, as the split view's divider does.

Alternative considered: a second split view for the revealed panel. It would bring AppKit's own tracking and splitter, but the panel floats over the page rather than beside it, and a split view lays out both its items.

### D2. One function places both edges

`BrowserSplitViewController.placement(forDividerAt:chosen:limits:splitWidth:pageMinimum:)` already says where a divider goes and what it chooses, with no view. The revealed edge calls it with the width the pointer asks for (the pointer's place less where the press was on the edge, less the panel's inset), the same limits (`sidebarItem`'s least and greatest thickness, which follow the window controls) and, as the room, the root's width less the panel's inset, so the widest it gives is what the panel's own constraint allows beside the page's minimum. So a revealed edge held where the page stops it chooses nothing, as a docked one does (`browser-window`, "The sidebar gives way in a narrow window").

The split view controller gets one method that takes a placement's chosen width into the model and one that stores it, which both edges use, and `resetSidebarWidth()` loses its guard on the item being collapsed, which becomes the docked double-click's own. The root view controller sets the panel's width constraint as the drag moves, as the split view's delegate sets the chosen width's, rather than a turn later through the sidebar's `ModelEffect`.

No drag hides the sidebar, as none collapses the docked one: the placement stops at the least width. Dia closes its sidebar on a drag far inwards; Clair keeps one rule for both edges.

### D3. The edge tracks its drag in `mouseDown`

As `BrowserSplitView` does: a press with a click count of 2 is the reset and isn't tracked; any other is tracked in a loop over the window's drag and release events, so the drag has a certain end. The width is stored once, when a drag that moved ends, and a reset stores at once.

### D4. The reveal is held from the press to the release

`SidebarRevealController` gets a hold, a flag the root view controller sets around the drag. While it's set nothing conceals the sidebar, as while a sidebar popover is open (`model.isSidebarPopoverOpen`); when it's cleared the controller looks where the pointer is, as it does when such a popover closes, and conceals the sidebar if the pointer is outside the tracking area. The area follows the panel's frame as it's resized, as it already does after every layout.

Dia keeps its sidebar revealed after such a drag until the pointer next moves. Clair's tracking area reports a pointer only as it enters or leaves, so a sidebar left revealed with the pointer already outside would stay until the pointer came back and left; looking at once has no such state.

### D5. The edge is VoiceOver's splitter, with no words of Clair's

The edge is an accessibility element with the splitter role, the identifier `clair.revealedSidebarEdge` and the sidebar's width as its value, and its increment and decrement move the width by 10 points through the same placement, each step chosen and stored as the docked splitter's are. The role has the system's own description, so the catalog gets no string. The probe and the unit tests find the edge by its identifier.

## Risks / Trade-offs

- [The tracking loop runs while the sidebar could go away, as when a page enters full screen] → the loop ends on the release as always; the root view controller clears the hold however the loop ends, and a width chosen for a hidden panel is still the model's, which is harmless.
- [The edge covers the last 3 points of the sidebar and the first 3 of the page beside it] → as the docked grip does; the sidebar's own controls start 6 points or more in.
- [A cursor rectangle isn't refreshed when the panel moves without a resize] → the edge invalidates its cursor rectangles when its frame or the limits change, and the root view controller hides it while the panel slides.
