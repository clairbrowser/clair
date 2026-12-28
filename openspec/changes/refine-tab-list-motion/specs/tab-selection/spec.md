## MODIFIED Requirements

### Requirement: The active tab's row is selected
While a row is selected, the row of the window's active tab SHALL count as selected with it: a drag, the menu and Cmd+W include it. A Cmd+click on it SHALL take it out, and another, or a Shift+click's range over it, SHALL put it back; the tab stays active. While the active tab has no row in the list, as a favorite's, the selection SHALL be the picked rows alone.

#### Scenario: Counted with the others
- **WHEN** "Mail" is the active Today tab and the user Cmd+clicks "News" and "Docs", then right-clicks "News"
- **THEN** the menu offers New Folder with 3 Items

#### Scenario: Cmd+click on the active tab's row
- **WHEN** "Mail" is active, "News" is selected, and the user Cmd+clicks the row of "Mail"
- **THEN** "Mail" is still active, showing its page, and "News" alone is selected

#### Scenario: Cmd+click on it again
- **WHEN** the user then Cmd+clicks the row of "Mail" once more
- **THEN** "Mail" and "News" are selected

#### Scenario: Cmd+click on it with no other row selected
- **WHEN** "Mail" is active, no row is selected, and the user Cmd+clicks its row
- **THEN** nothing changes

#### Scenario: A favorite is active
- **WHEN** the window shows a favorite's page and the user Cmd+clicks the Today tabs "News" and "Docs"
- **THEN** the selection is "News" and "Docs"

### Requirement: A selected row's look
A selected row SHALL show a fill of its own, about twice as dark as the fill of a row under the pointer, as in Arc, in a window that is key or not, and the active tab's row SHALL keep its own look, unless it was taken out of the selection: it then looks as any row that isn't selected. A selected row under the pointer SHALL keep that fill and show its buttons as any row does.

#### Scenario: Selected and active
- **WHEN** "Mail" is active and "News" is selected
- **THEN** the row of "News" has the selection's fill with the pointer elsewhere, and the row of "Mail" looks as an active tab's does

#### Scenario: The active tab's row taken out
- **WHEN** "Mail" is active, "News" is selected, and the user Cmd+clicks the row of "Mail" and moves the pointer away
- **THEN** the row of "Mail" has no fill, until the selection ends

#### Scenario: Beside a row under the pointer
- **WHEN** "News" is selected and the pointer is over the row of "Blog", which isn't
- **THEN** the row of "Blog" has the hover's fill, lighter than that of "News"

#### Scenario: A selected folder
- **WHEN** the folder "Trip" is selected
- **THEN** its row has the same fill
