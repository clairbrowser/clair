# favorites Specification

## Purpose
Favorites keep a profile's most used sites as tiles at the top of the sidebar, as in Arc, the same in every Space of that profile. A favorite is a saved item like a pinned tab, and stays whether or not its page is open.

## Requirements

### Requirement: Favorites belong to a profile
Each profile SHALL have its own favorites, in the user's order. A window SHALL show the favorites of the profile its Space uses, the same in every Space of that profile. A favorite SHALL keep its pinned URL, page title, icon and custom name whether or not its page is open, as a pinned tab does (`pinned-tabs`).

#### Scenario: Two Spaces of one profile
- **WHEN** "Home" and "Travel" use the profile "Personal", which has the favorites "Mail" and "Calendar", and the user switches from "Home" to "Travel"
- **THEN** the sidebar shows "Mail" and "Calendar" in both, unchanged

#### Scenario: A Space of another profile
- **WHEN** the user switches to "Work", which uses the profile "Work" with the favorite "Tracker"
- **THEN** the sidebar shows "Tracker" and not "Mail" or "Calendar"

#### Scenario: A favorite's open page across Spaces
- **WHEN** the user opens "Mail" in "Home" and then clicks it in "Travel"
- **THEN** the same page shows, without reloading

### Requirement: Favorites grid
Favorites SHALL show as tiles of equal size between the URL field and the Space header, each with the page's icon centred. A favorited split SHALL take one tile (`split-view`). Tiles SHALL be 47 points tall and share the sidebar's width, less 8 points at the edges and between tiles. A row SHALL hold at most four tiles, and fewer if a tile would be under 47 points wide, as in Arc. The grid SHALL take as few rows as that allows, and as few columns as those rows allow.

#### Scenario: One favorite
- **WHEN** a profile has one favorite
- **THEN** one tile fills the row

#### Scenario: Five favorites
- **WHEN** a profile has five favorites and the sidebar is at its default width
- **THEN** they show in two rows of three columns, the second row holding two tiles at its leading edge

#### Scenario: Eight favorites
- **WHEN** a profile has eight favorites and the sidebar is at its default width
- **THEN** they show in two rows of four square tiles

#### Scenario: A favorited split
- **WHEN** a profile's favorites are a split of two pages and one other favorite
- **THEN** the grid shows two tiles, each half the row

#### Scenario: Four favorites in a wide sidebar
- **WHEN** a profile has four favorites and the sidebar is 500 points wide
- **THEN** they show in one row of four tiles, each 115 points wide

#### Scenario: At most four across in the widest sidebar
- **WHEN** a profile has five favorites and the sidebar is 500 points wide
- **THEN** they show in two rows of three columns, each tile 156 points wide, the second row holding two tiles at its leading edge

#### Scenario: Five favorites just under three across
- **WHEN** a profile has five favorites and the sidebar is 172 points wide
- **THEN** they show in three rows of two, each tile 74 points wide, the last row holding one tile at its leading edge

#### Scenario: Four favorites wrap below the default width
- **WHEN** a profile has four favorites and the user narrows the sidebar from 228 to 220 points
- **THEN** the row of four 47-point square tiles becomes two rows of two tiles, each 98 points wide

#### Scenario: Three favorites at the narrowest sidebar
- **WHEN** a profile has three favorites and the sidebar is 164 points wide
- **THEN** they show as a row of two tiles and a row of one at its leading edge, each tile 70 points wide

#### Scenario: Three favorites stay in a row down to 173 points
- **WHEN** a profile has three favorites and the sidebar is 173 points wide
- **THEN** they show in one row of three tiles, each 47 points wide

#### Scenario: Nine favorites at the narrowest sidebar
- **WHEN** a profile has nine favorites and the sidebar is 164 points wide
- **THEN** they show in five rows of two, the last row holding one tile at its leading edge

### Requirement: Favorite tile states
A tile SHALL have the same background as the URL field and the pinned extensions' tiles, hovered or not: tinted against the sidebar, darker under the pointer in Light Mode and lighter in Dark Mode. The tile of the favorite whose page the window shows SHALL turn white in Light Mode, or a light, translucent tint in Dark Mode ("The shown favorite in Dark Mode"), with a 2-point ring in its icon's main colour. No other row SHALL be highlighted while it's shown.

#### Scenario: Selecting a favorite
- **WHEN** the user clicks the tile of a favorite whose page isn't open
- **THEN** its pinned URL loads, its tile shows as selected, and no tab row is highlighted

#### Scenario: Dark Mode
- **WHEN** the system is in Dark Mode and a favorite is selected
- **THEN** its tile is lighter than the others, with the ring

### Requirement: The shown favorite in Dark Mode
In Dark Mode, the tile of the favorite whose page the window shows SHALL be filled as in Arc: white leaning 18 % toward its icon's main colour, at 56 % opacity, or plain white at 51 % for an icon that's black, white or grey, or missing. A favorited split's tile SHALL lean toward the icon of the page that has the focus.

#### Scenario: An icon with a colour
- **WHEN** the system is in Dark Mode and the user selects a favorite whose icon is red
- **THEN** its tile is a light grey with a hint of red, through which the sidebar's own colour shows

#### Scenario: A grey icon
- **WHEN** the system is in Dark Mode and the user selects a favorite whose icon is black
- **THEN** its tile is a light grey with no other colour of its own

### Requirement: Adding favorites
Move to › Favorites, in a Today or pinned tab's menu and in the Tabs menu (`tabs-menu`), SHALL make the tab the last favorite of its profile, keeping its page, its selection and its name; the tab leaves its list. Dragging a Today or pinned tab onto the grid SHALL add it where it's dropped, the tiles making room as it moves over them.

#### Scenario: From the Tabs menu
- **WHEN** the Today tab "Mail" is active and the user chooses Tabs › Move to › Favorites
- **THEN** "Mail" becomes the last favorite, still showing its page, and leaves the Today tabs

#### Scenario: Move to › Favorites
- **WHEN** the user chooses Move to › Favorites in the menu of the pinned tab "Docs", which isn't shown
- **THEN** "Docs" becomes the last favorite and leaves the pinned section, and the window keeps its tab

#### Scenario: Dragging onto the grid
- **WHEN** a profile has two favorites and the user drags a Today tab between them
- **THEN** it becomes the second of three favorites

### Requirement: A drag over the favorites shows the tile
While a Today tab, pinned tab or favorite is dragged over the favorites grid, the "Drag to add Favorites" box or the drop zone, the drag SHALL show the tile it would become, as in Arc: the size of the slot it would take, or a square tile over the drop zone, with its icon. Leaving the grid, box or zone SHALL bring back the drag's own image. A drop there, or above the Space header while the zone can open, SHALL be a move: the pointer SHALL show no "+".

#### Scenario: Over the grid
- **WHEN** a profile has one favorite and the user drags a Today tab over the grid
- **THEN** the favorite shrinks to half the row, the drag shows a half-row tile with the tab's icon, and the pointer shows no "+"

#### Scenario: Over the empty box
- **WHEN** a profile has no favorites, the box shows, and the user drags a Today tab over it
- **THEN** the box highlights, and the drag shows a tile as wide as the box

#### Scenario: Over the drop zone
- **WHEN** the drop zone is open and the user drags a Today tab over it
- **THEN** its border turns solid, its contents fade, and the drag shows a square tile with the tab's icon

#### Scenario: Leaving the favorites
- **WHEN** the user drags a Today tab over the grid and then back over the Today tabs
- **THEN** the drag shows the tab's row again

#### Scenario: Dropping on the box
- **WHEN** a profile has no favorites and the user drops a pinned tab on the box
- **THEN** it becomes the profile's only favorite, and the box goes

### Requirement: Reordering and removing favorites
Favorites SHALL be reorderable by dragging within the grid. Dragging a favorite into the pinned section or below the divider SHALL make it a pinned or Today tab there, keeping its page. A favorite dropped where it makes a split (`split-view`, "Dropping a tab on a tab's row") stays a favorite. Remove Favorite in its menu SHALL remove it and close its page, and Restore Last Closed Tab SHALL bring it back at its place.

#### Scenario: Reordering
- **WHEN** the user drags the third favorite before the first
- **THEN** it becomes the first

#### Scenario: Dragging out of the grid
- **WHEN** the user drags the open favorite "Mail" below the divider
- **THEN** "Mail" is a Today tab there, with its page, and leaves the grid

#### Scenario: Removing
- **WHEN** the user chooses Remove Favorite on "Calendar"
- **THEN** its tile goes, and its page closes

### Requirement: Closing a favorite's page
While the window shows a favorite's page, Cmd+W SHALL close the page and keep the favorite, and the window SHALL show the tab it came from, as `spaces` defines. A favorite's menu SHALL offer no Close Tab.

#### Scenario: Cmd+W on a favorite
- **WHEN** the user selects the favorite "Mail" from the Today tab "News" and presses Cmd+W
- **THEN** "Mail" keeps its tile, its page is closed, and "News" is active

### Requirement: Favorite menu
A favorite's context menu SHALL offer, with a divider between each group: Copy Link; Rename…, Mute or Unmute, and Edit Pinned Page › (`pinned-tabs`); Split with Tab › (`split-view`) and Duplicate; Remove Favorite. The items SHALL be the same whether or not the window shows its page, and Mute SHALL be disabled while the page isn't open. Hovering a tile SHALL show no button.

#### Scenario: The shown favorite's menu
- **WHEN** the window shows "Mail" and the user right-clicks its tile
- **THEN** the menu offers Copy Link, a divider, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, a divider and Remove Favorite

#### Scenario: A favorite that isn't shown
- **WHEN** the window shows another tab and the user right-clicks the tile of "Mail", whose page is open
- **THEN** the menu offers the same items

#### Scenario: A favorite whose page isn't open
- **WHEN** the user right-clicks the tile of "Calendar", whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

### Requirement: Leaving a favorite's site
From a favorite, a URL the user enters in the command bar or URL field that is on another site (another scheme or host, as for Peeks in `peek`) SHALL open in a new Today tab at the top, leaving the favorite's page as it was. A URL on the same site SHALL load in the favorite. A page of a favorited split (`split-view`) SHALL load either in its pane. Its menu's Edit Pinned Page › offers Back to Pinned URL (`pinned-tabs`), except in a favorited split (`split-view`).

#### Scenario: Another site from the URL field
- **WHEN** the window shows the favorite "Mail" at `https://mail.example.com/` and the user enters `https://news.example.org/` in the URL field
- **THEN** a new Today tab at the top shows `https://news.example.org/`, and "Mail" keeps its page

#### Scenario: The same site
- **WHEN** the user enters `https://mail.example.com/settings` there instead
- **THEN** "Mail" loads it

#### Scenario: Another site in a favorited split's pane
- **WHEN** the window shows a favorited split of "Mail" and "Calendar", with "Mail" focused, and the user enters `https://news.example.org/` in the command bar
- **THEN** "Mail"'s pane loads `https://news.example.org/`, and no Today tab opens

#### Scenario: A favorited split navigated away
- **WHEN** a favorited split's "Mail" pane follows a link to another page on its site, and the user right-clicks its chip
- **THEN** the menu has no Edit Pinned Page and no Back to Pinned URL

### Requirement: A favorite without a favicon
A favorite's tile SHALL show a globe for a page without a favicon, in that page's half when the favorite is a split. While a single favorite's page loads without one, its tile SHALL show a spinner instead.

#### Scenario: A single favorite
- **WHEN** a favorite's page has loaded and has no favicon
- **THEN** its tile shows a globe in its middle

#### Scenario: A favorited split
- **WHEN** a favorited split holds a page with a favicon and one without
- **THEN** its tile shows the favicon in one half and a globe in the other

### Requirement: Favorite tiles show their Peek
While a favorite's page has a Peek open, its tile SHALL show the Peek page's favicon as a small badge at its top-trailing corner.

#### Scenario: Peek from a favorite
- **WHEN** a link to another site opens in a Peek from the favorite "Mail"
- **THEN** "Mail"'s tile shows the Peek page's favicon as a badge

### Requirement: No favorites yet
While a profile has no favorites, the grid's place SHALL show a dashed box with a star, "Drag to add Favorites", "Favorites keep your most used sites and apps close" and an × that hides it. Once the user has dismissed it or added a favorite to the profile, it SHALL never show again for that profile, even after the last favorite is removed.

#### Scenario: A new profile
- **WHEN** the user opens a Space of a profile that has never had a favorite and whose box was never dismissed
- **THEN** the dashed box shows where the grid would be

#### Scenario: Dismissing
- **WHEN** the user clicks the box's ×
- **THEN** the box goes and stays gone after a relaunch

#### Scenario: Removing the last favorite
- **WHEN** the user adds a favorite to a profile and then removes it
- **THEN** the box doesn't show again

### Requirement: A drop zone while dragging
While a profile has no favorites and the "Drag to add Favorites" box doesn't show, a Today tab, pinned tab or favorite dragged above the Space header SHALL open a drop zone in the grid's place, as in Arc: the box's star and words, with no ×, a fainter dashed border and a faint white fill. It SHALL stay until the drag ends, wherever it ends. A drop on it, or anywhere above the Space header, SHALL make the item the profile's first favorite.

#### Scenario: Dragging above the header
- **WHEN** a profile has no favorites, its box was dismissed, and the user drags a Today tab above the Space header
- **THEN** the drop zone opens where the grid would be, and the Space moves down to make room

#### Scenario: Dragging below the header
- **WHEN** the user drags the tab among the Today and pinned tabs only
- **THEN** no zone opens

#### Scenario: The zone stays during the drag
- **WHEN** the zone is open and the user drags the tab back down and drops it among the Today tabs
- **THEN** the zone stays until the drop, then goes, and the tab moves there

#### Scenario: Dropping on the zone
- **WHEN** the zone is open and the user drops the tab on it
- **THEN** it becomes the profile's only favorite, and the zone goes

### Requirement: Overshooting the drop zone
While the drop zone is open, a drag up to 10 pt above the zone SHALL count as over it, as in Arc: the zone shows as it does under a drag, and the drag shows its tile. The zone SHALL therefore show so as it opens, with the pointer just above the Space header, without the pointer moving back down.

#### Scenario: As the zone opens
- **WHEN** a profile has no favorites, its box was dismissed, and the user drags a Today tab up until the zone opens, and stops
- **THEN** the zone shows its solid border and the drag its tile, and a drop there makes the tab the profile's first favorite

#### Scenario: Just above the zone
- **WHEN** the zone is open and the pointer is 8 pt above it
- **THEN** the zone still shows as under the drag

#### Scenario: Further above
- **WHEN** the pointer is 14 pt above the zone
- **THEN** the zone shows its dashed border, and the drag its own image

### Requirement: Recording dot on a favorite's tile
While a favorite's page uses the camera, the microphone or both, or is shared, its tile SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) at its bottom-trailing corner, the dot's centre 10 points from the tile's trailing and bottom edges, as in Arc, over the tile and clear of its icon, which keeps its place. The dot SHALL pulse and explain itself as a row's does.

#### Scenario: A favorite in a call
- **WHEN** a favorite's page starts using the camera
- **THEN** its tile shows the recording dot at its bottom-trailing corner, and its icon doesn't move

#### Scenario: Selected or not
- **WHEN** the user selects another tab while the favorite's page keeps the microphone
- **THEN** the favorite's tile, no longer selected, still shows the dot

#### Scenario: A favorite whose page isn't open
- **WHEN** a favorite's page is closed
- **THEN** its tile shows no dot

### Requirement: Double-clicking a favorite goes back to its pinned URL
Double-clicking a favorite's tile while its page is open at another URL than its pinned URL SHALL load its pinned URL, as Back to Pinned URL does (`pinned-tabs`), as in Arc. The first click SHALL select the favorite, as a click does. A double-click SHALL NOT reload a favorite at its pinned URL, and SHALL only select a favorited split (`split-view`).

#### Scenario: A favorite navigated away
- **WHEN** the favorite "Mail", pinned at `https://mail.example.com/`, shows `https://mail.example.com/settings` and the user double-clicks its tile
- **THEN** "Mail" loads `https://mail.example.com/`, its tile is selected, and Back returns to `https://mail.example.com/settings`

#### Scenario: A favorite at its pinned URL
- **WHEN** "Mail" shows `https://mail.example.com/` and the user double-clicks its tile
- **THEN** "Mail" is selected and its page isn't reloaded

#### Scenario: A favorite that isn't open
- **WHEN** "Mail"'s page isn't open and the user double-clicks its tile
- **THEN** "Mail" opens at `https://mail.example.com/`, loaded once

#### Scenario: A favorited split navigated away
- **WHEN** a favorited split's "Mail" pane shows another page of its site and the user double-clicks the split's tile
- **THEN** the split is selected and neither pane navigates

### Requirement: Music notes on a favorite's tile
While a favorite's page plays media on a music site (`media-player`, `Music sites`), its tile SHALL show the music notes (`media-player`, `Music notes on a music site's card`) rising from above its icon, whether or not the favorite is selected, as in Arc. The icon SHALL keep its place. The notes SHALL stop when the media pauses, and SHALL NOT show with Reduce Motion on.

#### Scenario: A favorite that plays, not selected
- **WHEN** a favorite on `music.youtube.com` plays while another tab is selected
- **THEN** notes rise above the icon on its tile, and its icon doesn't move

#### Scenario: Selected
- **WHEN** the user selects that favorite while it plays
- **THEN** its tile still shows the notes

#### Scenario: Paused
- **WHEN** the favorite's media pauses
- **THEN** its tile shows no notes

#### Scenario: A favorite on another site
- **WHEN** a favorite on a site that isn't a music site plays audio
- **THEN** its tile shows no notes

#### Scenario: A favorite that left its site
- **WHEN** a favorite pinned to a music site has navigated to a site that isn't one and plays there
- **THEN** its tile shows no notes
