## ADDED Requirements

### Requirement: A favorite let go in its own place
A favorite's tile dragged and dropped on the grid where it was SHALL act as its click does, a favorited split's too, and keep its place. Its tile SHALL show there at once. A drag cancelled with Esc or let go where nothing takes it, and one that moves the favorite or makes something of it, SHALL open nothing.

#### Scenario: A click that strays
- **WHEN** the user presses the tile of the favorite "Mail", moves the pointer 6 pt and releases it, still over that tile
- **THEN** the window shows "Mail", and the favorites are in the order they were

#### Scenario: Cancelled
- **WHEN** the user drags the tile of "Mail" and presses Esc
- **THEN** the tile goes back, and the window shows the tab it showed
