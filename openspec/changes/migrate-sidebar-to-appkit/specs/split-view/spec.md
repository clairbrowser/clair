# Spec Delta

## ADDED Requirements

### Requirement: Dropping a tab on a tab's row
A Today tab dropped on the middle of another Today tab's or a pinned tab's row, or a pinned tab or favorite dropped on the middle of a Today tab's row, SHALL make a split of the two, as in Arc, shown in the window with the dropped tab focused. The dropped tab SHALL be the leading pane when the pointer is in the leading half of the sidebar, and the trailing pane otherwise. A drop near the row's top or bottom edge SHALL reorder as before.

#### Scenario: On the trailing half
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the Today tab "News", in the trailing half of the sidebar
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused, and Today lists one split row for both, where "News" was

#### Scenario: On the leading half
- **WHEN** the user drops "Docs" on the middle of the row of "News", in the leading half of the sidebar
- **THEN** the window shows a split of "Docs" leading and focused and "News" trailing

#### Scenario: A Today tab on a pinned tab
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the pinned tab "Mail", whose page is closed
- **THEN** the page of "Mail" opens in a split with "Docs", shown as a split row in Today, and the row of "Mail" stays in its place

#### Scenario: The row's edge
- **WHEN** the user drops "Docs" on the top edge of the row of "News"
- **THEN** "Docs" is listed just above "News", and no split is made

### Requirement: The split preview while dragging
While a drag that would make a split is over the middle of a tab's row, the row SHALL show the split it would become, as in Arc: two chips, the one on the pointer's side filled with the accent color, the other the row's tab, faint. Moving the pointer across the sidebar's middle SHALL swap the sides. No insertion line or band SHALL show.

#### Scenario: Over the leading half
- **WHEN** the user drags the Today tab "Docs" over the middle of the row of "News", in the leading half of the sidebar
- **THEN** the row shows an accent chip leading and a faint "News" chip trailing

#### Scenario: Moving across
- **WHEN** the user then moves the pointer to the trailing half of the sidebar
- **THEN** the accent chip is trailing and the "News" chip leading

#### Scenario: Leaving the middle
- **WHEN** the user moves the pointer to the row's top edge
- **THEN** the row is as it was, and the insertion line shows above it

### Requirement: Rows that take no split drop
A drop on a row's middle SHALL make no split, and SHALL go to the nearer place between rows instead, when the row is a split's, when either tab is already in a split, when the dragged row is a split's or a folder, when a pinned tab or favorite is dropped on a pinned tab's row, and when a tab is dropped on its own row.

#### Scenario: Onto a split's row
- **WHEN** the user drags the Today tab "Docs" over the middle of a split's row
- **THEN** no preview shows, and the insertion line shows above or below the row

#### Scenario: A folder
- **WHEN** the user drags the folder "Trip" over the middle of a pinned tab's row
- **THEN** no preview shows, and dropping it reorders the folder

#### Scenario: A pinned tab on a pinned tab
- **WHEN** the user drops the pinned tab "Mail" on the middle of the row of the pinned tab "Docs"
- **THEN** "Mail" is reordered beside "Docs", and no split is made
