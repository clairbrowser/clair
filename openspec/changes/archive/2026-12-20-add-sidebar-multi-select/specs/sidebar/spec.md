# Spec Delta

## MODIFIED Requirements

### Requirement: Selecting on the press
A Today tab's or pinned tab's row SHALL select its tab when the primary mouse button goes down on it, as in Arc, not when the button is released. A folder's row and the "New Tab" row SHALL act when the button is released. A press on one of the row's buttons, or with Control held, SHALL NOT select. A press with Command or Shift held, or on a row selected with others, SHALL follow `tab-selection` instead.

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

#### Scenario: With Command held
- **WHEN** "Mail" is the active tab and the user presses the row of "News" with Command held
- **THEN** "Mail" is still the active tab, and "News" is selected with it
