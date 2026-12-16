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

### Requirement: The pinned split row
A pinned split SHALL show in the pinned section as a split row, with the titles each page had when last open. Hovering the selected pinned split SHALL show a − button, "Close and Keep Pinned", that closes both pages and keeps the row. Hovering one that isn't selected, its pages open or not, SHALL show ×, "Remove Pin", which removes it and closes its open pages, and Restore Last Closed Tab SHALL bring it back.

#### Scenario: Close and Keep Pinned
- **WHEN** the window shows a pinned split and the user clicks its −
- **THEN** both pages close, the row stays in place, and the next tab shows as `spaces` defines

#### Scenario: Selecting it again
- **WHEN** the user then clicks the row
- **THEN** both pinned URLs load, as a split with its ratio

#### Scenario: Closing one that isn't selected
- **WHEN** the pages of a pinned split are open, the window shows another tab, and the user clicks the split's ×
- **THEN** both pages close, the split leaves the pinned section, and the window keeps its tab
