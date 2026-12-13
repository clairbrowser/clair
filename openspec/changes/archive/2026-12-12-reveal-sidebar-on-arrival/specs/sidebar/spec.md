## MODIFIED Requirements

### Requirement: Revealing the hidden sidebar
While the sidebar is hidden, the pointer staying in the key window's leading inset for about 100 ms from its arrival, moving or not, SHALL slide the sidebar in as a floating overlay above the page, without resizing the page, as in Arc; one that leaves sooner SHALL NOT. Once the pointer leaves the overlay, the sidebar SHALL slide back out about 100 ms later. Showing the sidebar while it's revealed SHALL dock it where it is, with only the card moving to make room.

#### Scenario: Hover reveal
- **WHEN** the sidebar is hidden and the pointer reaches the window's leading edge
- **THEN** the sidebar slides in over the page about 100 ms after the pointer arrives, the page keeps its size, and moving the pointer off the overlay hides it again

#### Scenario: Pushing against the screen's edge
- **WHEN** the sidebar is hidden, the window's leading edge is the screen's, and the pointer keeps moving against it
- **THEN** the sidebar is revealed about 100 ms after the pointer arrived, without waiting for the moves to stop

#### Scenario: Passing through
- **WHEN** the sidebar is hidden and the pointer crosses the leading inset in less than about 100 ms, or moves through the area beside the window without stopping
- **THEN** the sidebar isn't revealed

#### Scenario: Showing a revealed sidebar
- **WHEN** the sidebar is revealed over the page and the user presses Cmd+S
- **THEN** the sidebar stays where it is and becomes the docked sidebar, and the card narrows to make room

### Requirement: Overshooting the window's edge
The area outside the key window's leading edge, as tall as the window, SHALL count as the leading inset, as in Arc: 50 points wide, or 250 while the pointer was last in the window or is in that area, so a pointer that overshoots the inset still reveals the sidebar, which stays while the pointer is there. There it SHALL reveal once the pointer rests for about 80 ms, a move that goes nowhere not counting. Only pointer moves count, not drags.

#### Scenario: Overshooting the inset
- **WHEN** the sidebar is hidden and the pointer leaves the window through its leading edge and comes to rest up to 250 points beyond it, level with the window
- **THEN** the sidebar is revealed and stays revealed while the pointer rests there

#### Scenario: Too far out
- **WHEN** the pointer leaves the window through its leading edge and comes to rest 260 points or more beyond it, or higher or lower than the window
- **THEN** the sidebar isn't revealed, or hides if it was

#### Scenario: Arriving from elsewhere
- **WHEN** the pointer reaches the area beside the window's leading edge without crossing the window
- **THEN** the sidebar is revealed if the pointer comes to rest within 50 points of the edge, and not if it comes to rest 100 points away

#### Scenario: Dragging past the edge
- **WHEN** the sidebar is hidden and the user drags past the window's leading edge, as when selecting text
- **THEN** the sidebar isn't revealed
