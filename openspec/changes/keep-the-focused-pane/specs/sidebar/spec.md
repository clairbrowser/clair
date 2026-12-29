## MODIFIED Requirements

### Requirement: Dragging a row
A dragged row of the list SHALL follow the pointer as a floating copy, a pill with a shadow, while the row stays in its place until the drop. While the drop would land between rows, a line in the accent color with a ring at its leading end SHALL show there, starting as far in as the items of the folder that place is in, if any. No line SHALL show over the dragged row itself, nor while the drop would land in a folder by the middle of its row or make a split (`split-view`).

#### Scenario: Lifting a row
- **WHEN** the user starts dragging the second Today tab
- **THEN** a copy of its row follows the pointer, and the row stays second in the list

#### Scenario: Between two tabs
- **WHEN** the user drags a Today tab between the pinned tabs "Mail" and "Docs"
- **THEN** a line in the accent color shows between them

#### Scenario: In a folder
- **WHEN** the user drags a Today tab just below the last tab of the open folder "Docs"
- **THEN** the line shows there, starting as far in as the folder's tabs

#### Scenario: Cancelling
- **WHEN** the user drags a row and presses Esc
- **THEN** the list is as it was, and the line is gone

#### Scenario: In a nested folder
- **WHEN** the user drags a Today tab between two tabs of the open folder "Drafts", which is in the open folder "Docs"
- **THEN** the line starts as far in as the tabs of "Drafts", 32 pt further in than outside the folders

### Requirement: A row let go in its own place
A Today tab's, a pinned tab's or a split's row dragged by itself and dropped in the list where it stays where it was SHALL act as its click does: its tab or split shows, and a selection ends. All of its own row SHALL be such a place, whatever rows are beside it. A drag cancelled with Esc or let go outside the list, one that moves the row or makes something of it, and one that carries several selected rows SHALL open nothing.

#### Scenario: A click that strays
- **WHEN** "Mail" is the active tab and the user presses the row of "News", moves the pointer 6 pt and releases it, still over that row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Back from another place
- **WHEN** the user drags the row of "News" down the list and back, and drops it over its own row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Cancelled
- **WHEN** the user drags the row of "News" and presses Esc
- **THEN** the row goes back, and "Mail" is still the active tab

#### Scenario: Several rows
- **WHEN** "Mail" is active, "News" and "Docs" are selected with it, and the user drags the three and drops them where they are
- **THEN** nothing moves, and "Mail" is still the active tab

#### Scenario: Under an open folder's last tab
- **WHEN** the pinned tab "Mail" is right under the last tab of the open folder "Work", and the user presses the upper half of its row, moves the pointer 6 pt and releases it, still over that half
- **THEN** "Mail" is the active tab, and it isn't in "Work"
