## MODIFIED Requirements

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

### Requirement: Folders inside folders
Folders SHALL nest up to 7 deep, counting the outermost folder, as in Arc and Dia. A folder that a command or a drop would put deeper, itself or any folder inside it, SHALL NOT go there. A folder SHALL NOT go inside itself or a folder it holds.

#### Scenario: Seven deep
- **WHEN** "A" holds "B", and so on down to "F", the sixth, and the user adds the folder "G" to "F"
- **THEN** "G" is in "F", and can hold pinned tabs and splits

#### Scenario: An eighth
- **WHEN** the user drags the folder "Trip" over the middle of the row of "G", the seventh deep
- **THEN** neither a band nor an insertion line shows, and a drop there leaves "Trip" where it was

#### Scenario: Beside the seventh
- **WHEN** "Trip" holds no folder, and the user moves the drag from the middle of the row of "G" to its upper or lower edge
- **THEN** the insertion line shows above or below "G", and a drop there puts "Trip" there, in "F"

#### Scenario: A folder that holds folders
- **WHEN** "Trip" holds the folder "Flights", and the user drops "Trip" between two tabs of "F", the sixth deep
- **THEN** "Trip" stays where it was, since "Flights" would be eighth

#### Scenario: Into itself
- **WHEN** "Docs" holds the open folder "Specs", and the user drops "Docs" between the tabs of "Specs"
- **THEN** "Docs" stays where it was
