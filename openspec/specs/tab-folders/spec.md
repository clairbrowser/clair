# tab-folders Specification

## Purpose

Folders group the pinned tabs of a Space, as in Arc: a folder sits in the Space's pinned section among its pinned tabs, or in another folder, up to 7 deep. It holds pinned tabs, pinned splits and folders, and opens and closes to show or hide them. Closed, it still lists the tabs in use.

## Requirements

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

### Requirement: Creating a folder in place
New Folder in the footer's + menu, the Space header's menu and the sidebar's own menu SHALL add an open, empty folder named "Untitled" at the end of the Space's pinned section, and show its name in a field with the text selected and the placeholder "Folder Title". Return or the field losing focus SHALL keep the name; Esc or an empty name SHALL keep "Untitled". When its row isn't wholly in view, the list SHALL scroll it to the middle in 0.25 seconds, or at once with Reduce Motion on.

#### Scenario: From the + menu
- **WHEN** "Work" has the pinned tabs "Mail" and "Docs", and the user chooses New Folder in the footer's + menu, types "Trip" and presses Return
- **THEN** the pinned section lists "Mail", "Docs" and the open, empty folder "Trip"

#### Scenario: Esc
- **WHEN** the user chooses New Folder in the Space header's menu and presses Esc
- **THEN** the folder "Untitled" stays, last in the pinned section

#### Scenario: Out of view
- **WHEN** the end of the pinned section is scrolled out of view and the user chooses New Folder
- **THEN** the list scrolls until the new folder's row, with its field, is in the middle, or as near it as the list goes

#### Scenario: Whatever is selected
- **WHEN** the first of three pinned tabs is selected and the user chooses New Folder
- **THEN** the folder is added after the third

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

### Requirement: The folder row
A folder's row SHALL show a folder icon and its name, in medium weight. Its items SHALL be listed under it while it's open, indented 16 pt from it. The icon SHALL be drawn open while the folder is open, closed while it's closed, and closed with "•••" while it's closed and lists a tab. The icon SHALL have Arc's closed and open shapes, 16 pt closed, shaded towards the bottom, tinted with the Mac's accent colour in Light Mode and drawn in greys in Dark Mode.

#### Scenario: Open
- **WHEN** the folder "Docs" holds "Spec" and "Plan" and is open
- **THEN** its row shows the open icon, and "Spec" and "Plan" are listed under it, indented

#### Scenario: Closed with an open tab
- **WHEN** "Docs" is closed and lists "Spec"
- **THEN** its icon shows "•••"

#### Scenario: Nested
- **WHEN** the open folder "Docs" holds the open folder "Drafts", which holds "Plan"
- **THEN** the row of "Drafts" is indented 16 pt, and the row of "Plan" 32 pt

#### Scenario: An open tab deeper in
- **WHEN** "Docs" is closed and holds "Drafts", which holds "Plan", and the window shows "Plan"
- **THEN** the icon of "Docs" shows "•••"

#### Scenario: Closed with an open tab it doesn't list
- **WHEN** "Docs" is closed and lists nothing, though the page of "Spec" is open
- **THEN** its icon is the closed one, without "•••"

#### Scenario: Light Mode
- **WHEN** the sidebar is in Light Mode and the accent colour is blue
- **THEN** a folder's icon has a blue outline, a lighter blue back and a front that's nearly white

#### Scenario: Dark Mode
- **WHEN** the sidebar is in Dark Mode and the accent colour is blue
- **THEN** a folder's icon has a pale grey outline, and a back and a front of one dark grey, a little lighter than the sidebar

#### Scenario: Another accent colour
- **WHEN** the sidebar is in Light Mode and the user changes the Mac's accent colour to green
- **THEN** every folder's icon is tinted green, without a relaunch

### Requirement: Opening and closing a folder
A click on a folder's row SHALL open it if it's closed, whether or not it lists tabs, and close it if it's open. A closed folder SHALL hide its items, except the tabs of "What a closed folder lists". Each folder SHALL remember whether it's open, in every window of the Mac and across relaunches, without changing it on other Macs. A new folder SHALL be open.

#### Scenario: Closing
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", neither page open, and the user clicks its row
- **THEN** neither tab is listed

#### Scenario: Open tabs
- **WHEN** the window shows "Spec", the page of "Plan" isn't open, and the user closes "Docs"
- **THEN** "Spec" stays listed under "Docs", and "Plan" isn't

#### Scenario: Opening a folder that lists the shown tab
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan" and lists "Spec", which the window shows, and the user clicks the row of "Docs"
- **THEN** "Docs" is open and lists "Spec" and "Plan"

#### Scenario: After a relaunch
- **WHEN** the user closes "Docs", quits and relaunches
- **THEN** "Docs" is closed in every window

#### Scenario: An open tab in a nested folder
- **WHEN** "Docs" holds the folder "Drafts", which holds "Plan", the window shows "Plan", and the user closes "Docs"
- **THEN** "Plan" is listed right under "Docs", indented 16 pt, and "Drafts" isn't listed

#### Scenario: Opening the outer folder again
- **WHEN** "Docs" holds "Drafts", which is closed, and "Notes", which is open, and the user closes "Docs" and opens it again
- **THEN** "Drafts" is closed and "Notes" is open

### Requirement: Renaming a folder with a double-click
Two clicks on a folder's name within 0.25 seconds SHALL turn the name into its field, selected, as Rename… does, and leave the folder open or closed as it was before them. Two slower clicks, or two on its icon, SHALL each open or close the folder.

#### Scenario: Two quick clicks on the name
- **WHEN** the user clicks the name of the closed folder "Docs" twice within 0.25 seconds, types "Specs" and presses Return
- **THEN** the row reads "Specs", and the folder is closed

#### Scenario: Two slower clicks
- **WHEN** the user clicks the name of the closed folder "Docs" twice, 0.4 seconds apart
- **THEN** the folder opens and closes, and no field shows

#### Scenario: On the icon
- **WHEN** the user clicks the icon of the closed folder "Docs" twice within 0.25 seconds
- **THEN** the folder opens and closes, and no field shows

### Requirement: Folders in a collapsed pinned section
Collapsing the pinned section SHALL hide its folders with its pinned tabs, except the active row, even when it's in a folder. A Space with folders and no other pinned tabs SHALL show the header's chevron. Expanding the section SHALL show each folder open or closed as it was.

#### Scenario: Collapsing with folders
- **WHEN** a Space has the pinned tab "Mail" and the open folder "Docs" holding the active tab "Spec", and the user clicks the header's chevron
- **THEN** only "Spec" is listed above the divider, and expanding again shows "Mail", "Docs" open and "Spec"

#### Scenario: Folders only
- **WHEN** a Space's only pinned item is the empty folder "Ideas", and the pointer is over its header
- **THEN** the header shows the chevron

### Requirement: Close This Folder
While a closed folder lists a tab, hovering the folder's row SHALL show a − button with the tooltip "Close This Folder", as in Arc. Clicking it SHALL close the pages of the tabs it lists, each with its leave-page confirmation, and keep the tabs where they are, a pinned split as a split. The window SHALL then show the next tab as `spaces` defines.

#### Scenario: Closing the folder's pages
- **WHEN** the closed folder "Docs" lists "Spec", which is selected, and "Plan", and the user clicks −
- **THEN** both pages close, both tabs stay in "Docs", and the window shows the next tab

#### Scenario: No open tabs
- **WHEN** no tab in "Docs" is open and the pointer is over its row
- **THEN** the row shows no − button

#### Scenario: A nested folder's pages
- **WHEN** "Docs" holds "Spec" and the folder "Drafts" with "Plan", "Docs" is closed and lists both, and the user clicks − on "Docs"
- **THEN** both pages close, "Spec" stays in "Docs" and "Plan" in "Drafts"

#### Scenario: An open tab it doesn't list
- **WHEN** the pages of "Spec" and "Plan" in the open folder "Docs" are open, the window shows "Spec", the user closes "Docs", which then lists only "Spec", and clicks −
- **THEN** the page of "Spec" closes, the page of "Plan" stays open, and "Docs" lists nothing

#### Scenario: An open folder
- **WHEN** "Docs" is open, the page of "Spec" is open, and the pointer is over the row of "Docs"
- **THEN** the row shows no − button

### Requirement: Dragging tabs into a folder
A Today tab, pinned tab or favorite dropped on a folder SHALL go into it with its page and selection: first, on the middle half of its row, open or closed, or the lower edge of an open one's that holds something; just before the first tab listed, in that tab's own folder, on the lower edge of a closed one's; or between the rows listed under it. A Today tab or favorite SHALL become a pinned tab. Over the middle half of a folder's row, an accent band SHALL cover it.

#### Scenario: On the row
- **WHEN** the closed folder "Docs" holds "Spec" and lists nothing, and the user drops a Today tab on the middle of its row
- **THEN** the tab is pinned, first in "Docs", before "Spec", with its page, and "Docs" lists it if the window shows it

#### Scenario: On an open, empty folder's row
- **WHEN** the user drags a Today tab over the middle of the row of the open, empty folder "Ideas" and drops it
- **THEN** the band covered the row, and the tab is pinned in "Ideas"

#### Scenario: On the middle of a closed folder that lists a tab
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan" and lists "Plan", and the user drops a Today tab on the middle of its row
- **THEN** the band covered the row, and the tab is first in "Docs", before "Spec"

#### Scenario: On the lower edge of a closed folder that lists a tab
- **WHEN** the closed folder "Docs" lists "Plan", and the user drags a Today tab over the lower edge of its row and drops it
- **THEN** the insertion line showed under the row, as far in as "Plan", with no band, and the tab is in "Docs", just before "Plan"

#### Scenario: On an open folder's row
- **WHEN** the open folder "Docs" holds "Spec", and the user drops a Today tab on the middle or the lower edge of its row
- **THEN** the tab is pinned, first in "Docs", before "Spec"

#### Scenario: The upper edge of an open folder's row
- **WHEN** the open folder "Docs" holds "Spec", and the user drops a Today tab on the upper edge of its row
- **THEN** the tab is pinned just above "Docs", outside it

#### Scenario: Below the last tab
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", and the user drops a Today tab just below "Plan"
- **THEN** the tab is the third in "Docs"

#### Scenario: A favorite
- **WHEN** the closed folder "Docs" lists nothing, and the user drops the favorite "Calendar" on the middle of its row
- **THEN** "Calendar" leaves the grid and is the first tab in "Docs"

#### Scenario: The band over a closed folder
- **WHEN** the closed folder "Docs" lists nothing, and the user drags a Today tab over the middle of its row
- **THEN** a band in the accent color covers the row across the sidebar, with no hover pill and no insertion line

#### Scenario: No band at an open folder's edge
- **WHEN** the user drags a Today tab over the lower edge of the row of the open folder "Docs", which holds "Spec"
- **THEN** the insertion line shows under the row, as far in as the folder's tabs, and no band shows

#### Scenario: A folder dragged over a folder
- **WHEN** the closed folder "Docs" lists nothing, and the user drags the folder "Trip" over the middle of its row
- **THEN** the band covers the row, as for a tab, and no insertion line shows

### Requirement: Dragging tabs out of a folder
A tab of a folder dragged elsewhere in the pinned section SHALL be a pinned tab there, outside the folder, and in another folder when the place is in one; dragged below the divider, it SHALL be unpinned there; dragged to favorites or the Space header, it SHALL follow `favorites` and `pinned-tabs`. It SHALL keep its page.

#### Scenario: Above the folder
- **WHEN** "Docs" holds "Spec", and the user drags "Spec" above "Docs"
- **THEN** "Spec" is a pinned tab just before "Docs", outside it

#### Scenario: Into Today
- **WHEN** the user drags "Spec" below the divider, above the first Today tab
- **THEN** "Spec" is the first Today tab, with its page

#### Scenario: Into the folder around it
- **WHEN** the open folder "Docs" holds the open folder "Drafts" first, which holds "Plan", and the user drags "Plan" above "Drafts"
- **THEN** "Plan" is in "Docs", just before "Drafts"

### Requirement: Reordering folders
A folder SHALL be draggable within its Space's pinned section, with everything in it, and into, within and out of other folders by the same places as a tab ("Dragging tabs into a folder"), with the same band and line. A folder dropped where it can't go ("Folders inside folders"), below the divider, on the favorites or on the Space header SHALL stay where it was, and neither band nor line SHALL show there.

#### Scenario: Moving a folder
- **WHEN** the pinned section lists "Mail" and then the folder "Docs", and the user drags "Docs" above "Mail"
- **THEN** it lists "Docs", with its tabs, then "Mail"

#### Scenario: Into Today
- **WHEN** the user drops "Docs" below the divider
- **THEN** "Docs" stays where it was

#### Scenario: Into a closed folder
- **WHEN** the closed folder "Docs" lists nothing, and the user drops the folder "Trip", holding "Flights", on the middle of its row
- **THEN** the accent band covered the row, and "Trip" is the first item in "Docs", still holding "Flights"

#### Scenario: Between an open folder's tabs
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", and the user drops the folder "Trip" between them
- **THEN** "Docs" holds "Spec", "Trip" and "Plan"

#### Scenario: Out of a folder
- **WHEN** "Docs" holds the folder "Drafts", and the user drags "Drafts" above "Docs"
- **THEN** "Drafts" is just before "Docs", outside it, with its tabs

### Requirement: Folder menu
A folder's context menu SHALL offer New Nested Folder… and Turn "<name>" into Space, then a divider, Rename…, then a divider, Duplicate and Move to ›, then a divider and Delete. Move to › SHALL list the other Spaces, with no Favorites, since favorites hold no folders, and SHALL be absent with one Space. Rename… SHALL show the name in its field, selected, as when the folder was created.

#### Scenario: The menu
- **WHEN** there are two Spaces and the user right-clicks the folder "Docs"
- **THEN** the menu offers New Nested Folder…, Turn "Docs" into Space, Rename…, Duplicate, Move to and Delete, in that order

#### Scenario: Renaming
- **WHEN** the user chooses Rename…, types "Specs" and presses Return
- **THEN** the folder's row reads "Specs"

### Requirement: Duplicating a folder
Duplicate SHALL add a folder with the same name directly after the folder, holding a copy of everything in it, at every depth and in order, the tabs with their pinned URLs, names and custom icons (`tab-icons`), none of them open. The copy and every folder in it SHALL be closed, as in Arc.

#### Scenario: Duplicate
- **WHEN** the folder "Docs" holds "Spec", which is open, and the user chooses Duplicate
- **THEN** a second "Docs", closed, follows the first, holding "Spec" not open, and the first "Spec" stays as it was

#### Scenario: With a nested folder
- **WHEN** "Docs" holds the open folder "Drafts" with "Plan", and the user chooses Duplicate on "Docs"
- **THEN** the second "Docs" holds a closed folder "Drafts" with "Plan", not open

#### Scenario: A tab with a custom icon
- **WHEN** the folder "Docs" holds "Spec" with the icon 📐, and the user chooses Duplicate
- **THEN** "Spec" in the second "Docs" shows 📐 too

### Requirement: Moving a folder to another Space
Choosing a Space in its menu's Move to › SHALL move the folder, with everything in it, to the end of the chosen Space's pinned section. Open tabs SHALL keep their pages within a profile; across profiles, `profiles` applies. Moving the folder holding the window's active tab SHALL switch the window to that Space; moving another SHALL show "Folder was moved to" and the Space's name.

#### Scenario: Moving a folder
- **WHEN** the window shows "Mail" in "Work", and the user moves the folder "Docs" to "Home"
- **THEN** "Work" no longer lists "Docs", "Home" lists it last in its pinned section, and a notice says "Folder was moved to Home"

#### Scenario: A nested folder
- **WHEN** "Docs" in "Work" holds the folder "Drafts" with "Plan", and the user moves "Drafts" to "Home"
- **THEN** "Docs" stays in "Work" without "Drafts", and "Home" lists "Drafts", with "Plan", last in its pinned section, outside any folder

### Requirement: Turning a folder into a Space
Turn "<name>" into Space SHALL add a Space named after the folder, without an icon, using the folder's Space's profile, after the last Space. The folder's items SHALL become its pinned section, in order, the tabs keeping their pages and the folders what they hold, and the folder SHALL be removed. The window SHALL then show the new Space. It SHALL ask for no confirmation.

#### Scenario: Turning a folder into a Space
- **WHEN** "Work" has the folder "Trip" holding "Flights", which is open, and "Hotels", and the user chooses Turn "Trip" into Space
- **THEN** a Space "Trip" is last in the switcher, the window shows it with the pinned tabs "Flights", with its page, and "Hotels", and "Work" no longer lists "Trip"

#### Scenario: An empty folder
- **WHEN** the user turns the empty folder "Ideas" into a Space
- **THEN** the window shows the new Space "Ideas", with no pinned tabs

#### Scenario: With a nested folder
- **WHEN** "Trip" holds "Flights" and the folder "Hotels" with "Rome", and the user turns "Trip" into a Space
- **THEN** the pinned section of the Space "Trip" lists "Flights" and the folder "Hotels", which holds "Rome"

### Requirement: Deleting a folder
Delete SHALL remove a folder with no tabs, at any depth, at once. For any other it SHALL first ask, in a dialog titled "Delete your "<name>" folder?", with the message "Deleting this folder removes the tabs inside it.", Cancel and a destructive Delete Folder. On Delete Folder, the folder and everything in it SHALL be removed, and the open pages closed.

#### Scenario: An empty folder
- **WHEN** the user chooses Delete on the empty folder "Ideas"
- **THEN** "Ideas" is removed without a dialog

#### Scenario: A folder with tabs
- **WHEN** the user chooses Delete on "Docs", which holds "Spec", open, and "Plan", and chooses Delete Folder
- **THEN** "Docs", "Spec" and "Plan" leave the sidebar, and the page of "Spec" closes

#### Scenario: Cancelled
- **WHEN** the user chooses Cancel
- **THEN** "Docs" and its tabs are untouched

#### Scenario: Tabs in a nested folder only
- **WHEN** "Docs" holds only the folder "Drafts", which holds "Plan", and the user chooses Delete on "Docs"
- **THEN** the dialog asks first, and on Delete Folder "Docs", "Drafts" and "Plan" leave the sidebar

#### Scenario: Empty folders only
- **WHEN** "Docs" holds only the empty folder "Drafts", and the user chooses Delete on "Docs"
- **THEN** both are removed without a dialog

### Requirement: Restoring a deleted folder
Restore Last Closed Tab SHALL bring back the most recently deleted folder, when it's newer than any other closed tab, with its name, everything in it and whether each folder was open, at its place in its Space or folder, or at the end of the pinned section when its place is gone or now too deep for it. If tabs in it were open, it SHALL also reopen the page of the last one closed.

#### Scenario: Bringing it back
- **WHEN** the user deleted "Docs", the second item of the pinned section, holding "Spec" and "Plan", and chooses Restore Last Closed Tab
- **THEN** "Docs" is the second item again, holding "Spec" and "Plan"

#### Scenario: With an open tab
- **WHEN** "Spec" was open when the user deleted "Docs", and the user chooses Restore Last Closed Tab
- **THEN** "Docs" comes back holding "Spec" and "Plan", and the page of "Spec" is open again

#### Scenario: A nested folder
- **WHEN** the user deleted "Docs", which held the closed folder "Drafts" with "Plan", and chooses Restore Last Closed Tab
- **THEN** "Docs" is back in its place, holding "Drafts", closed, which holds "Plan"

#### Scenario: The folder around it is gone
- **WHEN** the user deleted "Drafts" from "Docs", "Docs" was then turned into a Space, and the user restores "Drafts"
- **THEN** "Drafts" is last in the pinned section of the Space "Docs" was in

### Requirement: Folders after a relaunch
Folders SHALL come back after every relaunch and after a crash, in their Spaces and order, with their names and everything in them in order, at every depth, whichever windows come back.

#### Scenario: Relaunch
- **WHEN** the user quits with the folder "Docs" holding "Spec" and "Plan" in "Work", and relaunches
- **THEN** "Work" lists "Docs" in its place, holding "Spec" and "Plan"

#### Scenario: Nested folders
- **WHEN** the user quits with folders nested seven deep, a tab in the seventh, and relaunches
- **THEN** the folders are nested as they were, with the tab in the seventh

### Requirement: Folder open and close animation
Opening a folder SHALL slide the rows it shows, its folders' and their tabs' included, down from under its row as one block, each hidden until it has passed the row's lower edge, the rows below moving down with them. Closing it SHALL slide the rows it hides up under its row the same way, their titles showing, the rows below following. Each SHALL take about 0.2 seconds for any number of rows, as in Arc, also while the list scrolls. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan", "Mail" is listed below it, and the user clicks its row
- **THEN** "Spec" and "Plan" slide down from under "Docs", and "Mail" moves down with them, within about 0.2 seconds

#### Scenario: Opening, partway
- **WHEN** "Docs" is halfway through opening
- **THEN** "Plan" shows just below "Docs" with "Mail" right under it, "Spec" is still hidden, and no row is drawn over "Docs" or over "Mail"

#### Scenario: Closing
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", neither page open, and the user clicks its row
- **THEN** "Spec" and "Plan" slide up under "Docs" with their titles showing, and the rows below follow them up

#### Scenario: Closing, partway
- **WHEN** "Docs" is halfway through closing
- **THEN** "Plan" still shows just below "Docs", with its title, and "Mail" right under it

#### Scenario: Closing with an open tab
- **WHEN** the window shows "Spec", the page of "Plan" isn't open, and the user closes "Docs"
- **THEN** "Plan" slides away, and "Spec" stays listed under "Docs"

#### Scenario: A list that scrolls
- **WHEN** the list has more rows than fit and the user opens a folder
- **THEN** its tabs slide down as in a list that fits

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens a folder
- **THEN** its tabs are listed at once

#### Scenario: A folder with many tabs
- **WHEN** the user opens a folder that holds thirty tabs
- **THEN** they slide down in the time two would take, moving faster, and the icon opens as it does for two

#### Scenario: A nested folder
- **WHEN** the closed folder "Docs" holds the open folder "Drafts" with "Plan", no page open, and the user clicks the row of "Docs"
- **THEN** "Drafts" and "Plan" slide down together from under "Docs"

### Requirement: Folders inside folders
Folders SHALL nest up to 7 deep, counting the outermost folder, as in Arc and Dia. A folder that a command or a drop would put deeper, itself or any folder inside it, SHALL NOT go there. A folder SHALL NOT go inside itself or a folder it holds.

#### Scenario: Seven deep
- **WHEN** "A" holds "B", and so on down to "F", the sixth, and the user adds the folder "G" to "F"
- **THEN** "G" is in "F", and can hold pinned tabs and splits

#### Scenario: An eighth
- **WHEN** the user drags the folder "Trip" over the middle of the row of "G", the seventh deep
- **THEN** neither a band nor an insertion line shows, and a drop there leaves "Trip" where it was

#### Scenario: Beside the seventh
- **WHEN** "Trip" holds no folder, "G" lists nothing, and the user moves the drag from the middle of the row of "G" to its upper or lower edge
- **THEN** the insertion line shows above or below "G", and a drop there puts "Trip" there, in "F"

#### Scenario: A folder that holds folders
- **WHEN** "Trip" holds the folder "Flights", and the user drops "Trip" between two tabs of "F", the sixth deep
- **THEN** "Trip" stays where it was, since "Flights" would be eighth

#### Scenario: Into itself
- **WHEN** "Docs" holds the open folder "Specs", and the user drops "Docs" between the tabs of "Specs"
- **THEN** "Docs" stays where it was

### Requirement: Drops where nested folders end
A drop just below the last row listed under a folder, open or closed, SHALL go right after that row's item, in the folder that holds it, as in Arc. Where several open folders end at that row, that is the innermost. A drop just below the row of a folder that lists nothing, closed or open and empty, SHALL go right after that folder, outside it.

#### Scenario: Below the last tab of a nested folder
- **WHEN** the open folder "Docs" holds the open folder "Drafts" last, which holds "Plan", and the user drops a Today tab just below "Plan"
- **THEN** the tab is the second in "Drafts"

#### Scenario: Below a closed folder's listed tab
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan" and lists only "Spec", and the user drops a Today tab just below "Spec"
- **THEN** the tab is in "Docs", between "Spec" and "Plan"

#### Scenario: Below an open, empty folder
- **WHEN** the open folder "Docs" holds the open, empty folder "Drafts" last, and the user drops a Today tab on the lower edge of the row of "Drafts"
- **THEN** the insertion line showed as far in as the row of "Drafts", and the tab is in "Docs", after "Drafts"

#### Scenario: Below a closed nested folder
- **WHEN** the open folder "Docs" holds the closed folder "Drafts" last, which lists no tab, and the user drops a Today tab just below the row of "Drafts"
- **THEN** the tab is in "Docs", after "Drafts"

### Requirement: What a closed folder lists
A closed folder SHALL list under it, as in Arc, the open tabs in it, at any depth, that a window shows or has shown since the folder closed. They SHALL be indented as its own tabs, without the rows of the folders in it. Of them, a folder that closes SHALL list only those a window shows, and so SHALL a relaunch. The pages of the tabs it doesn't list SHALL stay open. A closed folder in it SHALL keep what it lists itself, and list it again once the outer folder opens.

#### Scenario: The tab the window shows
- **WHEN** the pages of "Spec" and "Plan" in the open folder "Docs" are open, the window shows "Spec", and the user closes "Docs"
- **THEN** "Docs" lists "Spec" only, and the page of "Plan" stays open

#### Scenario: Another tab selected since
- **WHEN** the closed folder "Docs" lists "Spec", which the window shows, and the user selects a Today tab
- **THEN** "Docs" still lists "Spec"

#### Scenario: Closing it from another tab
- **WHEN** the page of "Spec" in the open folder "Docs" is open, the window shows a Today tab, and the user closes "Docs"
- **THEN** "Docs" lists nothing, and the page of "Spec" stays open

#### Scenario: A tab shown from elsewhere
- **WHEN** the closed folder "Docs" lists nothing, and the user switches to its tab "Plan" from the command bar
- **THEN** "Docs" stays closed and lists "Plan"

#### Scenario: A closed folder in it
- **WHEN** the open folder "Docs" holds the closed folder "Drafts", which lists "Plan", the window shows a Today tab, and the user closes "Docs" and opens it again
- **THEN** "Docs" listed nothing while it was closed, and "Drafts" is closed and lists "Plan"

#### Scenario: A listed page closes
- **WHEN** the closed folder "Docs" lists "Spec", and the page of "Spec" closes
- **THEN** "Docs" no longer lists "Spec"

### Requirement: A closed folder keeps a playing or recording tab listed
A closed folder SHALL also list a tab in it, at any depth, while its page or its Peek's plays sound, muted or not, uses the camera or the microphone, or is shared, so the row's speaker button and recording dot stay in view. Once that ends, the folder SHALL list the tab only if "What a closed folder lists" has it.

#### Scenario: Playing as the folder closes
- **WHEN** "Song" in the open folder "Music" plays sound, the window shows a Today tab, and the user closes "Music"
- **THEN** "Music" lists "Song" with its speaker button, and its icon shows "•••"

#### Scenario: Starting in a closed folder
- **WHEN** the closed folder "Music" lists nothing, and the page of "Song" in it, which is open, starts to play
- **THEN** "Music" lists "Song"

#### Scenario: It stops
- **WHEN** "Music" lists "Song" only because it plays, and the sound ends
- **THEN** "Music" no longer lists "Song", and the page of "Song" stays open

#### Scenario: A call
- **WHEN** "Meeting" in the open folder "Work" uses the microphone, the window shows a Today tab, and the user closes "Work"
- **THEN** "Work" lists "Meeting" with its recording dot

### Requirement: New Nested Folder
New Nested Folder… in a folder's menu SHALL open the folder if it's closed, add an open, empty folder named "Untitled" at its end, and show its name in its field as New Folder does. The item SHALL be disabled on a folder that is seventh deep.

#### Scenario: Adding one
- **WHEN** the closed folder "Docs" holds "Spec", and the user chooses New Nested Folder… in its menu, types "Drafts" and presses Return
- **THEN** "Docs" is open and lists "Spec" and then the open, empty folder "Drafts"

#### Scenario: At the limit
- **WHEN** the user right-clicks a folder that is seventh deep
- **THEN** New Nested Folder… is disabled

### Requirement: Deep rows in a narrow sidebar
A row SHALL keep its full indent at every sidebar width, as in Arc. As its room shrinks, its title SHALL be cut short and then go, and its icon SHALL stay whole. A button the row shows on hover SHALL show there too, moving the icon towards the leading edge, past the pill's edge if need be. A speaker button SHALL show where the row has room for it beside the icon and that button.

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is at its narrowest and the selected tab is listed under seven open folders
- **THEN** its row is indented 112 pt and shows its icon alone, in a pill just wide enough for it

#### Scenario: Its button
- **WHEN** the pointer is over that row
- **THEN** its button shows at the pill's trailing end, and its icon moves beside it, whole, reaching a little past the pill's leading edge
- **AND** a click on the icon or the pill selects the tab, and a click on the button does what the button does

#### Scenario: The default width
- **WHEN** the sidebar has its default width and a tab is listed under seven open folders
- **THEN** each folder's row is 16 pt further in than the one that holds it, and the tab's 16 pt further in than the seventh's

### Requirement: Folder icon animation
As a folder opens, its icon's front SHALL lean out from the closed drawing to the open one, and as it closes, swing back, starting with the rows' slide and taking as long, as in Arc. The "•••" of a closed folder that lists a tab SHALL fade out as it opens and in as it closes. An icon whose folder didn't just open or close SHALL be drawn in its state at once. With Reduce Motion, the icon SHALL change at once.

#### Scenario: Opening
- **WHEN** the user clicks the closed folder "Docs"
- **THEN** its icon's front leans out to the open drawing within about 0.2 seconds, while its tabs slide down

#### Scenario: Closing with a listed tab
- **WHEN** the window shows "Spec" and the user closes "Docs"
- **THEN** the icon's front swings back to the closed drawing while "•••" fades in

#### Scenario: An empty folder
- **WHEN** the user clicks the closed folder "Reading", which holds nothing
- **THEN** its icon leans open the same way, though no row moves

#### Scenario: A folder that comes into view
- **WHEN** the user scrolls an open folder into view, or switches to a Space that has one
- **THEN** its icon is the open one from the first frame

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens a folder
- **THEN** its icon is the open one at once

### Requirement: The popover beside a closed folder
While the pointer rests on a closed folder's row, a popover SHALL show beside the sidebar, over the page, as in Arc: a search field with the placeholder "Search" and the folder's name, such as "Search Docs…", over a list of the folder's tabs.

#### Scenario: A closed folder
- **WHEN** the closed folder "Docs" holds "Spec", "Plan" and "Notes", and the pointer rests on its row
- **THEN** a popover beside the sidebar shows a field reading "Search Docs…" over the three tabs

#### Scenario: A folder that lists a tab
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan" and lists "Plan", and the pointer rests on its row
- **THEN** the popover shows both, and the row of "Docs" still shows its − button

#### Scenario: The sidebar revealed
- **WHEN** the sidebar is hidden and revealed beside the window, and the pointer rests on a closed folder's row
- **THEN** the popover shows beside the revealed sidebar

### Requirement: The popover's tabs
The popover SHALL list every pinned tab in the folder, at any depth, in the sidebar's order, as one flat list without rows for the folders in it, and each pinned split as one row. A row SHALL show the tab's icon and its name, or else its title, as its row in the sidebar does. A split's SHALL show an icon for each page, 20 points apart, and its name, or else both titles with a line between, the longer cut first where they don't fit.

#### Scenario: The order
- **WHEN** "Docs" holds "Spec" and then "Plan", and "Plan" was shown last
- **THEN** the popover lists "Spec" and then "Plan"

#### Scenario: Nested folders
- **WHEN** "Docs" holds "Spec", then the folder "Drafts", which holds "Plan", then "Notes"
- **THEN** the popover lists "Spec", "Plan" and "Notes", and not "Drafts"

#### Scenario: A split
- **WHEN** "Docs" holds a pinned split of "News" and "Plan"
- **THEN** the popover lists them in one row, with both icons and then "News", a line and "Plan"

#### Scenario: A named split
- **WHEN** the user has named that split "Reading"
- **THEN** its row shows both icons and "Reading"

### Requirement: Icons in the popover
A row's icon in the popover SHALL be the one the tab's row in the sidebar shows (`pinned-tabs`): its custom icon (`tab-icons`), or else, away from its pinned URL, the current page's. A tab without a favicon SHALL show the faint square of "A row without a favicon" (`sidebar`), or a spinner while its page loads.

#### Scenario: Away from the pinned URL
- **WHEN** "Spec", in the closed folder "Docs", shows a page of another site
- **THEN** its row in the popover shows that page's icon and title

#### Scenario: A tab without a favicon
- **WHEN** "Docs" holds "Spec", whose page has no favicon and isn't loading
- **THEN** the row of "Spec" in the popover shows a faint square before its name

#### Scenario: A custom icon
- **WHEN** "Spec", in the closed folder "Docs", has the icon 📐
- **THEN** its row in the popover shows 📐

### Requirement: Buttons on the popover's rows
A row under the pointer SHALL show the button its tab's row shows in the sidebar, with its tooltip: − ("Close and Keep Pinned") on the selected tab and × ("Remove Pin") on any other, its page open or not, as `pinned-tabs` defines. On a split it SHALL be the split's own button, for both pages, as `split-view` defines. A click on it SHALL do what it does in the sidebar and SHALL NOT show the tab. The popover SHALL stay open with the text typed, and go when the folder has no tab left.

#### Scenario: A tab that isn't open
- **WHEN** the popover of "Docs" shows "Spec" and "Plan", neither open, and the pointer is on "Plan"
- **THEN** the row of "Plan" shows ×, with the tooltip "Remove Pin"

#### Scenario: Removing a tab
- **WHEN** the user clicks × on "Plan" in the popover
- **THEN** "Plan" leaves the folder and the popover, which stays open showing "Spec", and the window keeps its tab

#### Scenario: The selected tab
- **WHEN** the window shows "Plan", and the user clicks − on "Plan" in the popover
- **THEN** its page closes, the window shows the next tab, and "Plan" stays in the popover and shows × under the pointer

#### Scenario: An open tab that isn't selected
- **WHEN** the page of "Plan" is open, another tab is selected, and the user clicks × on "Plan" in the popover
- **THEN** "Plan" leaves the folder and the popover, its page closes, and the window keeps its tab

#### Scenario: A page of a split
- **WHEN** the window shows the pinned split of "News" and "Plan", and the user clicks − on its row in the popover
- **THEN** both pages close, and the row stays

#### Scenario: While searching
- **WHEN** the user has typed "pl", the popover lists "Plan" and "Planner", and the user clicks × on "Plan"
- **THEN** it lists "Planner", with "pl" still in the field and the keyboard still there

#### Scenario: The last tab
- **WHEN** the popover shows the folder's only tab, which isn't selected, and the user clicks its ×
- **THEN** the tab leaves the folder, and the popover goes

### Requirement: The popover's place and size
The popover SHALL be centred vertically on the folder's row, moved up or down as far as it takes to stay inside the window. It SHALL be as tall as its tabs need, up to six, and no taller than the window; more SHALL scroll. It SHALL keep its size while the user searches.

#### Scenario: Few tabs
- **WHEN** the popover shows for a folder of two tabs, in the middle of the sidebar
- **THEN** it shows both without scrolling, its middle level with the folder's row

#### Scenario: Many tabs
- **WHEN** the folder holds fourteen tabs
- **THEN** the popover shows six, and scrolls to the rest

#### Scenario: Near the window's bottom
- **WHEN** the folder's row is the last that fits in the sidebar, and the folder holds eight tabs
- **THEN** the whole popover shows inside the window

#### Scenario: Searching
- **WHEN** the popover of fourteen tabs shows, and the user types a text that one tab matches
- **THEN** the popover shows that tab, at the size it had

### Requirement: Searching a folder
The field SHALL have the keyboard as the popover shows, so typing searches at once. The list SHALL keep the tabs whose name, title or URL contains the text, in any case, in the same order, and a split when its name or either page's does. With none, it SHALL show "No tabs matching that search".

#### Scenario: By title
- **WHEN** "Docs" holds "Walnut" and "Kiwi", and the user types "WAL" in its popover
- **THEN** it lists "Walnut" only

#### Scenario: By URL
- **WHEN** "Docs" holds "Spec" at `docs.example/spec` and "Plan" at `wiki.example/plan`, and the user types "wiki"
- **THEN** it lists "Plan" only

#### Scenario: No match
- **WHEN** the user types "ir", and no tab holds those letters together
- **THEN** it shows "No tabs matching that search"

#### Scenario: Emptying the field
- **WHEN** the user deletes what they typed
- **THEN** every tab is listed again

### Requirement: Choosing a tab in the popover
The first row SHALL be highlighted as the popover shows and after each change of the text. Down and Up SHALL move the highlight and go round at the ends. Return, or a click on a row, SHALL show that tab, loading its page if it isn't open, and close the popover; a split's row SHALL show the split. The folder SHALL stay closed and list the tab. The row under the pointer SHALL be highlighted too. A row's menu SHALL hold Copy Link, or a split's Copy Links, and rows SHALL NOT be draggable.

#### Scenario: A click
- **WHEN** the popover of the closed folder "Docs" shows "Spec", whose page isn't open, and the user clicks it
- **THEN** the window shows the page of "Spec", the popover closes, and "Docs" stays closed and lists "Spec"

#### Scenario: Return
- **WHEN** the user types "ki" in the popover, which then lists "Kiwi" first, and presses Return
- **THEN** the window shows "Kiwi", and the popover closes

#### Scenario: Down and Up
- **WHEN** the popover lists three tabs with the first highlighted, and the user presses Down once and then Up twice
- **THEN** the third is highlighted

#### Scenario: A page of a split
- **WHEN** the user clicks the row of an open split whose trailing page had the keyboard last
- **THEN** the window shows the split, with the keyboard in that page

#### Scenario: A split that isn't open
- **WHEN** the user clicks the row of a split of "News" and "Plan" whose pages aren't open
- **THEN** both load as a split, with the keyboard in the page of "Plan", as from its row in the sidebar

#### Scenario: Return with no match
- **WHEN** the popover shows "No tabs matching that search", and the user presses Return
- **THEN** nothing happens

#### Scenario: A row's menu
- **WHEN** the user right-clicks "Spec" in the popover and chooses Copy Link
- **THEN** the clipboard holds the link of "Spec", as Copy Link in the sidebar copies it

#### Scenario: A split's menu
- **WHEN** the user right-clicks a split's row in the popover and chooses Copy Links
- **THEN** the clipboard holds both pages' links, a line each

### Requirement: When the popover shows
The popover SHALL show once the pointer has rested on the row for about 0.4 seconds, also on a folder just closed under it, its first frame coming about 0.45 seconds after the pointer reached the row, as in Arc. It SHALL NOT show for an open folder, for one without tabs at any depth, in a window that isn't key, during a drag, while a menu is open, or while the folder is renamed. While it shows, the folder's row SHALL stay highlighted, as in Arc.

#### Scenario: Resting
- **WHEN** the pointer comes to the row of a closed folder that holds tabs, and rests there
- **THEN** the popover's first frame shows about 0.45 seconds later

#### Scenario: Passing over
- **WHEN** the pointer crosses a closed folder's row without resting on it
- **THEN** no popover shows

#### Scenario: Closing the folder
- **WHEN** the user clicks the open folder "Docs" to close it, and leaves the pointer on its row
- **THEN** the popover of "Docs" shows

#### Scenario: An open folder
- **WHEN** the pointer rests on an open folder's row
- **THEN** no popover shows

#### Scenario: No tabs
- **WHEN** the pointer rests on the row of a closed folder that holds only an empty folder
- **THEN** no popover shows

#### Scenario: A drag
- **WHEN** the user drags a Today tab over a closed folder's row and holds it there
- **THEN** no popover shows, and the row shows what the drop would do

#### Scenario: Renaming
- **WHEN** a closed folder's name is in its field, and the pointer rests on its row
- **THEN** no popover shows

### Requirement: When the popover goes
The popover SHALL go about 0.1 seconds after the pointer has left the row, the popover and the room between them, unless the user has typed in it, even if the field is empty again, pressed Up or Down or opened a row's menu. Esc, a click outside, the window losing the keyboard, and anything that keeps it from showing SHALL close it at once. After Esc it SHALL NOT show again until the pointer has left the row. As it goes, the keyboard SHALL go back to where it was, unless a tab was chosen.

#### Scenario: Into the popover
- **WHEN** the popover shows, and the pointer moves from the folder's row straight into it
- **THEN** the popover stays, and the folder's row stays highlighted

#### Scenario: Slowly into the popover
- **WHEN** the popover shows, and the pointer moves slowly from the folder's row across the gap into it
- **THEN** the popover stays

#### Scenario: Leaving
- **WHEN** the popover shows with nothing typed, and the pointer moves over the page, outside it
- **THEN** the popover goes

#### Scenario: Leaving with text typed
- **WHEN** the user has typed "wal" in the popover, and the pointer moves over the page
- **THEN** the popover stays, and goes when the user presses Esc or clicks the page

#### Scenario: Leaving after the field was cleared
- **WHEN** the user has typed "wal" and deleted it, and the pointer moves over the page
- **THEN** the popover stays

#### Scenario: Leaving after an arrow key
- **WHEN** the user has pressed Down in the popover, with nothing typed, and the pointer moves over the page
- **THEN** the popover stays

#### Scenario: Another folder
- **WHEN** the popover of "Docs" shows with nothing typed, and the pointer moves to the row of the closed folder "Trip" and rests there
- **THEN** the popover of "Docs" goes, and that of "Trip" shows

#### Scenario: Opening the folder
- **WHEN** the popover shows, and the user clicks the folder's row
- **THEN** the folder opens, and the popover goes

#### Scenario: The folder's menu
- **WHEN** the popover shows, and the user right-clicks the folder's row
- **THEN** the popover goes, and the folder's menu opens

#### Scenario: The page's field
- **WHEN** the caret is in a page's text field, the pointer rests on a closed folder's row and then leaves it, and the user types
- **THEN** the text goes to the page's field

### Requirement: The popover's motion
As it shows, the popover SHALL grow from three quarters of its size while it fades in, from its edge beside the sidebar level with the folder's row, over about 0.15 seconds, as in Arc. As it goes, it SHALL shrink back there while it fades out, over about 0.1 seconds, from wherever its growing in had got to. With Reduce Motion on, it SHALL show and go at once.

#### Scenario: Showing
- **WHEN** the pointer rests on the row of the closed folder "Docs"
- **THEN** the popover grows from the row and fades in

#### Scenario: Going
- **WHEN** the popover shows with nothing typed, and the pointer moves over the page
- **THEN** after the popover's wait it shrinks back toward the row and fades out

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the pointer rests on the row of "Docs"
- **THEN** the popover shows whole at once, with the keyboard in its field

### Requirement: The keyboard as the popover moves
The field SHALL take the keyboard once the popover has grown, and the keyboard SHALL go back once the popover has gone. A key pressed as it grows in SHALL go to the field, and one pressed as it shrinks away to where the keyboard goes back.

#### Scenario: Grown
- **WHEN** the popover of "Docs" has grown in
- **THEN** its field has the keyboard

#### Scenario: Typing as it grows in
- **WHEN** the popover of "Docs" is growing in, and the user types "pl"
- **THEN** the field reads "pl" and the popover lists the tabs that match it

#### Scenario: Typing as it shrinks away
- **WHEN** the caret was in a page's text field, the popover is shrinking away after Esc, and the user types "a"
- **THEN** the page's field gets the "a"

### Requirement: The popover's surface
The popover's surface SHALL let the page show through as little as Arc's: in Light Mode, over a blue page of (122, 185, 240), it SHALL measure about (231, 246, 251). A row's highlight SHALL be as far from the popover's sides as the first row's is from the line under the field and the last row's from the popover's bottom edge.

#### Scenario: Over a coloured page
- **WHEN** the popover shows in Light Mode over a page of the blue (122, 185, 240)
- **THEN** its surface away from the rows measures about (231, 246, 251)

#### Scenario: One tab
- **WHEN** the popover of a folder with one tab shows
- **THEN** the gap below its highlighted row equals the gap above it
