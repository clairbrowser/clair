## MODIFIED Requirements

### Requirement: Favorite tile states
A tile SHALL have the same background as the URL field and the pinned extensions' tiles, hovered or not: tinted against the sidebar, darker under the pointer in Light Mode and lighter in Dark Mode. The tile of the favorite whose page the window shows SHALL turn white in Light Mode, or a light, translucent tint in Dark Mode ("The shown favorite in Dark Mode"), with a 2-point ring ("The shown favorite's ring and shadow"). No other row SHALL be highlighted while it's shown.

#### Scenario: Selecting a favorite
- **WHEN** the user clicks the tile of a favorite whose page isn't open
- **THEN** its pinned URL loads, its tile shows as selected, and no tab row is highlighted

#### Scenario: Dark Mode
- **WHEN** the system is in Dark Mode and a favorite is selected
- **THEN** its tile is lighter than the others, with the ring

### Requirement: Favorite menu
A favorite's context menu SHALL offer, with a divider between each group: Copy Link; Rename…, Mute or Unmute, and Edit Pinned Page › (`pinned-tabs`); Split with Tab › (`split-view`) and Duplicate; Remove Favorite. The items SHALL be the same whether or not the window shows its page, and Mute SHALL be disabled unless the page plays sound. Unmute, on a muted page, SHALL always be enabled. Hovering a tile SHALL show no button.

#### Scenario: The shown favorite's menu
- **WHEN** the window shows "Mail", which plays sound, and the user right-clicks its tile
- **THEN** the menu offers Copy Link, a divider, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, a divider and Remove Favorite

#### Scenario: A favorite that isn't shown
- **WHEN** the window shows another tab and the user right-clicks the tile of "Mail", whose page is open
- **THEN** the menu offers the same items

#### Scenario: A favorite whose page isn't open
- **WHEN** the user right-clicks the tile of "Calendar", whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

#### Scenario: A favorite that makes no sound
- **WHEN** the user right-clicks the tile of "Mail", whose page is open and silent
- **THEN** the menu offers the same items, and Mute is disabled

### Requirement: A favorite without a favicon
A favorite's tile SHALL show a globe for a page without a favicon, in that page's half when the favorite is a split. It SHALL show the globe while the page loads without one too, and no spinner.

#### Scenario: A single favorite
- **WHEN** a favorite's page has no favicon, or is loading and has none yet
- **THEN** its tile shows a globe in its middle

#### Scenario: A favorited split
- **WHEN** a favorited split holds a page with a favicon and one without
- **THEN** its tile shows the favicon in one half and a globe in the other

### Requirement: Favorite tiles show their Peek
While a favorite's page has a Peek open, its tile SHALL show the Peek page's favicon as a small badge at its top-trailing corner. The badge SHALL spring there from the tile's middle, a tenth of its size and clear at first (a response of 0.4 seconds, a damping ratio of 0.6), and go back there in 0.1 seconds as the Peek closes. With Reduce Motion on, it SHALL appear and go at once.

#### Scenario: Peek from a favorite
- **WHEN** a link to another site opens in a Peek from the favorite "Mail"
- **THEN** "Mail"'s tile shows the Peek page's favicon as a badge

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user closes that Peek
- **THEN** the badge is gone at once

### Requirement: Double-clicking a favorite goes back to its pinned URL
Double-clicking a favorite's tile while its page is open at another URL than its pinned URL SHALL load its pinned URL, as Back to Pinned URL does (`pinned-tabs`), as in Arc. The first click SHALL select the favorite, as a click does. A double-click SHALL NOT reload a favorite at its pinned URL. On a favorited split's tile it SHALL do the same to the page double-clicked alone (`split-view`, "Clicking the favorite split tile").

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
- **THEN** if it was "Mail"'s half, "Mail"'s pane loads its pinned URL and has the focus; if it was the other, neither pane navigates

## ADDED Requirements

### Requirement: The shown favorite's ring and shadow
The ring of the favorite the window shows SHALL be its icon's main colour at 50 % opacity, over the tile, or, for an icon that's black, white or grey, or missing, a neutral one: black at 17 % in Light Mode, white at 14 % in Dark Mode. Its tile SHALL cast a faint shadow, black at 10 % with a 2-point radius, 1 point down, which shows only outside the tile. No other tile SHALL cast one.

#### Scenario: An icon with a colour
- **WHEN** the user selects a favorite whose icon is green
- **THEN** its tile has a pale green ring, and a faint shadow below it

#### Scenario: An icon without a colour
- **WHEN** the system is in Light Mode and the user selects a favorite whose icon is a black glyph
- **THEN** its tile is white with a light grey ring, whatever the system's accent colour

### Requirement: Reordering keeps the grid's size
While a favorite is dragged over the grid, its own tile SHALL be hidden and the slot the drag would take SHALL stand in for it, so the grid keeps its size and the other tiles move along. Off the grid, its tile SHALL show in its place again.

#### Scenario: Over the last favorite
- **WHEN** a profile has four favorites in one row and the user drags the first over the last
- **THEN** the other three move one place back, the last place is empty, and the grid stays one row

#### Scenario: As the drag starts
- **WHEN** the user starts to drag a favorite and stays over its place
- **THEN** its place is empty, and the other tiles don't move

#### Scenario: Off the grid
- **WHEN** the user then drags it over the Today tabs
- **THEN** its tile shows in its place, until the drop

### Requirement: A pressed favorite springs
A favorite's tile SHALL spring to a pressed row's size (`sidebar`, "Pressing a row") and back, a little past it each way: a response of 0.2 seconds, a damping ratio of 0.5. With Reduce Motion on, it SHALL change size at once.

#### Scenario: Pressing and releasing
- **WHEN** the user presses the mouse button on a favorite's tile and releases it
- **THEN** the tile shrinks and grows back on a spring, and the favorite opens on release

### Requirement: Cmd+click on a favorite
Cmd+click on a favorite's tile SHALL open a copy of its page, with its history, as the first Today tab, in the background, or its pinned URL while its page isn't open. The favorite SHALL stay, selected as by a click, and go back to its pinned URL if its page was away from it. On a favorited split's tile, this SHALL be the page clicked. A click with several modifier keys, or with another than Cmd or Option, SHALL act as a plain click.

#### Scenario: Navigated away
- **WHEN** the favorite "Mail", pinned at `https://mail.example.com/`, shows `https://mail.example.com/settings` and the user Cmd+clicks its tile
- **THEN** a new Today tab at the top holds `https://mail.example.com/settings`, not selected, and "Mail" is selected and loads `https://mail.example.com/`

#### Scenario: At its pinned URL
- **WHEN** "Mail" shows `https://mail.example.com/` and the user Cmd+clicks its tile
- **THEN** a new Today tab at the top holds `https://mail.example.com/`, and "Mail" isn't reloaded

### Requirement: Option+click on a favorite
Option+click on a favorite's tile SHALL make a split of the open tab and a copy of the favorite's page (`split-view`, "A split with a pinned tab or favorite"), trailing and focused; the second click of a double-click SHALL do nothing more. Where the window shows the favorite itself, a split or no tab, it SHALL act as a plain click. On a favorited split's tile, this SHALL be the page clicked.

#### Scenario: Beside a Today tab
- **WHEN** the window shows the Today tab "News" and the user Option+clicks "Mail"'s tile
- **THEN** the window shows a split of "News" and a copy of "Mail", with the copy focused, and "Mail" keeps its tile and its page

#### Scenario: While a split shows
- **WHEN** the window shows a split and the user Option+clicks "Mail"'s tile
- **THEN** "Mail" shows alone, as after a click

### Requirement: A favicon on a favorite's tile
A favicon on a favorite's tile, or on the tile a drag shows, SHALL have rounded corners, a continuous radius of 22 % of its side. One that is only a black or a white shape SHALL be drawn in an ink that shows where its own colour would be lost on the tile: white at 92 % for a black one on a dark tile, and black at 85 % for a white one on a light tile. The tile of the favorite the window shows SHALL count as light in Dark Mode too.

#### Scenario: A black glyph in Dark Mode
- **WHEN** the system is in Dark Mode and a favorite that isn't shown has a black glyph for its favicon
- **THEN** its tile shows the glyph in white

#### Scenario: The same favorite, shown
- **WHEN** the user selects that favorite
- **THEN** its tile, now light, shows the glyph in black

#### Scenario: A white glyph in Light Mode
- **WHEN** the system is in Light Mode and a favorite's favicon is a white glyph
- **THEN** its tile shows the glyph in black, selected or not
