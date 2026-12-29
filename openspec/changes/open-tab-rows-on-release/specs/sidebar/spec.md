## REMOVED Requirements

### Requirement: Selecting on the press
**Reason**: A press that shows its row's tab takes the page away before the row can be dragged over it.
**Migration**: "Opening on the release".

## ADDED Requirements

### Requirement: Opening on the release
A Today tab's, a pinned tab's or a split's row SHALL show its tab or split as the primary mouse button is released over it, not as it goes down, so that it can be dragged without opening. It SHALL NOT wait for a second click. A folder's row and the "New Tab" row SHALL act on the release too. A press that becomes a drag, one on a row's button and one with Control held SHALL open nothing. A press with Command or Shift held SHALL follow `tab-selection` instead.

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

### Requirement: The row a release acts on
The release SHALL act on the row that was pressed, wherever it's listed by then, and only over that row: released off it, or once it has left the list, the press SHALL do nothing.

#### Scenario: A row that closes under the press
- **WHEN** the user holds the button down on the row of "News", its page closes itself, and the row of "Docs" moves up under the pointer
- **THEN** the release opens nothing

#### Scenario: A row that moves
- **WHEN** a tab opens above "News" while the button is down on its row, and the user releases it over the row of "News" where it is now
- **THEN** "News" is the active tab

## MODIFIED Requirements

### Requirement: Scrolling to the active tab
When a tab becomes active, whatever made it so, or opens in the background, the list SHALL scroll by as little as shows its whole row in 0.22 seconds, or at once in a new window, in another Space and with Reduce Motion on. It SHALL NOT scroll when the whole row shows already, when the active tab's row only moves, or while a row is dragged. A press at the list's edge SHALL scroll on its release.

#### Scenario: Next Tab
- **WHEN** the list has more tabs than fit, the last one that shows is active, and the user presses Opt+Cmd+Down
- **THEN** the next tab is active, and the list scrolls up by one row to show it at its lower edge

#### Scenario: A new tab
- **WHEN** the list is scrolled to its end and the user opens a URL with Cmd+T
- **THEN** the list scrolls to the new tab's row, at the top of Today

#### Scenario: A tab in the background
- **WHEN** the list is scrolled away from the active tab, and the user Cmd-clicks a link in its page
- **THEN** the list scrolls to the new tab's row, and the active tab stays active

#### Scenario: Scrolled by hand
- **WHEN** the user scrolls the active tab's row out of view
- **THEN** the list stays there until another tab becomes active or opens

#### Scenario: Pinning the active tab
- **WHEN** the list is scrolled past the pinned section and the user presses Cmd+D
- **THEN** the tab is pinned, and the list doesn't scroll to it

#### Scenario: A row cut off at the edge
- **WHEN** the last row that shows is cut in half, and the user presses it, then releases the button
- **THEN** the list stays as it is under the press, and on the release the row's tab is active and the list scrolls to show the whole row
