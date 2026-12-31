# Spec Delta

## MODIFIED Requirements

### Requirement: A name lasts as long as the tab
A custom name SHALL stay through navigation, to any site, through pinning and unpinning, Move to › and relaunches that restore the tab, until the user clears it. Duplicate SHALL give the new tab the custom name too, which is then its own. The page's own title SHALL not change.

#### Scenario: Navigating
- **WHEN** the tab named "Fruit Co" follows a link to another site
- **THEN** its row still reads "Fruit Co"

#### Scenario: Unpinning
- **WHEN** the pinned tab named "Docs" is unpinned with Cmd+D
- **THEN** its Today row reads "Docs"

#### Scenario: Relaunch
- **WHEN** the user quits with a Today tab named "Fruit Co", and relaunches with tabs restored
- **THEN** the tab's row reads "Fruit Co"

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the tab named "Fruit Co"
- **THEN** the new tab's row reads "Fruit Co" too

#### Scenario: Renaming the copy
- **WHEN** the user then renames the copy "Fruit Co 2"
- **THEN** the first tab's row still reads "Fruit Co"

#### Scenario: Duplicating a pinned tab whose page isn't open
- **WHEN** the user chooses Duplicate on the pinned tab named "Docs", whose page isn't open
- **THEN** the new Today tab's row reads "Docs"
