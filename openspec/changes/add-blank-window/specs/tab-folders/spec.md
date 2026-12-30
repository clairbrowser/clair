# Spec Delta

## MODIFIED Requirements

### Requirement: Folders hold pinned tabs
A Space's pinned section SHALL hold pinned tabs, pinned splits (`split-view`) and folders in the user's order. A folder SHALL have a name and hold pinned tabs, pinned splits and folders, in the user's order. A folder SHALL belong to one Space. Favorites and Today tabs SHALL hold no folders, and incognito, guest and blank windows SHALL show none.

#### Scenario: A folder among pinned tabs
- **WHEN** "Work" has the pinned tab "Mail", then the folder "Docs" holding the pinned tabs "Spec" and "Plan"
- **THEN** the pinned section lists "Mail", "Docs", and under "Docs" "Spec" and "Plan"

#### Scenario: Another Space
- **WHEN** the folder "Docs" is in "Work" and the window shows "Home"
- **THEN** the sidebar doesn't list "Docs"

#### Scenario: A split in a folder
- **WHEN** the folder "Docs" holds "Spec" and then a pinned split of "News" and "Plan"
- **THEN** under "Docs" the sidebar lists "Spec" and one split row holding a "News" chip and a "Plan" chip

#### Scenario: A folder in a folder
- **WHEN** the open folder "Docs" holds "Spec" and then the open folder "Drafts", which holds "Plan"
- **THEN** under "Docs" the sidebar lists "Spec" and "Drafts", and under "Drafts" "Plan"

### Requirement: New Folder dialog
Tabs › New Folder… SHALL open a dialog titled "New Folder…" with a field, focused, with the placeholder "What are you organizing?", and Cancel and Create. Create SHALL be disabled while the field is empty once trimmed. Create or Return SHALL add an open, empty folder with that name at the end of the Space's pinned section. The item SHALL be disabled in incognito, guest and blank windows.

#### Scenario: Creating
- **WHEN** the user chooses Tabs › New Folder…, types "Inbox" and presses Return
- **THEN** the dialog closes, and the open folder "Inbox" is last in the pinned section

#### Scenario: Empty
- **WHEN** the dialog's field is empty
- **THEN** Create is disabled

#### Scenario: Cancelling
- **WHEN** the user presses Esc in the dialog
- **THEN** no folder is added
