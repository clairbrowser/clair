# Spec Delta

## ADDED Requirements

### Requirement: Removing a selection with a folder
Remove SHALL remove every selected row: a folder with everything in it, as its own Delete does (`tab-folders`), a pinned tab or split as Remove Pin does (`pinned-tabs`), and a Today tab or split by closing it. Restore Last Closed Tab SHALL bring them back one at a time, the last removed first. Cmd+W SHALL still close pages only ("Closing a selection").

#### Scenario: A folder, a pinned tab and a Today tab
- **WHEN** the empty folder "Trip", the pinned tab "Docs" and the Today tab "News" are selected and the user chooses Remove
- **THEN** all three leave the sidebar without a dialog, and their open pages close

#### Scenario: Bringing them back
- **WHEN** the user then chooses Restore Last Closed Tab three times
- **THEN** "News" is open again, "Docs" is pinned again, and "Trip" is back in the pinned section

#### Scenario: Cmd+W
- **WHEN** the folder "Trip" and the Today tab "News" are selected and the user presses Cmd+W
- **THEN** "News" closes, and "Trip" stays with its tabs

### Requirement: Remove asks before removing a folder with tabs
When a selected folder holds a tab at any depth, Remove SHALL first show one dialog for the whole selection, as deleting such a folder does (`tab-folders`). It SHALL be titled "Remove N items?", N being the count of selected rows with the plural form of the user's language, say that the tabs inside the selected folders are removed too, and offer Cancel and Remove. Cancel SHALL change nothing and leave the rows selected.

#### Scenario: A folder with tabs
- **WHEN** the folder "Trip", holding "Hotel", and the Today tab "News" are selected and the user chooses Remove
- **THEN** a dialog titled "Remove 2 items?" shows, and on Remove "Trip", "Hotel" and "News" leave the sidebar

#### Scenario: Cancel
- **WHEN** the user chooses Cancel in that dialog
- **THEN** nothing is removed, and "Trip" and "News" are still selected

#### Scenario: Two folders with tabs
- **WHEN** two folders with tabs are selected and the user chooses Remove
- **THEN** one dialog asks for both

## MODIFIED Requirements

### Requirement: The menu of selected tabs
For a selection without a folder, the menu SHALL offer, with a divider between each group: Copy Links, and Pin Tabs when every row is in Today; Mute or Unmute, Duplicate, Move to › (`spaces`) and New Folder with N Items; Remove Pins when every row is pinned, and otherwise Close Tabs. Mute SHALL be disabled while no selected tab's page is open. It SHALL NOT offer Rename…, Split with Tab ›, Edit Pinned Page ›, Unpin Tabs or Close Tabs Below.

#### Scenario: Three Today tabs
- **WHEN** the user right-clicks one of three selected Today tabs
- **THEN** the menu offers Copy Links, Pin Tabs, a divider, Mute, Duplicate, Move to, New Folder with 3 Items, a divider and Close Tabs

#### Scenario: Pinned tabs
- **WHEN** two pinned tabs are selected
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, Move to, New Folder with 2 Items, a divider and Remove Pins

#### Scenario: Pinned and Today tabs
- **WHEN** a pinned tab and a Today tab are selected
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, Move to, New Folder with 2 Items, a divider and Close Tabs

#### Scenario: With another Space
- **WHEN** there are two Spaces, and two Today tabs are selected in "Home"
- **THEN** Move to comes after Duplicate and lists Favorites, a divider and the other Space

#### Scenario: No open page
- **WHEN** two pinned tabs without open pages are selected
- **THEN** Mute is disabled, as in a pinned tab's own menu (`pinned-tabs`), and the menu still ends with Remove Pins

### Requirement: The menu of a selection with a folder
For a selection with a folder in it, the menu SHALL offer Copy Links, then a divider, Move to › with the other Spaces alone, since favorites hold no folders, and New Folder with N Items, then a divider and Remove, whether or not a selected tab's page is open. Move to › SHALL be absent with one Space. New Folder with N Items SHALL be disabled when a selected folder would then nest deeper than folders may (`tab-folders`).

#### Scenario: Too deep
- **WHEN** a selected folder holds folders as deep as folders nest
- **THEN** New Folder with N Items is disabled

#### Scenario: A folder and a tab
- **WHEN** there are two Spaces, and the folder "Trip" and the Today tab "News" are selected
- **THEN** the menu offers Copy Links, a divider, Move to, New Folder with 2 Items, a divider and Remove, and Move to lists the other Space with no Favorites

#### Scenario: No open page
- **WHEN** the folder "Trip" and the pinned tab "Docs", whose page isn't open, are selected
- **THEN** the menu still ends with Remove

#### Scenario: One Space
- **WHEN** there is one Space, and the folder "Trip" and the Today tab "News" are selected
- **THEN** the menu has no Move to

### Requirement: Commands act on every selected row
Each command of the selection's menu SHALL do to every selected row, in the list's order, what the same command does to one row (`sidebar`, `pinned-tabs`, `favorites`, `spaces`, `tab-folders`). Copy Links SHALL copy the URLs one per line: both pages of a split, and every tab of a selected folder. Mute SHALL mute every selected tab with an open page, playing sound or not, and the item SHALL read Unmute, and unmute them, when all of them are muted.

#### Scenario: Copy Links
- **WHEN** "News" and "Docs" are selected with the active "Mail", listed in the order "Mail", "News", "Docs", and the user chooses Copy Links
- **THEN** the pasteboard holds the three URLs in that order, one per line

#### Scenario: Pin Tabs
- **WHEN** the Today tabs "News" and "Docs" are selected in a Space whose pinned section ends with "Mail", and the user chooses Pin Tabs
- **THEN** the pinned section ends with "Mail", "News", "Docs"

#### Scenario: Move to Space
- **WHEN** two Today tabs are selected and the user chooses Move to › "Home"
- **THEN** both are Today tabs of "Home", in the same order

#### Scenario: Move to › Favorites
- **WHEN** the pinned tab "Mail" and the Today tab "News", listed in that order, are selected and the user chooses Move to › Favorites
- **THEN** the favorites end with "Mail" and "News", and neither is in the list

#### Scenario: Remove Pins
- **WHEN** the pinned tabs "Mail", whose page is open, and "Docs" are selected and the user chooses Remove Pins
- **THEN** both leave the pinned section without joining Today, and the page of "Mail" closes

#### Scenario: Unmute
- **WHEN** both selected tabs are muted
- **THEN** the item reads Unmute, and choosing it unmutes both

### Requirement: Selections in incognito and guest windows
Incognito and guest windows SHALL select Today tabs as other windows do, and a dropped selection SHALL reorder them. The selection's menu there SHALL offer Copy Links, Mute or Unmute, Duplicate and Close Tabs, with no Pin Tabs, Move to › or folder item.

#### Scenario: The menu
- **WHEN** two tabs are selected in an incognito window and the user right-clicks one
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, a divider and Close Tabs
