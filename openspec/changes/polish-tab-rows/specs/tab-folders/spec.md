## ADDED Requirements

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

## MODIFIED Requirements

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

### Requirement: The popover's tabs
The popover SHALL list every pinned tab in the folder, at any depth, in the sidebar's order, as one flat list without rows for the folders in it, and each pinned split as one row. A row SHALL show the tab's icon and its name, or else its title. A split's SHALL show an icon for each page, 20 points apart, and its name, or else both titles with a line between, the longer cut first where they don't fit. A tab without a favicon SHALL show a globe, or a spinner while its page loads.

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

#### Scenario: A tab without a favicon
- **WHEN** "Docs" holds "Spec", whose page has no favicon and isn't loading
- **THEN** the row of "Spec" in the popover shows a globe before its name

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
- **THEN** both load as a split, with the keyboard in the page of "News"

#### Scenario: Return with no match
- **WHEN** the popover shows "No tabs matching that search", and the user presses Return
- **THEN** nothing happens

#### Scenario: A row's menu
- **WHEN** the user right-clicks "Spec" in the popover and chooses Copy Link
- **THEN** the clipboard holds the link of "Spec", as Copy Link in the sidebar copies it

#### Scenario: A split's menu
- **WHEN** the user right-clicks a split's row in the popover and chooses Copy Links
- **THEN** the clipboard holds both pages' links, a line each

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
