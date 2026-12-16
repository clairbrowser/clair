# Spec Delta

## ADDED Requirements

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
The popover SHALL list every pinned tab in the folder, at any depth, as one flat list without rows for the folders in it, and each page of a pinned split as a row of its own. Each row SHALL show the tab's icon, its name or else its title, and under it how long ago a window last showed it. The most recently shown SHALL come first. Tabs no window has shown SHALL come last, in the sidebar's order, without a time.

#### Scenario: The order
- **WHEN** "Docs" holds "Spec", last shown an hour ago, and then "Plan", last shown 5 minutes ago
- **THEN** the popover lists "Plan", "5 minutes ago", and then "Spec", "1 hour ago"

#### Scenario: Nested folders
- **WHEN** "Docs" holds "Spec" and the folder "Drafts", which holds "Plan"
- **THEN** the popover lists "Spec" and "Plan", and not "Drafts"

#### Scenario: A split
- **WHEN** "Docs" holds a pinned split of "News" and "Plan"
- **THEN** the popover lists "News" and "Plan" in a row each

#### Scenario: Never shown
- **WHEN** an import brought "Docs" with "Spec" and "Plan", and the user has shown only "Plan"
- **THEN** the popover lists "Plan" with its time, and then "Spec" without one

#### Scenario: After a relaunch
- **WHEN** "Plan" was last shown 5 minutes before the user quit, and the user relaunches an hour later and rests the pointer on "Docs"
- **THEN** "Plan" reads "1 hour ago"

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
The field SHALL have the keyboard as the popover shows, so typing searches at once. The list SHALL keep the tabs whose name, title or URL contains the text, in any case, in the same order. With none, it SHALL show "No tabs matching that search".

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
The first row SHALL be highlighted as the popover shows and after each change of the text. Down and Up SHALL move the highlight and go round at the ends. Return, or a click on a row, SHALL show that tab, loading its page if it isn't open, and close the popover; a split's page SHALL show in its split. The folder SHALL stay closed and list the tab. The row under the pointer SHALL be highlighted too. A row's menu SHALL hold Copy Link, and rows SHALL NOT be draggable.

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
- **WHEN** the user clicks "Plan", the trailing page of a split, in the popover
- **THEN** the window shows the split, with the keyboard in the page of "Plan"

#### Scenario: Return with no match
- **WHEN** the popover shows "No tabs matching that search", and the user presses Return
- **THEN** nothing happens

#### Scenario: A row's menu
- **WHEN** the user right-clicks "Spec" in the popover and chooses Copy Link
- **THEN** the clipboard holds the link of "Spec", as Copy Link in the sidebar copies it

### Requirement: When the popover shows
The popover SHALL show once the pointer has rested on the row for about 0.5 seconds, as in Arc, also on a folder just closed under it. It SHALL NOT show for an open folder, for one without tabs at any depth, in a window that isn't key, during a drag, while a menu is open, or while the folder is renamed.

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
With nothing typed, the popover SHALL go about 0.15 seconds after the pointer has left both the row and the popover, as in Arc. With text typed, it SHALL stay wherever the pointer is. Esc, a click outside it, the window losing the keyboard to another window, and anything that keeps it from showing SHALL close it at once. After Esc it SHALL NOT show again until the pointer has left the row. As it goes, the keyboard SHALL go back to where it was, unless a tab was chosen.

#### Scenario: Into the popover
- **WHEN** the popover shows, and the pointer moves from the folder's row straight into it
- **THEN** the popover stays

#### Scenario: Leaving
- **WHEN** the popover shows with nothing typed, and the pointer moves over the page, outside it
- **THEN** the popover goes

#### Scenario: Leaving with text typed
- **WHEN** the user has typed "wal" in the popover, and the pointer moves over the page
- **THEN** the popover stays, and goes when the user presses Esc or clicks the page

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
