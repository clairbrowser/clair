## ADDED Requirements

### Requirement: "New Tab" while a new tab opens
While the command bar is open for a new tab, the "New Tab" row SHALL be drawn as the active tab's: its fill, its shadow in Light Mode, and its plus and label in the titles' colour. The active tab's row, pinned or in Today, a split's included, SHALL then be drawn as one that isn't active, so that only "New Tab" is lit. VoiceOver SHALL still read the active tab's row as selected.

#### Scenario: Opening the command bar
- **WHEN** the window shows "News" and the user presses Cmd+T
- **THEN** "New Tab" is drawn as the active row, and the row of "News" has no fill

#### Scenario: Closing it
- **WHEN** the user then presses Esc
- **THEN** the row of "News" is highlighted again, and "New Tab" isn't

#### Scenario: The current URL
- **WHEN** the window shows "News" and the user presses Cmd+L
- **THEN** the row of "News" stays highlighted, and "New Tab" isn't

### Requirement: Lines at the tab list's edges
A line 1 point thick SHALL show across the top or the bottom edge of the tab list only while rows are hidden past that edge, in black at 5 % in Light Mode and white at 7 % in Dark Mode. It SHALL fade in and out over 0.25 seconds, and with Reduce Motion on change at once. The bottom edge is where the list ends: above the footer, the update banner or the media player's cards.

#### Scenario: More tabs than fit
- **WHEN** the list has more rows than it can show and is scrolled to its start
- **THEN** a line shows at its bottom edge, and none at its top

#### Scenario: Scrolled partway
- **WHEN** the user scrolls the list so that rows are hidden above and below
- **THEN** a line shows at both edges

#### Scenario: Scrolled to the end
- **WHEN** the user scrolls the list to its last row
- **THEN** the bottom line fades out, and the top one stays

#### Scenario: Every tab fits
- **WHEN** tabs are closed until the rest fit
- **THEN** neither line shows

### Requirement: A row's favicon
The favicon on a tab's row, in a split's chip and in a folder's popover SHALL have rounded corners, 3.5 points of its 16. One of a single colour that would be lost on the sidebar, dark in Dark Mode or light in Light Mode, SHALL be drawn in white at 92 % in Dark Mode and in black at 85 % in Light Mode.

#### Scenario: A black favicon in Dark Mode
- **WHEN** the Mac is in Dark Mode and a tab's favicon is a black shape on nothing
- **THEN** its row shows the shape in white

#### Scenario: A favicon with colours
- **WHEN** a tab's favicon is a dark square with a red letter
- **THEN** its row shows it in its own colours, with rounded corners

### Requirement: Ring on a shared tab's row
While another page or an extension shares a tab, its row, in Today, pinned or in a folder, SHALL show a yellow ring 2 points wide along the edge of the row's fill, inside it, whether or not the row is filled, the same in Light and Dark Mode. Sharing alone SHALL show no recording dot on the row; a shared tab that uses the camera or the microphone SHALL show both. VoiceOver SHALL read "This tab is being shared", in Clair's language, before the tab's title.

#### Scenario: Until the sharing stops
- **WHEN** "Meeting" shares the tab "Slides"
- **THEN** the row of "Slides" shows a yellow ring and no recording dot, its favicon in its usual place, until the sharing stops

#### Scenario: Shared and in a call
- **WHEN** the shared tab "Slides" also uses the microphone
- **THEN** its row shows the ring and the recording dot

## MODIFIED Requirements

### Requirement: Site controls and indicators
The URL field SHALL have a site-controls button, with the `slider.horizontal.2.square` symbol, on every tab including the new tab page, shown as `URL field buttons` defines, that opens the Site Control Center. While the active tab uses screen capture, the URL field SHALL show an indicator for it, which opens the matching controls. The camera, the microphone, location and a blocked permission SHALL show no indicator there; page info lists them.

#### Scenario: Page using the camera
- **WHEN** the active page is capturing the camera and the microphone and using the user's location
- **THEN** the URL field shows no indicator for any of them, and the tab's row shows the recording dot

#### Scenario: Page sharing the screen
- **WHEN** the active page is capturing the screen
- **THEN** a screen-sharing indicator shows in the URL field, and clicking it shows the screen-sharing controls for the site

#### Scenario: Page being shared
- **WHEN** another page shares the active tab
- **THEN** the URL field shows no screen-sharing indicator, and the tab's row shows a yellow ring

#### Scenario: Opening site controls
- **WHEN** the user rests the pointer on the URL field of an HTTPS page and clicks the site-controls button
- **THEN** the Site Control Center opens attached to the button

#### Scenario: Opening site controls on the new tab page
- **WHEN** the active tab is the new tab page and the user rests the pointer on the URL field
- **THEN** the site-controls button shows, and clicking it opens the Site Control Center

### Requirement: Sidebar footer
The sidebar SHALL end in a footer, as in Arc, however short the tab list is: the downloads button leading, the Space switcher in the middle and a plus button trailing. The switcher SHALL show one item per Space, the current one darker, and SHALL be absent with one Space and in incognito and guest windows. The plus button SHALL open the plus menu, and SHALL show no tooltip, as Arc's.

#### Scenario: Plus menu
- **WHEN** the user clicks the footer's plus button
- **THEN** a popover shows New Space, New Folder, New Split with ⌃⇧= and New Tab with ⌘T, and choosing New Tab opens the command bar for a new tab

#### Scenario: No tooltip on the plus button
- **WHEN** the pointer rests on the footer's plus button
- **THEN** no tooltip shows

#### Scenario: Line above the footer
- **WHEN** the window has more tabs than the list can show, and the list is at its start
- **THEN** a line shows between the list and the footer, and it goes once tabs are closed until the rest fit

#### Scenario: Switcher with two Spaces
- **WHEN** there are two Spaces and the window shows the first
- **THEN** the footer shows two items between the downloads button and the plus, the first darker

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** the footer shows no switcher

### Requirement: Pressing a row
While the primary mouse button is down on a Today tab's, a pinned tab's or a split's row, the "New Tab" row or a favorite's tile, it SHALL be drawn slightly smaller about its centre, until the button is released or a drag of it starts: a row at 0.992 of its size, springing there and back with a small bounce, a tile at 0.99. With Reduce Motion on, a row SHALL change at once. A folder's row, a row whose button is pressed, and the divider and Clear above "New Tab" SHALL keep their size.

#### Scenario: Pressing and releasing
- **WHEN** the user presses the mouse button on a Today tab's row and releases it there
- **THEN** the row springs about 1 pt narrower each side while the button is down, and back to its size on release

#### Scenario: New Tab
- **WHEN** the user presses the mouse button on "New Tab" and holds it
- **THEN** the row shrinks the same way, without fading, the divider and Clear above it keep their size, and the command bar opens only on release

#### Scenario: A favorite
- **WHEN** the user presses the mouse button on a favorite's tile and releases it there
- **THEN** the tile is slightly smaller while the button is down, returns to its size on release, and the favorite opens on release

#### Scenario: Starting a drag
- **WHEN** the user presses a row or a favorite's tile and drags it
- **THEN** the row or tile returns to its size as the drag starts

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row
- **THEN** the row keeps its size

#### Scenario: The close button
- **WHEN** the user presses the mouse button on a row's close button
- **THEN** the row keeps its size

### Requirement: Recording dot on a tab's row
While a tab's page uses the camera, the microphone or both, its row SHALL show a recording dot left of its favicon, as in Arc: an 8-point white disc holding a 6-point red core, the same in Light and Dark Mode. This SHALL apply to Today tabs, pinned tabs and tabs in folders, selected or not, in every window that lists the tab. A page's own screen capture and location SHALL show no dot.

#### Scenario: A background tab starts a call
- **WHEN** a Today tab that isn't selected starts using the camera and the microphone
- **THEN** its row shows the recording dot left of its favicon

#### Scenario: Microphone only
- **WHEN** a pinned tab's page uses the microphone and not the camera
- **THEN** its row shows the recording dot

#### Scenario: Recording stops
- **WHEN** the page stops using the camera and the microphone
- **THEN** the dot leaves the row

#### Scenario: Screen sharing only
- **WHEN** a tab's page shares the screen without the camera or the microphone
- **THEN** its row shows no dot

#### Scenario: Being shared
- **WHEN** "Meeting" shares the tab "Slides", which uses neither the camera nor the microphone
- **THEN** the row of "Slides" shows no dot, but a ring ("Ring on a shared tab's row")

### Requirement: The recording dot explains itself
The recording dot SHALL have the tooltip "This tab is using your camera or microphone", or, in a split's chip or on a favorite's tile, "This tab is being shared" while the page is shared, whatever else it uses, in Clair's language, and VoiceOver SHALL read the same text for it, before the tab's title. Clicking the dot SHALL do what clicking its row or tile there does.

#### Scenario: Tooltip
- **WHEN** the user rests the pointer on a row's recording dot
- **THEN** the tooltip "This tab is using your camera or microphone" shows

#### Scenario: Tooltip of a shared tab
- **WHEN** the user rests the pointer on the recording dot of a split's chip whose page is shared
- **THEN** the tooltip "This tab is being shared" shows

#### Scenario: Clicking the dot
- **WHEN** the user clicks the recording dot of a row that isn't selected
- **THEN** the row's tab is selected

### Requirement: A hovered row's title
A tab's, a pinned tab's, a folder's or a named split's title SHALL end at most 21 points before its row's end. While the row shows its button, the title SHALL end 15 points before the button's box, and no shorter. The − of "Close and Keep Pinned" SHALL be 13 points across, as Arc's.

#### Scenario: A long title under the pointer
- **WHEN** the pointer comes over a Today tab whose title is longer than its row
- **THEN** the title is cut short with an ellipsis that ends 15 points before the × button's box, or within a letter's width of that

#### Scenario: A long folder name under the pointer
- **WHEN** the pointer comes over a closed folder that lists a tab and whose name is longer than its row
- **THEN** the name is cut short the same way before the −
