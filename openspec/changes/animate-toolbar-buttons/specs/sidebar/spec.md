## MODIFIED Requirements

### Requirement: A pressed icon button
While an icon button is pressed, its highlight SHALL shrink to 93 % of its size about its middle and its glyph SHALL turn to 92 % opacity, both over 0.15 seconds, and back on release. The sidebar button, the button that copies the URL and the site-controls button SHALL shrink whole instead, their glyphs included, in the sidebar and in the toolbar. With Reduce Motion on, a press SHALL show at once. Tiles, pills, badges and the Space switcher's items SHALL dim to three quarters instead.

#### Scenario: Press
- **WHEN** the user holds the mouse button down on a hovered tab's close button
- **THEN** the highlight behind the × shrinks a little and the × darkens, without the button turning fainter

#### Scenario: Letting go over an entry
- **WHEN** the user holds back until the history menu opens, moves the pointer onto an entry and lets go
- **THEN** the tab goes to that page

#### Scenario: Press dragged off
- **WHEN** the pointer leaves the button during a press
- **THEN** the button goes back to its resting look

### Requirement: URL field buttons
While the toolbar is off and the pointer is anywhere over the key window's sidebar, the URL field's trailing end SHALL show a copy button and the site-controls button, fading in and out. While a hidden sidebar is revealed, they SHALL show for as long as it's out, wherever the pointer is. While the toolbar shows, its buttons SHALL always show (`page-toolbar`). In a window with no tab, the URL field SHALL show neither button.

#### Scenario: Pointer over the tab list
- **WHEN** the toolbar is off and the pointer moves over the tab list of the key window
- **THEN** the URL field shows its copy and site-controls buttons

#### Scenario: Revealed sidebar
- **WHEN** the toolbar is off and the user reveals the hidden sidebar from the window's edge, without moving the pointer over it
- **THEN** the URL field shows its copy and site-controls buttons until the sidebar hides again

#### Scenario: No tab
- **WHEN** the toolbar is off, the window shows no tab, and the pointer moves over the sidebar
- **THEN** the URL field shows no copy button and no site-controls button

## ADDED Requirements

### Requirement: Glyphs that move with a press
While back or forward is pressed, its arrow SHALL move 2.8 points the way it points. While reload is pressed, its arrow SHALL turn a quarter clockwise about its circle; stop SHALL stay as it is. Each SHALL spring there and back, and SHALL go back when the press leaves the button. With Reduce Motion on, they SHALL move at once.

#### Scenario: Holding reload
- **WHEN** the user presses reload and lets go
- **THEN** its arrow turns a quarter clockwise while it's held and springs back as it's let go, wherever the button is: the sidebar, the toolbar, a pane's header or a Peek's toolbar

#### Scenario: Holding back
- **WHEN** the user presses the back button
- **THEN** its arrow moves a little to the left until the press ends

### Requirement: Back and forward in a new tab
Clicking back or forward with Cmd held SHALL open the page it would go to in a new tab in front, and SHALL leave the tab where it is.

#### Scenario: Cmd+click on back
- **WHEN** the user has gone from page A to page B in a tab and Cmd+clicks back
- **THEN** a new tab in front shows A, and the first tab still shows B

### Requirement: A checkmark for a copied URL
A click on the button that copies the URL, in the URL field or in the toolbar, SHALL turn its link into a checkmark that draws itself in, stays until about 1.1 seconds after the click and undraws, and the link SHALL spring back. Copy URL from a menu or the keyboard SHALL leave the link as it is. With Reduce Motion on, the checkmark SHALL take the link's place at once, for as long.

#### Scenario: Clicking the link
- **WHEN** the user clicks the copy button in the URL field
- **THEN** the "Copied Current URL" popup shows, and the link turns into a checkmark for about a second and back

#### Scenario: Copying with the keyboard
- **WHEN** the toolbar shows and the user presses Shift+Cmd+C
- **THEN** the "Copied Current URL" popup shows, and the toolbar's link icon doesn't change

### Requirement: Holding back or forward
A press held on back or forward for 0.75 seconds SHALL open the button's history menu, as a right click does ("Navigation history menu"), and its release SHALL then do nothing, unless it's over an entry, which it chooses. A press that leaves the button first SHALL open nothing.

#### Scenario: Press and hold
- **WHEN** the user holds the mouse button down on back for 0.75 seconds, then lets go where it is
- **THEN** the history menu opens under the button while it's held and stays open, and the tab doesn't navigate

#### Scenario: Press dragged off
- **WHEN** the user presses back, moves the pointer off it within 0.75 seconds and keeps holding
- **THEN** no menu opens, and letting go does nothing

### Requirement: A URL field's text too long for it
A text longer than its room in the URL field SHALL fade out at its end over 16 points, gone 2 points before the field's buttons or the end of its room, with no ellipsis.

#### Scenario: A host too long for the field
- **WHEN** the sidebar is narrow, the active tab's host is longer than the field and the pointer comes over the sidebar
- **THEN** the host's start shows and its end fades out just before the copy button, with no "…"

### Requirement: Between an address and the empty URL field
When a page's address takes the placeholder's place in the URL field, or gives way to it, the text SHALL slide to its new place in 0.11 seconds, and the search icon SHALL fade in or out, at once with Reduce Motion on.

#### Scenario: From a page to a new tab page
- **WHEN** the user switches from a tab showing a page to one showing the new tab page
- **THEN** the search icon fades in as "Search or Enter URL…" slides to its place after it
