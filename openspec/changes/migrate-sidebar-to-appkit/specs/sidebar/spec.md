# Spec Delta

## ADDED Requirements

### Requirement: Dragging a row
A dragged row of the list SHALL follow the pointer as a floating copy, a pill with a shadow, while the row stays in its place until the drop, as in Arc. While the drop would land between rows, a line in the accent color with a ring at its leading end SHALL show there, starting 16 pt further in when that place is in a folder. No line SHALL show while the drop would land in a closed folder by its row or make a split (`split-view`).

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

### Requirement: Dropping below the last tab
A Today tab or pinned tab dropped in the list's empty space below the last Today tab SHALL go where a drop just below that tab would: the end of Today. A folder dropped there SHALL stay where it was.

#### Scenario: A Today tab
- **WHEN** the list has three Today tabs and the user drops the first in the empty space below the third
- **THEN** it becomes the third Today tab

#### Scenario: A pinned tab
- **WHEN** the user drops the pinned tab "Docs" in the empty space below the last Today tab
- **THEN** "Docs" is no longer pinned and is the last Today tab, with its page

#### Scenario: A folder
- **WHEN** the user drops the folder "Docs" there
- **THEN** "Docs" stays where it was

### Requirement: Selecting on the press
A Today tab's or pinned tab's row SHALL select its tab when the primary mouse button goes down on it, as in Arc, not when the button is released. A folder's row and the "New Tab" row SHALL act when the button is released. A press on one of the row's buttons, or with Control held, SHALL NOT select.

#### Scenario: Pressing a tab's row
- **WHEN** the user presses the mouse button on the row of the Today tab "News" and holds it
- **THEN** "News" is the active tab and its row is highlighted, before the button is released

#### Scenario: A pinned tab
- **WHEN** the user presses the mouse button on the row of the pinned tab "Mail", whose page is closed
- **THEN** the page of "Mail" opens and shows

#### Scenario: Dragging a row
- **WHEN** the user presses the row of "News" and drags it above the first tab
- **THEN** "News" is the active tab and the first in the list

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row and holds it
- **THEN** the folder stays as it is until the button is released over the row

#### Scenario: The close button
- **WHEN** the user presses the mouse button on the close button of a tab that isn't active
- **THEN** the tab isn't selected

### Requirement: Pressing a row
While the primary mouse button is down on a Today tab's row, a pinned tab's row or the "New Tab" row, the row SHALL be drawn slightly smaller about its centre, at 0.99 of its size, as in Arc. It SHALL return to its size when the button is released or a drag of the row starts. A folder's row SHALL keep its size, and a press on one of a row's buttons SHALL NOT shrink the row.

#### Scenario: Pressing and releasing
- **WHEN** the user presses the mouse button on a Today tab's row and releases it there
- **THEN** the row is about 1 pt narrower each side while the button is down, and returns to its size on release

#### Scenario: New Tab
- **WHEN** the user presses the mouse button on "New Tab" and holds it
- **THEN** the row shrinks the same way, and the command bar opens only on release

#### Scenario: Starting a drag
- **WHEN** the user presses a row and drags it
- **THEN** the row returns to its size as the drag starts

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row
- **THEN** the row keeps its size

#### Scenario: The close button
- **WHEN** the user presses the mouse button on a row's close button
- **THEN** the row keeps its size
