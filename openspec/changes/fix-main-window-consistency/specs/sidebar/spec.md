## ADDED Requirements

### Requirement: A button while its menu or popover is open
A button that opens a menu SHALL open it on the press, so that one press, a move onto an item and a release choose it. While its menu or popover is open, an icon button SHALL look pressed, with its highlight, wherever the pointer is: a pull-down, back and forward with their history, the split button, the plus button and the site-controls button.

#### Scenario: Press, move and release
- **WHEN** the user presses the split button, moves onto Close This Tab while holding, and releases
- **THEN** the menu closes and the tab closes

#### Scenario: The site-controls button
- **WHEN** the Site Control Center is open and the pointer is in it
- **THEN** its button is still drawn pressed, with its highlight, until it closes

### Requirement: Mute in menus
In every menu, a tab's, a pinned tab's, a favorite's, a split's page's and a selection's, Mute SHALL be enabled only while the tab makes sound, and Unmute SHALL take its place, always enabled, while the tab is muted. For several selected tabs, those that make no sound and aren't muted SHALL NOT count.

#### Scenario: A quiet tab
- **WHEN** the user right-clicks the row of a tab, pinned or not, that makes no sound
- **THEN** the menu's Mute is disabled

#### Scenario: A muted tab
- **WHEN** the user right-clicks the row of a muted tab
- **THEN** the menu offers Unmute, enabled

### Requirement: A row let go in its own place
A Today tab's, a pinned tab's or a split's row dragged by itself and dropped in the list where it stays where it was SHALL act as its click does: its tab or split shows, and a selection ends. A drag cancelled with Esc or let go outside the list, one that moves the row or makes something of it, and one that carries several selected rows SHALL open nothing.

#### Scenario: A click that strays
- **WHEN** "Mail" is the active tab and the user presses the row of "News", moves the pointer 6 pt and releases it, still over that row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Back from another place
- **WHEN** the user drags the row of "News" down the list and back, and drops it over its own row
- **THEN** "News" is the active tab, in the place it had

#### Scenario: Cancelled
- **WHEN** the user drags the row of "News" and presses Esc
- **THEN** the row goes back, and "Mail" is still the active tab

#### Scenario: Several rows
- **WHEN** "Mail" is active, "News" and "Docs" are selected with it, and the user drags the three and drops them where they are
- **THEN** nothing moves, and "Mail" is still the active tab

## MODIFIED Requirements

### Requirement: Tooltips in Arc's wording
The sidebar's controls SHALL have Clair's own tooltips, but for the New Space form's (i) and icon button, in Arc's wording and with their shortcuts: "Hide sidebar" ("Show sidebar" while hidden, "Lock sidebar" while the hidden sidebar is revealed), "Go back", "Go forward", "Reload this page" or "Stop loading this page", "Copy URL", "Site Control Center", "Close tab" and "More options"; also the downloads button's, and a pinned extension's action title, or its name when that's empty.

#### Scenario: Tooltip on back
- **WHEN** the pointer rests on the back button
- **THEN** a tooltip reads "Go back"

#### Scenario: Tooltip on a tab's close button
- **WHEN** the pointer rests on a tab's close button
- **THEN** a tooltip reads "Close tab" with the keys ⌘ and W

#### Scenario: Tooltip on the revealed sidebar's button
- **WHEN** the toolbar is off, the hidden sidebar is revealed and the pointer rests on its sidebar button
- **THEN** a tooltip reads "Lock sidebar"

#### Scenario: Tooltip on the toolbar's sidebar button
- **WHEN** the toolbar is shown, the sidebar is hidden, and the pointer rests on the toolbar's sidebar button
- **THEN** a tooltip reads "Show sidebar" with the keys ⌘ and S

#### Scenario: Tooltip on a pinned extension
- **WHEN** a pinned extension has set its action's title to "3 logins for this site" and the pointer rests on its tile
- **THEN** a tooltip reads "3 logins for this site"

### Requirement: A pressed icon button
While an icon button is pressed, its highlight SHALL shrink to 93 % of its size about its middle and its glyph SHALL turn to 92 % opacity, over 0.15 seconds, and back on release. The sidebar, copy and site-controls buttons and one with no highlight SHALL shrink whole instead, glyph included. With Reduce Motion on, a press SHALL show at once. A pinned extension's and the Site Control Center's tiles, pills and badges SHALL dim to three quarters instead.

#### Scenario: Press
- **WHEN** the user holds the mouse button down on a hovered tab's close button
- **THEN** the highlight behind the × shrinks a little and the × darkens, without the button turning fainter

#### Scenario: Letting go over an entry
- **WHEN** the user holds back until the history menu opens, moves the pointer onto an entry and lets go
- **THEN** the tab goes to that page

#### Scenario: Press dragged off
- **WHEN** the pointer leaves the button during a press
- **THEN** the button goes back to its resting look

### Requirement: Tab titles and clicks in tooltips
A tooltip SHALL show a title in full as `tab-names` defines ("Titles in tooltips"). A click on a control, including the right click that opens a context menu, SHALL put its tooltip away until the pointer leaves the control.

#### Scenario: Context menu on a tab
- **WHEN** the user right-clicks a tab row and leaves its context menu open
- **THEN** no tooltip shows the tab's title

### Requirement: "New Tab" while a new tab opens
While the command bar is open for a new tab, the "New Tab" row SHALL be drawn as the active tab's: its fill, its shadow in Light Mode, and its plus and label in the titles' colour. The active tab's row, pinned or in Today, a split's included, or the open favorite's tile, SHALL then be drawn as one that isn't active, so that only "New Tab" is lit. VoiceOver SHALL still read it as selected.

#### Scenario: Opening the command bar
- **WHEN** the window shows "News" and the user presses Cmd+T
- **THEN** "New Tab" is drawn as the active row, and the row of "News" has no fill

#### Scenario: A favorite is open
- **WHEN** the window shows the favorite "Mail" and the user presses Cmd+T
- **THEN** the tile of "Mail" looks as the other favorites' do, without its ring

#### Scenario: Closing it
- **WHEN** the window shows "News" and the user closes the command bar with Esc
- **THEN** the row of "News" is highlighted again, and "New Tab" isn't

#### Scenario: The current URL
- **WHEN** the window shows "News" and the user presses Cmd+L
- **THEN** the row of "News" stays highlighted, and "New Tab" isn't

### Requirement: Choosing a history entry
Choosing an entry in the history menu SHALL take the tab to that page. Choosing it with Cmd held SHALL open that page in a new background tab below the active tab, as a link opened in the background ("Links opened in the background"), and leave the active tab where it is. With Shift held too, the new tab SHALL be in front.

#### Scenario: Going back two pages
- **WHEN** the user has visited pages A, B and C in one tab, right-clicks back and chooses A
- **THEN** the tab shows A, and forward lists B then C

#### Scenario: Opening an entry in a new tab
- **WHEN** the user Cmd-chooses an entry in the back menu
- **THEN** a new tab opens below the active tab on that page, in the background, and the active tab doesn't navigate

### Requirement: Back and forward in a new tab
Clicking back or forward with Cmd held SHALL open the page it would go to as Cmd-choosing its entry in the history menu does ("Choosing a history entry"): in a new background tab, or in front with Shift held too, leaving the tab where it is.

#### Scenario: Cmd+click on back
- **WHEN** the user has gone from page A to page B in a tab and Cmd+clicks back
- **THEN** a new tab opens on A in the background, and the first tab still shows B

#### Scenario: With Shift
- **WHEN** the user then Cmd+Shift+clicks back
- **THEN** a new tab in front shows A

### Requirement: Choosing in the plus menu
New Tab SHALL be highlighted as the plus menu opens, as in Arc. The row under the pointer SHALL take the highlight, and when the pointer leaves the rows, no row SHALL be highlighted. A click on a row SHALL choose it and close the popover.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** New Tab is highlighted

#### Scenario: The pointer
- **WHEN** the pointer moves onto New Folder
- **THEN** New Folder is highlighted, and New Tab isn't

#### Scenario: The pointer leaves
- **WHEN** the pointer moves from New Folder to the page outside the popover
- **THEN** no row is highlighted

#### Scenario: A click on a row
- **WHEN** the user clicks New Tab in the popover
- **THEN** the popover closes and the command bar opens for a new tab

#### Scenario: Another press in the popover
- **WHEN** the user presses New Tab in the open popover, moves onto New Folder while holding, and releases
- **THEN** the popover closes and a new folder shows with its name field open, as in a menu

### Requirement: The plus button while its menu is open
While the plus menu is open, the plus button's glyph SHALL be a ×: the plus SHALL start to turn into it as soon as the popover opens, and back as soon as it closes, each way on a spring that goes a little past its end and settles, or without turning with Reduce Motion. The button SHALL look pressed meanwhile ("A button while its menu or popover is open"). VoiceOver SHALL read it as a menu button named "New" either way, and the popover's rows as a menu's items.

#### Scenario: Opening
- **WHEN** the user clicks the plus button
- **THEN** the plus turns an eighth of a turn into a ×, going a little past it and back, and the button keeps its highlight as the pointer moves onto the popover

#### Scenario: Closing
- **WHEN** the plus menu closes
- **THEN** the × turns back into a plus, and the button's fill goes unless the pointer is on it

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the plus menu opens
- **THEN** the button shows a × at once

#### Scenario: VoiceOver
- **WHEN** VoiceOver's cursor is on the plus button and the user presses it
- **THEN** the popover opens, and VoiceOver reads New Tab as a menu item

### Requirement: Opening on the release
A Today tab's, a pinned tab's or a split's row SHALL show its tab or split as the primary mouse button is released over it, not as it goes down, so that it can be dragged without opening. It SHALL NOT wait for a second click. A folder's row and the "New Tab" row SHALL act on the release too. A press on a row's button or with Control held SHALL open nothing, nor SHALL a drag but one "A row let go in its own place" ends. A press with Command or Shift held SHALL follow `tab-selection` instead.

#### Scenario: Holding the button
- **WHEN** "Mail" is the active tab and the user presses the mouse button on the row of the Today tab "News" and holds it
- **THEN** "Mail" is still the active tab, and its page still shows

#### Scenario: Releasing it
- **WHEN** the user then releases the button over the row of "News"
- **THEN** "News" is the active tab at once, and its row is highlighted

#### Scenario: A pinned tab
- **WHEN** the user clicks the row of the pinned tab "Mail", whose page is closed
- **THEN** the page of "Mail" opens and shows on the release

#### Scenario: A split
- **WHEN** the user presses the mouse button on either chip of a split that isn't shown, and releases it there
- **THEN** the split shows on the release

#### Scenario: Dragging a row
- **WHEN** "Mail" is the active tab and the user presses the row of "News" and drags it above the first tab
- **THEN** "News" is the first in the list, and "Mail" is still the active tab

#### Scenario: A double-click
- **WHEN** the user double-clicks the row of the Today tab "News", which isn't active
- **THEN** "News" is active on the first release, and its title becomes a field on the second

#### Scenario: A folder
- **WHEN** the user presses the mouse button on a folder's row and holds it
- **THEN** the folder stays as it is until the button is released over the row

#### Scenario: The close button
- **WHEN** the user clicks the close button of a tab that isn't active
- **THEN** the tab isn't shown first

#### Scenario: With Command held
- **WHEN** "Mail" is the active tab and the user presses the row of "News" with Command held
- **THEN** "Mail" is still the active tab, and "News" is selected with it

### Requirement: The recording dot explains itself
The recording dot SHALL have the tooltip "This tab is using your camera or microphone", or, on a favorite's tile, "This tab is being shared" while the page is shared, whatever else it uses, in Clair's language, and VoiceOver SHALL read the same text for it, before the tab's title. Clicking the dot SHALL do what clicking its row or tile there does.

#### Scenario: Tooltip
- **WHEN** the user rests the pointer on a row's recording dot
- **THEN** the tooltip "This tab is using your camera or microphone" shows

#### Scenario: Tooltip of a shared tab
- **WHEN** the user rests the pointer on the recording dot of a favorite whose page is shared
- **THEN** the tooltip "This tab is being shared" shows

#### Scenario: Clicking the dot
- **WHEN** the user clicks the recording dot of a row that isn't selected
- **THEN** the row's tab is selected
