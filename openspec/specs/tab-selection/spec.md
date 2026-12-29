# tab-selection Specification

## Purpose

Selecting several rows of the sidebar's tab list at once, with Cmd+click and Shift+click as in Arc, to drag them together, act on them from one menu and close them together.

## Requirements

### Requirement: Adding rows with Cmd+click
A click with Command held on a row of the tab list SHALL add the row to the window's selection, or take it out when it's selected, as in Arc. It SHALL NOT change the active tab, open a pinned tab's page, or open or close a folder.

#### Scenario: Adding two rows
- **WHEN** "Mail" is the active tab and the user Cmd+clicks the rows of "News" and "Docs"
- **THEN** "News" and "Docs" are selected, and "Mail" is still the active tab, showing its page

#### Scenario: Taking a row out
- **WHEN** "News" and "Docs" are selected and the user Cmd+clicks the row of "News"
- **THEN** "Docs" is selected and "News" isn't

#### Scenario: A pinned tab whose page is closed
- **WHEN** the user Cmd+clicks the row of the pinned tab "Wiki", which has no open page
- **THEN** "Wiki" is selected, and no page opens for it

#### Scenario: A folder
- **WHEN** the user Cmd+clicks the row of the closed folder "Trip"
- **THEN** "Trip" is selected and stays closed

### Requirement: What can be selected
The selection SHALL hold rows of the tab list of the Space the window shows: Today tabs, pinned tabs, split rows and folders, at any depth in open folders. A split's row SHALL count as one row, with both its pages. Favorites, the "New Tab" row and the rows of a closed folder's popover (`tab-folders`) SHALL NOT be selectable.

#### Scenario: Across the sections
- **WHEN** the user Cmd+clicks a pinned tab, a folder and a Today tab
- **THEN** all three are selected

#### Scenario: A split's row
- **WHEN** the user Cmd+clicks either chip of the Today split of "News" and "Docs"
- **THEN** the split's row is selected, as one row

#### Scenario: New Tab
- **WHEN** rows are selected and the user Cmd+clicks "New Tab"
- **THEN** the command bar opens, as a click without Command opens it

#### Scenario: A favorite
- **WHEN** rows are selected and the user Cmd+clicks a favorite's tile
- **THEN** the tile does what a Cmd+click on it did before, and it isn't selected

### Requirement: The active tab's row is selected
While a row is selected, the row of the window's active tab SHALL count as selected with it: a drag, the menu and Cmd+W include it, unless it was taken out. A Cmd+click on it SHALL take it out, and another, or a Shift+click's range over it, SHALL put it back; the tab stays active. While the active tab has no row in the list, as a favorite's, the selection SHALL be the picked rows alone.

#### Scenario: Counted with the others
- **WHEN** "Mail" is the active Today tab and the user Cmd+clicks "News" and "Docs", then right-clicks "News"
- **THEN** the menu offers New Folder with 3 Items

#### Scenario: Cmd+click on the active tab's row
- **WHEN** "Mail" is active, "News" is selected, and the user Cmd+clicks the row of "Mail"
- **THEN** "Mail" is still active, showing its page, and "News" alone is selected

#### Scenario: Cmd+click on it again
- **WHEN** the user then Cmd+clicks the row of "Mail" once more
- **THEN** "Mail" and "News" are selected

#### Scenario: Cmd+click on it with no other row selected
- **WHEN** "Mail" is active, no row is selected, and the user Cmd+clicks its row
- **THEN** nothing changes

#### Scenario: A favorite is active
- **WHEN** the window shows a favorite's page and the user Cmd+clicks the Today tabs "News" and "Docs"
- **THEN** the selection is "News" and "Docs"

### Requirement: Selecting a range with Shift+click
A click with Shift held on a row SHALL select every listed row from the anchor to that row, without changing the active tab. The anchor SHALL be the active tab's row, or the row last added with Cmd+click. A later Shift+click SHALL replace the range of the one before, and rows picked with Cmd+click SHALL stay selected. With no anchor, it SHALL select the row as a Cmd+click does.

#### Scenario: From the active tab
- **WHEN** Today lists "A" to "G", "B" is active, and the user Shift+clicks "E"
- **THEN** "B" to "E" are selected, and "B" is still active

#### Scenario: Across the divider
- **WHEN** the pinned tab "Mail" is active and the user Shift+clicks the second Today tab
- **THEN** every row from "Mail" to that tab is selected, pinned tabs, folders and Today tabs, and not "New Tab"

#### Scenario: A second Shift+click
- **WHEN** "B" is active, the user Shift+clicks "E" and then Shift+clicks "C"
- **THEN** "B" and "C" are selected, and "D" and "E" aren't

#### Scenario: After a Cmd+click
- **WHEN** "A" is active, the user Cmd+clicks "C" and then Shift+clicks "F"
- **THEN** "A" and "C" to "F" are selected, and "B" isn't

### Requirement: A selected row's look
A selected row SHALL show a fill of its own, about twice as dark as the fill of a row under the pointer, as in Arc, in a window that is key or not, and the active tab's row SHALL keep its own look, unless it was taken out of the selection: it then looks as any row that isn't selected. A selected row under the pointer SHALL keep that fill and show its buttons as any row does.

#### Scenario: Selected and active
- **WHEN** "Mail" is active and "News" is selected
- **THEN** the row of "News" has the selection's fill with the pointer elsewhere, and the row of "Mail" looks as an active tab's does

#### Scenario: The active tab's row taken out
- **WHEN** "Mail" is active, "News" is selected, and the user Cmd+clicks the row of "Mail" and moves the pointer away
- **THEN** the row of "Mail" has no fill, until it's selected again or the selection ends

#### Scenario: Beside a row under the pointer
- **WHEN** "News" is selected and the pointer is over the row of "Blog", which isn't
- **THEN** the row of "Blog" has the hover's fill, lighter than that of "News"

#### Scenario: A selected folder
- **WHEN** the folder "Trip" is selected
- **THEN** its row has the same fill

### Requirement: A press on a selected row
While more than one row is selected, a press of the primary mouse button, without Command, Shift or Control, on a selected row SHALL change nothing while the button is down. Released without a drag, it SHALL end the selection and act as a click on that row does: a tab's row makes its tab active, and a folder's row opens or closes it.

#### Scenario: Holding the button
- **WHEN** "Mail" is active, "News" and "Docs" are selected, and the user presses the row of "News" and holds
- **THEN** "Mail" is still active, and "News" and "Docs" are still selected

#### Scenario: Releasing
- **WHEN** the user then releases the button over the row of "News"
- **THEN** "News" is the active tab, and nothing else is selected

#### Scenario: The active tab's row
- **WHEN** "Mail" is active, "News" is selected, and the user clicks the row of "Mail"
- **THEN** "Mail" is still active, and "News" is no longer selected

### Requirement: Ending the selection
The selection SHALL end, leaving the active tab as it is, when the user clicks a row outside it without Command or Shift, on the release, which acts as that click always does, or presses the list's empty space; after a drop of the selection and after a command from its menu; and when the window's active tab or its Space changes. Esc SHALL NOT end it, as in Arc.

#### Scenario: Pressing another row
- **WHEN** "News" and "Docs" are selected and the user presses the row of "Blog", then releases the button there
- **THEN** both are still selected under the press, and on the release "Blog" is the active tab and nothing else is selected

#### Scenario: Empty space
- **WHEN** rows are selected and the user clicks the list's empty space below the last tab
- **THEN** nothing is selected but the active tab, which stays active

#### Scenario: Another tab from the keyboard
- **WHEN** rows are selected and the user presses Cmd+2
- **THEN** the second tab is active and nothing else is selected

#### Scenario: Esc
- **WHEN** rows are selected and the user presses Esc
- **THEN** they are still selected

### Requirement: The selection belongs to a window
Each window SHALL have its own selection, which is not kept when the window closes. A row that leaves the list, because its tab closed or moved to another Space, its folder closed or the pinned section collapsed, SHALL leave the selection.

#### Scenario: Two windows
- **WHEN** two windows show the same Space and the user Cmd+clicks "News" in the first
- **THEN** "News" is selected in the first window and not in the second

#### Scenario: A selected tab closes
- **WHEN** "News" and "Docs" are selected and a script closes the page of "News"
- **THEN** "Docs" is still selected, and Cmd+W closes "Docs" and the active tab only

#### Scenario: Its folder closes
- **WHEN** "Spec", in the open folder "Docs", is selected with a Today tab, and the user closes "Docs" by its row's button
- **THEN** "Spec" is no longer selected

### Requirement: Dragging a selection
A drag that starts on a selected row SHALL carry every selected row. The floating copy SHALL be one row's pill, with a second pill's edge under it and the count of rows on a red badge at its top-leading corner, as in Arc. The rows SHALL stay in place until the drop, and the line and the band SHALL show as for one row. A drag that starts on a row outside the selection SHALL carry that row alone and leave the selection as it is.

#### Scenario: Lifting three rows
- **WHEN** "A", "C" and "E" are selected and the user drags from the row of "C"
- **THEN** one pill follows the pointer with a badge reading 3, and the three rows stay where they are

#### Scenario: A row outside the selection
- **WHEN** "A", which is active, and "C" are selected and the user drags the row of "F" to another place in the list
- **THEN** "F" alone is dragged, "A" is still the active tab, and "C" is still selected with it

#### Scenario: Cancelling
- **WHEN** the user drags a selection and presses Esc
- **THEN** the list is as it was, with the same rows selected

### Requirement: Dropping a selection between rows
A selection dropped between rows SHALL put its rows there together, in their order in the list, whatever the order they were picked in. Each row SHALL become what a single row dropped there becomes (`sidebar`, `pinned-tabs`, `tab-folders`): pinned in the pinned section or in a folder, a Today tab below the divider, keeping its page. The active tab SHALL stay active.

#### Scenario: Among Today tabs
- **WHEN** Today lists "A" to "G", "A", "C" and "E" are selected, and the user drops them between "F" and "G"
- **THEN** Today lists "B", "D", "F", "A", "C", "E", "G"

#### Scenario: Picked in another order
- **WHEN** the user picks "E", then "C", and drops them with the active "A" between "F" and "G"
- **THEN** they land as "A", "C", "E"

#### Scenario: Into the pinned section
- **WHEN** the Today tabs "C", "A" and "E", listed in that order, are selected and dropped above the divider of a Space with no pinned tabs
- **THEN** the pinned section lists "C", "A", "E"

#### Scenario: Pinned and Today tabs together
- **WHEN** the pinned tab "Mail" and the Today tab "News" are selected and dropped below the last Today tab
- **THEN** "Mail" is no longer pinned, and Today ends with "Mail" and "News"

#### Scenario: Into a folder
- **WHEN** two Today tabs are selected and dropped on the middle of the row of the closed folder "Docs", which lists nothing
- **THEN** both are pinned, first in "Docs", in their order in the list

#### Scenario: Where they already are
- **WHEN** "A" and "B", next to each other, are selected and dropped between them
- **THEN** the list is as it was

### Requirement: Dropping a selection on the Space header or the favorites
A selection of tabs and splits dropped on the Space header SHALL pin them last in the Space, and dropped on the favorites SHALL make them favorites at the place of the drop, as one row dropped there (`pinned-tabs`, `favorites`), in their order in the list. The favorites' drop zone SHALL open for a selection as for one row.

#### Scenario: On the header
- **WHEN** a Space has the pinned tab "Mail" and the user drops the selected Today tabs "News" and "Docs" on its header
- **THEN** the pinned section lists "Mail", "News", "Docs"

#### Scenario: On the favorites
- **WHEN** a profile has two favorites and the user drops the selected Today tabs "News" and "Docs" between them
- **THEN** the favorites are the first, "News", "Docs" and the second, and neither tab is listed in Today

#### Scenario: A pinned tab among them
- **WHEN** the pinned tab "Mail" and the Today tab "News" are selected and dropped on the favorites
- **THEN** both are favorites, and "Mail" is no longer in the pinned section

### Requirement: A selection makes no split
A dragged selection of more than one row SHALL make no split. Over the middle of a tab's row, it SHALL go to the nearer place between rows, with no split preview (`split-view`). Over the page, the pill SHALL stay a pill, no drop zone SHALL open, and a drop there SHALL change nothing.

#### Scenario: Over a tab's row
- **WHEN** the user drags two selected Today tabs over the middle of the row of "News"
- **THEN** no preview shows, and the insertion line shows above or below the row

#### Scenario: Over the page
- **WHEN** the user drags two selected Today tabs over the page and drops them
- **THEN** the page didn't slide aside, no split is made, and the list and the selection are as they were

### Requirement: A selection with a folder
A selection with a folder in it SHALL drop only where each of its folders can go (`tab-folders`): in the pinned section or in a folder, not in a selected folder or one inside it, and not deeper than folders nest. Anywhere else, below the divider, on the Space header and on the favorites, no line or band SHALL show and the drop SHALL move nothing. A selected row inside a selected folder SHALL move with its folder.

#### Scenario: Within the pinned section
- **WHEN** the folder "Trip" and the Today tab "News" are selected and dropped above the first pinned tab
- **THEN** the pinned section starts with the two, in their order in the list, "News" pinned

#### Scenario: Below the divider
- **WHEN** the folder "Trip", a pinned tab and a Today tab are selected and dropped below the last Today tab
- **THEN** no line showed, and nothing moved, as in Arc

#### Scenario: Into itself
- **WHEN** the open folder "Trip" and a Today tab are selected and dragged between two tabs of "Trip"
- **THEN** no line shows, and a drop there moves nothing

#### Scenario: A folder and a tab in it
- **WHEN** the open folder "Docs" and its tab "Spec" are selected and dropped at the end of the pinned section
- **THEN** "Docs" is last, with "Spec" still in it

### Requirement: Which menu a right click opens
While more than one row is selected, a right click or Control+click on a selected row SHALL open the selection's menu, and the selection SHALL stay while it's open. On a row outside the selection, it SHALL open that row's own menu, and the selection SHALL stay unless a command from that menu changes the active tab.

#### Scenario: On a selected row
- **WHEN** "News" and "Docs" are selected with the active "Mail", and the user right-clicks "Docs"
- **THEN** the selection's menu opens, and the three rows are still selected

#### Scenario: On another row
- **WHEN** the user right-clicks the row of "Blog", which isn't selected
- **THEN** the menu of "Blog" opens, with Rename… and Close Tabs Below

#### Scenario: Dismissing the menu
- **WHEN** the user presses Esc with the selection's menu open
- **THEN** the menu closes and the rows are still selected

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

### Requirement: New Folder with N Items
New Folder with N Items, N being the count of selected rows with the plural form of the user's language, SHALL make an open folder at the end of the pinned section with the selected rows in it, in the list's order, Today tabs pinned, and show its name field as New Folder does (`tab-folders`). Windows that show no pins SHALL NOT offer it.

#### Scenario: Two Today tabs
- **WHEN** the Today tabs "G" and "F", listed in that order, are selected and the user chooses New Folder with 2 Items
- **THEN** the pinned section ends with an open folder "Untitled" holding "G" and "F", pinned, with its name selected for editing

#### Scenario: A folder among them
- **WHEN** the folder "Trip" and a Today tab are selected and the user chooses New Folder with 2 Items
- **THEN** the new folder holds "Trip", with everything in it, and the tab

### Requirement: Closing a selection
Close Tabs, and Cmd+W while more than one row is selected, SHALL close every selected tab as Close Tab in its own menu does: a Today tab closes, a pinned tab's page closes and its pin stays, each with its leave-page confirmation. A selected folder SHALL stay as it is. A row's × or − button and a middle click SHALL act on that row alone, and the other rows SHALL stay selected.

#### Scenario: Cmd+W
- **WHEN** the Today tab "Docs" is selected with the active Today tab "Mail" and the user presses Cmd+W
- **THEN** both close

#### Scenario: A pinned tab among them
- **WHEN** the pinned tab "Wiki", with an open page, and a Today tab are selected and the user chooses Close Tabs
- **THEN** the Today tab closes, and "Wiki" stays pinned with no open page

#### Scenario: A row's close button
- **WHEN** "K", "L" and the active "M" are selected and the user clicks the × of "L"
- **THEN** "L" closes, and "K" is still selected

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

### Requirement: Selections in incognito and guest windows
Incognito and guest windows SHALL select Today tabs as other windows do, and a dropped selection SHALL reorder them. The selection's menu there SHALL offer Copy Links, Mute or Unmute, Duplicate and Close Tabs, with no Pin Tabs, Move to › or folder item.

#### Scenario: The menu
- **WHEN** two tabs are selected in an incognito window and the user right-clicks one
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, a divider and Close Tabs
