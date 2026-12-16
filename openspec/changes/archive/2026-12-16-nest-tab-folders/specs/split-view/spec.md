# Spec Delta

## MODIFIED Requirements

### Requirement: Rows that take no split drop
A drop on the middle of a tab's or a split's row SHALL make no split, and SHALL go to the nearer place between rows instead, when the row is a split's, when either tab is already in a split, when the dragged row is a split's or a folder, when a pinned tab or favorite is dropped on a pinned tab's row, and when a tab is dropped on its own row. A folder's row never makes a split: `tab-folders` says where a drop on it goes.

#### Scenario: Onto a split's row
- **WHEN** the user drags the Today tab "Docs" over the middle of a split's row
- **THEN** no preview shows, and the insertion line shows above or below the row

#### Scenario: A folder
- **WHEN** the user drags the folder "Trip" over the middle of a pinned tab's row
- **THEN** no preview shows, and dropping it reorders the folder

#### Scenario: A pinned tab on a pinned tab
- **WHEN** the user drops the pinned tab "Mail" on the middle of the row of the pinned tab "Docs"
- **THEN** "Mail" is reordered beside "Docs", and no split is made
