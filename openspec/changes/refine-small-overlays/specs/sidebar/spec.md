# sidebar

## ADDED Requirements

### Requirement: Long tooltips
A tooltip's line wider than 280 points SHALL go on in more lines of that width, three at most, ending in "…" where there's more. An address SHALL have up to ten (`page-toolbar`).

#### Scenario: A long title
- **WHEN** the pointer rests on the row of a tab whose title is 500 characters long
- **THEN** the tooltip shows three lines of it, the last ending in "…", with "Double-click to rename" below
