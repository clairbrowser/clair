## MODIFIED Requirements

### Requirement: Ending the selection
The selection SHALL end, leaving the active tab as it is, when the user clicks a row outside it without Command or Shift, on the release, which acts as that click always does, or presses the list's empty space; after a drop of the selection and after a command from its menu; and when the window's active tab or its Space changes. Esc SHALL NOT end it, as in Arc.

#### Scenario: Pressing another row
- **WHEN** "News" and "Docs" are selected and the user presses the row of "Blog", then releases the button there
- **THEN** both are still selected under the press, and on the release "Blog" is the active tab and nothing else is selected

#### Scenario: Empty space
- **WHEN** rows are selected and the user clicks the list's empty space below the last tab
- **THEN** nothing is selected but the active tab, which stays active

#### Scenario: Another tab from the keyboard
- **WHEN** rows are selected and the user presses Cmd+2
- **THEN** the second tab is active and nothing else is selected

#### Scenario: Esc
- **WHEN** rows are selected and the user presses Esc
- **THEN** they are still selected

### Requirement: Dragging a selection
A drag that starts on a selected row SHALL carry every selected row. The floating copy SHALL be one row's pill, with a second pill's edge under it and the count of rows on a red badge at its top-leading corner, as in Arc. The rows SHALL stay in place until the drop, and the line and the band SHALL show as for one row. A drag that starts on a row outside the selection SHALL carry that row alone and leave the selection as it is.

#### Scenario: Lifting three rows
- **WHEN** "A", "C" and "E" are selected and the user drags from the row of "C"
- **THEN** one pill follows the pointer with a badge reading 3, and the three rows stay where they are

#### Scenario: A row outside the selection
- **WHEN** "A", which is active, and "C" are selected and the user drags the row of "F" to another place in the list
- **THEN** "F" alone is dragged, "A" is still the active tab, and "C" is still selected with it

#### Scenario: Cancelling
- **WHEN** the user drags a selection and presses Esc
- **THEN** the list is as it was, with the same rows selected
