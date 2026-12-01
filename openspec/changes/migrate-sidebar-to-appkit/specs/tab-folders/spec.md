# Spec Delta

## ADDED Requirements

### Requirement: Folder open and close animation
Opening a folder SHALL slide the tabs it shows down from under its row, the rows below moving down with them. Closing it SHALL slide the tabs it hides up under its row, the rows below following. Each SHALL take about 0.2 seconds, as in Arc, also while the list scrolls. The folder's icon SHALL change at once. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan", "Mail" is listed below it, and the user clicks its row
- **THEN** "Spec" and "Plan" slide down from under "Docs", and "Mail" moves down with them, within about 0.2 seconds

#### Scenario: Closing
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", neither page open, and the user clicks its row
- **THEN** "Spec" and "Plan" slide up under "Docs" with their titles showing, and the rows below follow them up

#### Scenario: Closing with an open tab
- **WHEN** the page of "Spec" is open, the page of "Plan" isn't, and the user closes "Docs"
- **THEN** "Plan" slides away, and "Spec" stays listed under "Docs"

#### Scenario: A list that scrolls
- **WHEN** the list has more rows than fit and the user opens a folder
- **THEN** its tabs slide down as in a list that fits

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens a folder
- **THEN** its tabs are listed at once

## MODIFIED Requirements

### Requirement: Dragging tabs into a folder
A Today tab, pinned tab or favorite dropped on the middle of a closed folder's row, or on the lower half of an open folder's row, SHALL become the folder's first tab, keeping its page and selection, as in Arc. Dropped between an open folder's tabs, or just below its last tab, it SHALL go there in the folder. A Today tab or favorite SHALL become a pinned tab. While a drag is over the middle of a closed folder's row, an accent band SHALL cover the row.

#### Scenario: On the row
- **WHEN** the closed folder "Docs" holds "Spec", and the user drops a Today tab on the middle of its row
- **THEN** the tab is pinned, first in "Docs", before "Spec", with its page

#### Scenario: On an open folder's row
- **WHEN** the open folder "Docs" holds "Spec", and the user drops a Today tab on the lower half of its row
- **THEN** the tab is pinned, first in "Docs", before "Spec"

#### Scenario: The upper half of an open folder's row
- **WHEN** the user drops a Today tab on the upper half of the row of the open folder "Docs"
- **THEN** the tab is pinned just above "Docs", outside it

#### Scenario: Below the last tab
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", and the user drops a Today tab just below "Plan"
- **THEN** the tab is the third in "Docs"

#### Scenario: A favorite
- **WHEN** the user drops the favorite "Calendar" on the middle of the row of the closed folder "Docs"
- **THEN** "Calendar" leaves the grid and is the first tab in "Docs"

#### Scenario: The band over a closed folder
- **WHEN** the user drags a Today tab over the middle of the row of the closed folder "Docs"
- **THEN** a band in the accent color covers the row across the sidebar, with no hover pill and no insertion line

#### Scenario: No band over an open folder
- **WHEN** the user drags a Today tab over the lower half of the row of the open folder "Docs"
- **THEN** the insertion line shows under the row, as far in as the folder's tabs, and no band shows

#### Scenario: A folder dragged over a folder
- **WHEN** the user drags the folder "Trip" over the middle of the row of the closed folder "Docs"
- **THEN** no band shows, and the insertion line shows above or below "Docs"
