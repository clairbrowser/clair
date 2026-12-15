# Spec Delta

## MODIFIED Requirements

### Requirement: Tab commands and folders
The rows the tab commands act on SHALL include the tabs of open folders, at every depth, in the sidebar's order, and SHALL leave out the tabs a closed folder hides, those in it at any depth whose page isn't open. Ctrl+Shift+PageDown and Ctrl+Shift+PageUp SHALL move a folder's tab within its folder, past a folder in it as past one tab, stopping at its ends.

#### Scenario: A closed folder
- **WHEN** "Work" has the pinned tab P, then the closed folder "Docs" holding S, whose page isn't open, then the Today tab X, P is active, and the user presses Opt+Cmd+Down
- **THEN** X is active, and S stays closed

#### Scenario: An open folder
- **WHEN** "Docs" is open instead, and the user presses Cmd+2
- **THEN** S is active

#### Scenario: Moving a folder's tab
- **WHEN** S is the first of the two tabs in "Docs", S is active, and the user presses Ctrl+Shift+PageUp
- **THEN** nothing moves

#### Scenario: A nested folder
- **WHEN** "Work" has the open folder "Docs", which holds S and then the open folder "Drafts" holding T, S is active, and the user presses Opt+Cmd+Down
- **THEN** T is active

#### Scenario: An open folder in a closed one
- **WHEN** "Docs" is closed instead, and the page of T isn't open
- **THEN** Opt+Cmd+Down passes over T

#### Scenario: Moving past a nested folder
- **WHEN** "Docs" holds S and then the folder "Drafts", S is active, and the user presses Ctrl+Shift+PageDown
- **THEN** S is after "Drafts" in "Docs", outside "Drafts"
