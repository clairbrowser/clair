## MODIFIED Requirements

### Requirement: The active tab's row is selected
While a row is selected, the row of the window's active tab SHALL count as selected with it: a drag, the menu and Cmd+W include it, and a Cmd+click on it SHALL NOT take it out. While the active tab has no row in the list, as a favorite's, the selection SHALL be the picked rows alone.

#### Scenario: Counted with the others
- **WHEN** "Mail" is the active Today tab and the user Cmd+clicks "News" and "Docs", then right-clicks "News"
- **THEN** the menu offers New Folder with 3 Items

#### Scenario: Cmd+click on the active tab's row
- **WHEN** "Mail" is active, "News" is selected, and the user Cmd+clicks the row of "Mail"
- **THEN** nothing changes: "Mail" is still active, showing its page, and both are selected

#### Scenario: Cmd+click on it with no other row selected
- **WHEN** "Mail" is active, no row is selected, and the user Cmd+clicks its row
- **THEN** nothing changes

#### Scenario: A favorite is active
- **WHEN** the window shows a favorite's page and the user Cmd+clicks the Today tabs "News" and "Docs"
- **THEN** the selection is "News" and "Docs"

### Requirement: A selected row's look
A selected row SHALL show a fill of its own, about twice as dark as the fill of a row under the pointer, as in Arc, in a window that is key or not, and the active tab's row SHALL keep its own look. A selected row under the pointer SHALL keep that fill and show its buttons as any row does.

#### Scenario: Selected and active
- **WHEN** "Mail" is active and "News" is selected
- **THEN** the row of "News" has the selection's fill with the pointer elsewhere, and the row of "Mail" looks as an active tab's does

#### Scenario: Beside a row under the pointer
- **WHEN** "News" is selected and the pointer is over the row of "Blog", which isn't
- **THEN** the row of "Blog" has the hover's fill, lighter than that of "News"

#### Scenario: A selected folder
- **WHEN** the folder "Trip" is selected
- **THEN** its row has the same fill

### Requirement: The menu of selected tabs
For a selection without a folder, the menu SHALL offer, with a divider between each group: Copy Links, and Pin Tabs when every row is in Today; Mute or Unmute, Duplicate, Move to › (`spaces`) and New Folder with N Items; Remove Pins when every row is pinned, and otherwise Close Tabs. It SHALL NOT offer Rename…, Split with Tab ›, Edit Pinned Page ›, Unpin Tabs or Close Tabs Below.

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
- **THEN** Mute is disabled, as in a pinned tab's own menu, and the menu still ends with Remove Pins

### Requirement: Commands act on every selected row
Each command of the selection's menu SHALL do to every selected row, in the list's order, what the same command does to one row (`sidebar`, `pinned-tabs`, `favorites`, `spaces`, `tab-folders`). Copy Links SHALL copy the URLs one per line: both pages of a split, and every tab of a selected folder. Mute SHALL mute every selected tab with an open page, playing sound or not, and Unmute SHALL unmute them (`sidebar`, "Mute in menus").

#### Scenario: Copy Links
- **WHEN** "News" and "Docs" are selected with the active "Mail", listed in the order "Mail", "News", "Docs", and the user chooses Copy Links
- **THEN** the pasteboard holds the three URLs in that order, one per line

#### Scenario: Pin Tabs
- **WHEN** the Today tabs "News" and "Docs" are selected in a Space whose pinned section ends with "Mail", and the user chooses Pin Tabs
- **THEN** the pinned section ends with "Mail", "News", "Docs"

#### Scenario: Move to a Space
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
