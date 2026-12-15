# Spec Delta

## ADDED Requirements

### Requirement: The list beside a closed folder
While the pointer rests on a closed folder's row, a list of the folder's pinned tabs and pinned splits SHALL show beside the sidebar, over the page, as Dia's does for a collapsed tab group. It SHALL list every one in the folder's order, those listed under the closed folder too, each as its row in the sidebar, with the active one highlighted. Its top SHALL be level with the folder's row, moved up as far as it takes to fit in the window, and a list taller than the window SHALL scroll.

#### Scenario: A closed folder
- **WHEN** the closed folder "Docs" holds "Spec", "Plan" and "Notes", none open, and the pointer rests on its row
- **THEN** a list beside the sidebar shows "Spec", "Plan" and "Notes", in that order, its top level with the row

#### Scenario: A tab that is open
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan", "Plan" is the active tab and so listed under "Docs", and the pointer rests on the row of "Docs"
- **THEN** the list shows "Spec" and then "Plan", with "Plan" highlighted

#### Scenario: A split
- **WHEN** the closed folder "Docs" holds "Spec" and a pinned split of "News" and "Plan", and the pointer rests on its row
- **THEN** the list shows "Spec" and one split row with a "News" chip and a "Plan" chip

#### Scenario: A folder near the bottom of the window
- **WHEN** the closed folder "Docs" holds eight tabs, its row is the last that fits in the sidebar, and the pointer rests on it
- **THEN** the whole list shows inside the window, its bottom above the window's bottom edge

#### Scenario: More tabs than fit
- **WHEN** a closed folder holds more tabs than the window is tall, and the pointer rests on its row
- **THEN** the list is as tall as the window allows, and scrolls to the rest

#### Scenario: The sidebar revealed
- **WHEN** the sidebar is hidden and revealed beside the window, and the pointer rests on a closed folder's row
- **THEN** the list shows beside the revealed sidebar

### Requirement: Opening a tab from the folder's list
A click on a row of the folder's list SHALL show that tab, loading its page if it isn't open, and close the list. A click on a split's row SHALL show the split. The folder SHALL stay closed, and the tab SHALL then be listed under it as `tab-folders` lists a closed folder's open tabs. A row SHALL show the hover pill under the pointer. The rows SHALL offer no menu and SHALL NOT be draggable.

#### Scenario: A tab that isn't open
- **WHEN** the list of the closed folder "Docs" shows "Spec", whose page isn't open, and the user clicks it
- **THEN** the window shows the page of "Spec", the list closes, "Docs" stays closed, and "Spec" is listed under "Docs"

#### Scenario: A tab that is open
- **WHEN** the page of "Plan" is open and another tab is selected, and the user clicks "Plan" in the list
- **THEN** the window shows "Plan", and the list closes

#### Scenario: A split
- **WHEN** the user clicks a split's row in the list
- **THEN** the window shows the split, and the list closes

#### Scenario: A right click
- **WHEN** the user right-clicks a row of the list
- **THEN** no menu opens

### Requirement: Buttons on the rows of the folder's list
A row of the folder's list SHALL show, under the pointer, the buttons its row in the sidebar shows, with their tooltips: − ("Close and Keep Pinned") on a tab whose page is open, selected or not, and × ("Remove Pin") on one whose page isn't, as `pinned-tabs` defines. A click on a button SHALL do what it does in the sidebar and SHALL NOT show the tab. The list SHALL stay open, without a removed tab's row, and go when the folder has no tabs left.

#### Scenario: × on a tab that isn't open
- **WHEN** the list of the closed folder "Docs" shows "Spec" and "Plan", neither open, and the pointer is on "Plan"
- **THEN** the row of "Plan" shows ×, with the tooltip "Remove Pin"

#### Scenario: Removing a tab
- **WHEN** the user clicks × on "Plan", whose page isn't open, in the list
- **THEN** "Plan" leaves the folder, the list stays open showing "Spec", and no page is shown or closed

#### Scenario: The selected tab
- **WHEN** "Spec" is the selected tab, and the pointer is on its row in the list
- **THEN** the row shows −, and a click on it closes the page of "Spec" and keeps "Spec" in the folder and in the list

#### Scenario: An open tab that isn't selected
- **WHEN** the page of "Plan" is open, another tab is selected, and the user clicks − on "Plan" in the list
- **THEN** the page of "Plan" closes, "Plan" stays in the folder and in the list, and the window keeps its tab

#### Scenario: Removing the last tab
- **WHEN** the list shows the folder's only tab, whose page isn't open, and the user clicks its ×
- **THEN** the tab leaves the folder, and the list goes

#### Scenario: Bringing it back
- **WHEN** the user removed "Plan" with × in the list, and chooses Restore Last Closed Tab
- **THEN** "Plan" is in "Docs" again, at its place

### Requirement: When the folder's list shows and goes
The list SHALL show once the pointer has rested on the row for about 0.3 seconds, as in Dia, and stay while the pointer is on the row, in the list, or moving from one to the other. It SHALL go once the pointer has left both. It SHALL NOT show for an open or an empty folder, in a window that isn't key, during a drag, while a menu is open, or while the folder is renamed, and SHALL go when any of these begins. It SHALL fade in and out, and change at once with Reduce Motion.

#### Scenario: Passing over
- **WHEN** the pointer crosses a closed folder's row without resting on it
- **THEN** no list shows

#### Scenario: Into the list
- **WHEN** the list shows, and the pointer moves from the folder's row straight into the list
- **THEN** the list stays

#### Scenario: Leaving
- **WHEN** the list shows, and the pointer moves over the page, outside the list
- **THEN** the list goes

#### Scenario: Another folder
- **WHEN** the list of "Docs" shows, and the pointer moves to the row of the closed folder "Trip" and rests there
- **THEN** the list of "Docs" goes, and the list of "Trip" shows

#### Scenario: An open folder
- **WHEN** the pointer rests on an open folder's row
- **THEN** no list shows

#### Scenario: An empty folder
- **WHEN** the pointer rests on the row of a closed folder with no tabs
- **THEN** no list shows

#### Scenario: Opening the folder
- **WHEN** the list shows, and the user clicks the folder's row
- **THEN** the folder opens, and the list goes

#### Scenario: A drag
- **WHEN** the user drags a Today tab over a closed folder's row and holds it there
- **THEN** no list shows, and the accent band covers the row

#### Scenario: The folder's menu
- **WHEN** the list shows, and the user right-clicks the folder's row
- **THEN** the list goes, and the folder's menu opens

#### Scenario: Renaming
- **WHEN** a closed folder's name is in its field, and the pointer rests on its row
- **THEN** no list shows

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, and the pointer rests on a closed folder's row
- **THEN** the list shows at once, without a fade
