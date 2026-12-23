# Spec Delta

## ADDED Requirements

### Requirement: Resizing the revealed sidebar
While the hidden sidebar is revealed over the page, the user SHALL be able to resize it by dragging its trailing edge, within the docked sidebar's limits and never wider than leaves the page its minimum. A double-click on that edge SHALL set the default width. The width chosen there SHALL be the sidebar's from then on: revealed, docked and in new windows. No drag of the edge SHALL hide the sidebar.

#### Scenario: Dragging the revealed edge
- **WHEN** the sidebar is hidden, revealed over the page at 228 points, and the user drags its trailing edge 72 points outwards
- **THEN** the revealed sidebar is 300 points wide, the page keeps its size under it, and the pointer over the edge is the resize pointer

#### Scenario: The same limits
- **WHEN** the user drags the revealed sidebar's edge as far inwards, then as far outwards, as it goes in a wide window
- **THEN** it stops at 164 points, still revealed, then at 500 points

#### Scenario: A narrow window
- **WHEN** the window is at its smallest size and the user drags the revealed sidebar's edge outwards
- **THEN** the edge stops where the page beside it would get narrower than its minimum, and the chosen width stays what it was

#### Scenario: The width is kept
- **WHEN** the user drags the revealed sidebar to 300 points, moves the pointer away, reveals it again, shows it with Cmd+S, and opens a new window
- **THEN** the sidebar is 300 points wide revealed, docked and in the new window

#### Scenario: Double-click resets the width
- **WHEN** the revealed sidebar is 400 points wide and the user double-clicks its trailing edge
- **THEN** it is 228 points wide, and so is a new window's sidebar

### Requirement: A revealed sidebar stays while its edge is dragged
While the user drags a revealed sidebar's trailing edge, the sidebar SHALL stay revealed wherever the pointer goes, even more than 75 points past it, where a pointer that only moves would hide it (`Revealing the hidden sidebar`). When the drag ends, it SHALL stay or slide out by where the pointer then is, as after any move.

#### Scenario: Dragging the edge past the sidebar
- **WHEN** the sidebar is revealed and the user drags its trailing edge outwards until the pointer is 200 points past the sidebar at its widest, then lets go
- **THEN** the sidebar stays revealed for as long as the button is down, and slides out when it's let go

#### Scenario: Letting go on the edge
- **WHEN** the sidebar is revealed and the user drags its trailing edge 50 points inwards and lets go
- **THEN** the sidebar stays revealed at its new width
