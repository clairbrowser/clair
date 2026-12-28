## ADDED Requirements

### Requirement: The hidden sidebar in a window with no tab
While the window shows no tab (`spaces`, "A window with no tab"), a hidden sidebar SHALL be out over the page area by itself, without sliding in, and stay out wherever the pointer goes. Cmd+S SHALL dock it. A sidebar the user hides while the window shows no tab SHALL stay in, until the window has shown a tab or another Space. Once a tab shows, the sidebar SHALL go in if the pointer is outside it.

#### Scenario: The last tab closes
- **WHEN** the sidebar is hidden and the user closes the only tab
- **THEN** the sidebar shows over the page area at once, and stays with the pointer over the page area

#### Scenario: Selecting a tab
- **WHEN** a hidden sidebar is out in a window with no tab, and the user opens a page from the command bar with the pointer over the page area
- **THEN** the sidebar slides out of the window

#### Scenario: Hiding it with no tab
- **WHEN** the window shows no tab, the sidebar is docked and the user presses Cmd+S
- **THEN** the sidebar goes in and stays in, and the window's leading edge reveals it as usual

#### Scenario: The next time
- **WHEN** the user then opens a tab and closes it
- **THEN** the sidebar comes out by itself

## MODIFIED Requirements

### Requirement: Resizing the revealed sidebar
While the hidden sidebar is revealed over the page, the user SHALL be able to resize it by dragging its trailing edge, within the docked sidebar's limits and never wider than the window has room for. A double-click on that edge SHALL set the default width. The width chosen there SHALL be the sidebar's from then on: revealed, docked and in new windows. No drag of the edge SHALL hide the sidebar.

#### Scenario: Dragging the revealed edge
- **WHEN** the sidebar is hidden, revealed over the page at 228 points, and the user drags its trailing edge 72 points outwards
- **THEN** the revealed sidebar is 300 points wide, the page keeps its size under it, and the pointer over the edge is the resize pointer

#### Scenario: The same limits
- **WHEN** the user drags the revealed sidebar's edge as far inwards, then as far outwards, as it goes in a wide window
- **THEN** it stops at 164 points, still revealed, then at 500 points

#### Scenario: A narrow window
- **WHEN** the window is at its smallest size and the user drags the revealed sidebar's edge outwards
- **THEN** the edge stops at 475 points, and a wider chosen width stays what it was

#### Scenario: The width is kept
- **WHEN** the user drags the revealed sidebar to 300 points, moves the pointer away, reveals it again, shows it with Cmd+S, and opens a new window
- **THEN** the sidebar is 300 points wide revealed, docked and in the new window

#### Scenario: Double-click resets the width
- **WHEN** the revealed sidebar is 400 points wide and the user double-clicks its trailing edge
- **THEN** it is 228 points wide, and so is a new window's sidebar
