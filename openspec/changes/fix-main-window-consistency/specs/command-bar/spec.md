## MODIFIED Requirements

### Requirement: Selecting with the pointer
The pointer SHALL select the row it moves over, and clicking a row SHALL choose it, as Return would with the same modifier keys held ("Opening a row in another tab", "Opening a row in a split"). A row that comes under a pointer that hasn't moved since the list changed SHALL NOT be selected. The gap between two rows SHALL take no hover and no click. The field SHALL keep its text and icon as the pointer selects.

#### Scenario: Moving over a row
- **WHEN** the user types a query and moves the pointer over the third row
- **THEN** the third row alone is selected, the field still shows the query, Return opens the third row's result, and Down selects the fourth

#### Scenario: A pointer at rest
- **WHEN** the pointer rests where the second row will be, and the user presses Cmd+T and types a query
- **THEN** the first row is selected until the pointer moves

### Requirement: Opening a row in another tab
Shift+Return SHALL open the selected row in a new tab in front, also from a command bar opened with Cmd+L. Command+Return SHALL open it in a new tab behind the page, and leave the command bar open as it is; a row for an open tab SHALL open its page again.

#### Scenario: Several in the background
- **WHEN** the user presses Cmd+L, types a query, presses Command+Return, then Down and Command+Return
- **THEN** the first two rows' pages open in two background tabs, and the command bar is still open over the page

#### Scenario: With the pointer
- **WHEN** the user presses Cmd+T, types a query and Command+clicks the second row, then the third
- **THEN** their pages open in two background tabs, and the command bar is still open over the page

#### Scenario: Shift+Return
- **WHEN** the user presses Cmd+L, types `example.org` and presses Shift+Return
- **THEN** a new tab opens `https://example.org/` in front, and the tab that showed keeps its page

### Requirement: The colour of a site search
In a site search, the engine's name SHALL be white on a pill of the site's colour. The colour SHALL be Clair's own for a well-known site, whichever keyword its engine has; for any other, the main colour of the engine's icon; and the accent colour without an icon, or with one that's black, white or grey. In Dark Mode, the pill of a site whose colour is black, X's, SHALL be light grey with dark text.

#### Scenario: A well-known site
- **WHEN** a new profile's user types `you` and presses Tab
- **THEN** "YouTube" shows on a red pill

#### Scenario: An engine the user added
- **WHEN** the user added an engine for a site they visited, whose favicon is green, types its keyword and presses Tab
- **THEN** the engine's name shows on a pill of that green
