## ADDED Requirements

### Requirement: The look of a dragged row
The floating copy SHALL show the row at rest, without the hover's fill or a button, on a pill that lets a little of what it passes over show through: white in Light Mode, dark grey in Dark Mode. While the drag is over the list, what each dragged row holds SHALL fade to 40 %, its fill staying, and it SHALL fade back once the drag leaves the list or ends. With Reduce Motion on, it SHALL change at once.

#### Scenario: Lifted from under the pointer
- **WHEN** the pointer is on the row of "News", which shows its ×, and the user drags it
- **THEN** the floating copy shows the icon and title of "News", with no ×

#### Scenario: Over the list
- **WHEN** the user drags the row of "News" over the list
- **THEN** its icon and title in the list fade to 40 %

#### Scenario: Off the list
- **WHEN** the user then moves the drag over the page
- **THEN** the row in the list is as it was before the drag

#### Scenario: Several rows
- **WHEN** "News" and "Docs" are selected and the user drags them over the list
- **THEN** what both rows hold fades

### Requirement: Where Today starts for a drag
A drag over the divider's upper half SHALL be at the end of the pinned section, and one over its lower half, or anywhere on "New Tab", at the top of Today.

#### Scenario: The top of New Tab
- **WHEN** the user drops the pinned tab "Docs" on the upper edge of "New Tab"
- **THEN** "Docs" is no longer pinned and is the first Today tab

#### Scenario: Just below the pinned tabs
- **WHEN** the user drops a Today tab on the upper half of the divider
- **THEN** it is the last pinned tab

### Requirement: A double-click's second press
The second press of a double-click on a tab's or a split's row SHALL NOT draw it smaller. On "New Tab", each press SHALL.

#### Scenario: A double-click
- **WHEN** the user double-clicks a Today tab's row
- **THEN** the row springs smaller and back on the first press alone, and its title becomes a field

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
- **THEN** its tab is active on the press, and the list scrolls to show the whole row on the release

## MODIFIED Requirements

### Requirement: Dragging a row
A dragged row of the list SHALL follow the pointer as a floating copy, a pill with a shadow, while the row stays in its place until the drop. While the drop would land between rows, a line in the accent color with a ring at its leading end SHALL show there, starting as far in as the items of the folder that place is in, if any. No line SHALL show while the drop would land in a folder by the middle of its row or make a split (`split-view`).

#### Scenario: Lifting a row
- **WHEN** the user starts dragging the second Today tab
- **THEN** a copy of its row follows the pointer, and the row stays second in the list

#### Scenario: Between two tabs
- **WHEN** the user drags a Today tab between the pinned tabs "Mail" and "Docs"
- **THEN** a line in the accent color shows between them

#### Scenario: In a folder
- **WHEN** the user drags a Today tab just below the last tab of the open folder "Docs"
- **THEN** the line shows there, starting as far in as the folder's tabs

#### Scenario: Cancelling
- **WHEN** the user drags a row and presses Esc
- **THEN** the list is as it was, and the line is gone

#### Scenario: In a nested folder
- **WHEN** the user drags a Today tab between two tabs of the open folder "Drafts", which is in the open folder "Docs"
- **THEN** the line starts as far in as the tabs of "Drafts", 32 pt further in than outside the folders

### Requirement: Tab rows coming and going
When a tab opens in the Space shown, its row SHALL fade in where it goes while the rows below slide down to make room; when a tab closes, its row SHALL fade out where it was, over the rows below, which slide up into its place; each in 0.22 seconds, most of the way at once and then settling. Other changes to the list, such as a reorder or a row replaced by another, SHALL stay at once. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening a tab
- **WHEN** the Today list holds "Mail" and the user opens a URL from the command bar with Cmd+T
- **THEN** the new tab's row fades in at the top of the list while "Mail" slides down below it, within 0.22 seconds

#### Scenario: Closing a tab
- **WHEN** the Today list holds "Mail" and "Docs" and the user closes "Mail"
- **THEN** "Mail"'s row fades out while "Docs" slides up into its place, within 0.22 seconds

#### Scenario: Closing one tab after another
- **WHEN** the user closes a second tab while the rows are still sliding
- **THEN** the rows go on from where they are, without a jump

#### Scenario: Reordering
- **WHEN** the user drags the third tab above the first
- **THEN** the rows change at once, without fading

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens or closes a tab
- **THEN** the rows change at once
