# Spec Delta

## MODIFIED Requirements

### Requirement: Folder menu
A folder's context menu SHALL offer New Nested Folder… and Turn "<name>" into Space, then a divider, Rename…, then a divider, Duplicate and Move to ›, then a divider and Delete. Move to › SHALL list the other Spaces, with no Favorites, since favorites hold no folders, and SHALL be absent with one Space. Rename… SHALL show the name in its field, selected, as when the folder was created.

#### Scenario: The menu
- **WHEN** there are two Spaces and the user right-clicks the folder "Docs"
- **THEN** the menu offers New Nested Folder…, Turn "Docs" into Space, Rename…, Duplicate, Move to and Delete, in that order

#### Scenario: Renaming
- **WHEN** the user chooses Rename…, types "Specs" and presses Return
- **THEN** the folder's row reads "Specs"

### Requirement: Moving a folder to another Space
Choosing a Space in its menu's Move to › SHALL move the folder, with everything in it, to the end of the chosen Space's pinned section. Open tabs SHALL keep their pages within a profile; across profiles, `profiles` applies. Moving the folder holding the window's active tab SHALL switch the window to that Space; moving another SHALL show "Folder was moved to" and the Space's name.

#### Scenario: Moving a folder
- **WHEN** the window shows "Mail" in "Work", and the user moves the folder "Docs" to "Home"
- **THEN** "Work" no longer lists "Docs", "Home" lists it last in its pinned section, and a notice says "Folder was moved to Home"

#### Scenario: A nested folder
- **WHEN** "Docs" in "Work" holds the folder "Drafts" with "Plan", and the user moves "Drafts" to "Home"
- **THEN** "Docs" stays in "Work" without "Drafts", and "Home" lists "Drafts", with "Plan", last in its pinned section, outside any folder
