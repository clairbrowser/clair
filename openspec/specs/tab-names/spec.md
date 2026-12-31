# tab-names Specification

## Purpose
Users can give a tab, pinned tab or favorite a name of their own, as in Arc, which the sidebar and the window show in place of the page's title for as long as the tab lasts.

## Requirements

### Requirement: Renaming a row in place
Double-clicking a Today or pinned tab's row, or choosing Rename… in its menu, SHALL turn its title into a field in place, in the same font, with no border, on the row's highlight. Either way the whole name SHALL be selected. Return, or clicking elsewhere, SHALL keep the name, as in Arc, and Esc SHALL discard the edit. While the field shows, the row SHALL show no speaker, no close button or other button, and no Peek's badge.

#### Scenario: Rename…
- **WHEN** the user chooses Rename… on the tab "Example Domain", types "Fruit Co" and presses Return
- **THEN** the row reads "Fruit Co"

#### Scenario: Double-click
- **WHEN** the user double-clicks the title of a tab's row
- **THEN** the row's tab is active, and its title is a field with the whole name selected

#### Scenario: A tab that plays sound
- **WHEN** a tab plays sound, and the user double-clicks its title and leaves the pointer on the row
- **THEN** the field takes the room of the speaker and the ×, which come back once the edit ends

#### Scenario: Esc
- **WHEN** the user types in the field and presses Esc
- **THEN** the row shows the name it had before

### Requirement: Renaming a favorite
Rename… in a favorite's menu SHALL open a dialog titled "Rename Tab…" with a field holding the favorite's name, selected, the placeholder "Keep it short and sweet!", and Cancel and Rename buttons. Return SHALL rename and Esc cancel.

#### Scenario: Renaming a favorite
- **WHEN** the user chooses Rename… on the favorite "Inbox (3) - Mail", types "Mail" and clicks Rename
- **THEN** the favorite is named "Mail"

### Requirement: Clearing a name
Keeping an empty name SHALL remove the custom name, so the row shows the page's title again. While the field is empty it SHALL show the page's title as its placeholder.

#### Scenario: Empty name
- **WHEN** the tab is named "Fruit Co", and the user deletes the whole name and presses Return
- **THEN** the row shows the page's title again

### Requirement: A name lasts as long as the tab
A custom name SHALL stay through navigation, to any site, through pinning and unpinning, Move to › and relaunches that restore the tab, until the user clears it. Duplicate SHALL give the new tab the custom name too, which is then its own. The page's own title SHALL not change.

#### Scenario: Navigating
- **WHEN** the tab named "Fruit Co" follows a link to another site
- **THEN** its row still reads "Fruit Co"

#### Scenario: Unpinning
- **WHEN** the pinned tab named "Docs" is unpinned with Cmd+D
- **THEN** its Today row reads "Docs"

#### Scenario: Relaunch
- **WHEN** the user quits with a Today tab named "Fruit Co", and relaunches with tabs restored
- **THEN** the tab's row reads "Fruit Co"

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the tab named "Fruit Co"
- **THEN** the new tab's row reads "Fruit Co" too

#### Scenario: Renaming the copy
- **WHEN** the user then renames the copy "Fruit Co 2"
- **THEN** the first tab's row still reads "Fruit Co"

#### Scenario: Duplicating a pinned tab whose page isn't open
- **WHEN** the user chooses Duplicate on the pinned tab named "Docs", whose page isn't open
- **THEN** the new Today tab's row reads "Docs"

### Requirement: Titles in tooltips
Resting the pointer for about 2 seconds on the row of a tab, pinned tab, split or folder, or on a favorite's tile, SHALL show its title in full in a tooltip: the name the row shows, or else its page's title, cut off in the row or not. Each chip of a split without a name, and each half of a favorited split's tile, SHALL show its own page's.

#### Scenario: A renamed tab
- **WHEN** the pointer rests on the row of the tab named "Fruit Co" for 2 seconds
- **THEN** the tooltip's first line reads "Fruit Co", without the page's title

#### Scenario: A split
- **WHEN** the pointer rests on the "Docs" chip of the split of "News" and "Docs"
- **THEN** the tooltip reads "Docs"

#### Scenario: A closed folder with its popover
- **WHEN** the pointer rests on the row of a closed folder whose popover shows (`tab-folders`)
- **THEN** no tooltip shows over the popover

#### Scenario: A favorite
- **WHEN** the pointer rests on the tile of the favorite "Mail"
- **THEN** the tooltip reads "Mail"

### Requirement: What a click does, in a title's tooltip
Where a double-click renames, on a tab's, a pinned tab's and a folder's row, the tooltip SHALL say "Double-click to rename" on a second line. On a pinned tab navigated away from its pinned URL, it SHALL say "Back to Pinned URL" there instead while the pointer is on the icon.

#### Scenario: A tab
- **WHEN** the pointer rests on the row of the tab "Example Domain" for 2 seconds
- **THEN** the tooltip reads "Example Domain" and, below it, "Double-click to rename"

### Requirement: The window's title is the tab's name
A window's title, which Mission Control, the Window menu and VoiceOver show, SHALL be its active tab's custom name, or else its page's title.

#### Scenario: Window menu
- **WHEN** the active tab is named "Fruit Co" and the user opens the Window menu
- **THEN** the window is listed as "Fruit Co"

### Requirement: Windows aren't named
The Window menu SHALL NOT show Chromium's "Name Window…", since a window's title follows its active tab, and its section SHALL leave no doubled separator behind.

#### Scenario: Window menu
- **WHEN** the user opens the Window menu of a browser window
- **THEN** it shows no "Name Window…", and no two separators are adjacent
