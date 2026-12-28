# split-view

## ADDED Requirements

### Requirement: Panes in a narrow window
As the page area narrows, the panes SHALL keep their ratio until one page would be narrower than 210 points: that page SHALL keep them, taken from the wider pane. While the page area is too narrow for two such pages, the panes SHALL be equal. The split's ratio SHALL stay as the user chose it, and show again as the page area widens.

#### Scenario: Narrowing the window
- **WHEN** the user makes a window with a split at a 1:3 ratio narrower and narrower
- **THEN** the narrower page stops at 210 points while the wider one shrinks, and once that has 210 points too, both shrink together

#### Scenario: Widening it again
- **WHEN** the user then makes the window as wide as it was
- **THEN** the split shows at a 1:3 ratio

### Requirement: Dragging a tab beside the sidebar
The first 40 points of the page area beside the docked sidebar SHALL offer no split, the drag staying as it is over the sidebar.

#### Scenario: Just past the sidebar's edge
- **WHEN** the user drags a tab from the docked sidebar 30 points into the page
- **THEN** the page stays where it is, the drag still shows the tab's row, and a drop there does nothing

## MODIFIED Requirements

### Requirement: Two panes side by side
A split SHALL show two tabs' pages side by side in the window's page area, each in its own pane card with rounded corners, the panes separated by a gap of about 10 points, as in Arc. A split SHALL hold exactly two tabs, and SHALL never stack its panes top to bottom. Each pane SHALL be an ordinary tab, with its own history, Peek and DevTools.

#### Scenario: A new split
- **WHEN** the user makes a split of "News" and "Docs"
- **THEN** "News" shows in the leading pane and "Docs" in the trailing one, each in its own card, of equal width, with a gap between them

#### Scenario: Resizing the window
- **WHEN** the user resizes a window showing a split
- **THEN** both panes resize, keeping their share of the width as far as "Panes in a narrow window" says

### Requirement: The focused pane
One pane of a split SHALL be focused. It SHALL have a 2-point ring in the accent colour, as in Arc, and in Dark Mode a soft white glow around the ring, on the window and not on the other pane. Clicking anywhere in the other pane, its header included, SHALL focus it. A newly made split SHALL focus the pane that was added.

#### Scenario: Clicking the other pane
- **WHEN** the leading pane is focused and the user clicks in the trailing pane's page
- **THEN** the trailing pane is focused and ringed, the click reaches its page, and the leading pane loses its ring

#### Scenario: Clicking a blank part of the other pane's header
- **WHEN** the leading pane is focused and the user presses on a part of the trailing pane's header that holds no control
- **THEN** the trailing pane is focused and ringed, and a drag from that press still moves the window

#### Scenario: Dark Mode
- **WHEN** the Mac is in Dark Mode and the window shows a split
- **THEN** the focused pane has a glow around its ring, and the other pane none

### Requirement: Resizing the panes
A divider in the gap between the panes SHALL show the resize pointer and a faint grabber. Dragging it SHALL resize both panes, stopping when either pane's page would be narrower than about 210 points, as in Dia. The split SHALL keep the ratio, across tab switches and relaunches. A new split SHALL start with equal panes, and the divider SHALL snap to equal panes while it's dragged near the centre.

#### Scenario: Dragging the divider
- **WHEN** the user drags the divider of an equal split in a wide window 200 points toward the trailing edge
- **THEN** the leading pane widens and the trailing pane narrows by 200 points

#### Scenario: Past the limit
- **WHEN** the user keeps dragging toward the trailing edge
- **THEN** the trailing pane's page stops at about 210 points wide

#### Scenario: Snapping to the centre
- **WHEN** the user drags the divider to within about 12 points of the page area's centre
- **THEN** the panes become equal before the user lets go, and stay equal once the user does

#### Scenario: The grabber
- **WHEN** the pointer moves over the divider
- **THEN** the grabber fades to a darker colour, and back to faint once the pointer leaves

#### Scenario: Coming back to the split
- **WHEN** the user resized a split, selects another tab and then selects the split again
- **THEN** the split shows with the ratio it had

### Requirement: Centring the divider
Double-clicking the divider SHALL slide it to the centre in 0.2 seconds, without passing it, resizing the panes as it moves, and keep the panes equal. With Reduce Motion on, it SHALL be there at once.

#### Scenario: Double-clicking the divider
- **WHEN** the user double-clicks the divider of a split whose leading pane is wider
- **THEN** the divider slides to the centre, the panes resize with it, and they stay equal

### Requirement: Dragging a tab onto the page
Dragging a Today tab, pinned tab or favorite over the page SHALL turn the drag into a portrait card with the tab's favicon and title, as in Arc. While the page isn't split, the half under the pointer SHALL become a translucent drop zone with an accent border and, in its middle, a capsule that says "Add Left Split" or "Add Right Split", the page sliding to the other half, and moving across SHALL swap them. Dropping SHALL make a split with the tab in that half.

#### Scenario: Dropping on the trailing half
- **WHEN** the window shows "News" and the user drags the Today tab "Docs" over the trailing half of the page and drops it
- **THEN** the window shows a split of "News" and "Docs", "Docs" trailing and focused

#### Scenario: Moving across
- **WHEN** the user drags a tab over the trailing half and then over the leading half
- **THEN** the drop zone moves to the leading half and says "Add Left Split", and the page slides to the trailing half

#### Scenario: Leaving the page
- **WHEN** the user drags a tab over the page and then back over the sidebar
- **THEN** the drop zone closes, the page fills the page area again, and the drag shows the tab's row

### Requirement: Dropping on a split page
While the page is split, the pane under a dragged tab SHALL take the focused pane's ring, and its glow in Dark Mode, for as long as the tab is over it, with no drop zone. Dropping SHALL put the dropped tab in that pane, focused, and the tab it replaces SHALL leave the split with its page and become its own row directly below the split's row. Dropping a tab on the page where it already shows SHALL do nothing.

#### Scenario: Replacing a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the Today tab "Mail" on the trailing pane
- **THEN** the split shows "News" and "Mail", "Mail" focused, and "Docs" is its own row below the split's row

#### Scenario: The pane that would be replaced
- **WHEN** the window shows a split of "News", focused, and "Docs", and the user drags the Today tab "Mail" over "Docs" and then back over the sidebar
- **THEN** the ring moves from "News" to "Docs", and then back to "News"

#### Scenario: A tab already in the split
- **WHEN** the user drags the tab of the split's own row over the page
- **THEN** the focused pane keeps its ring, and a drop does nothing

### Requirement: The split button's menu on a split
On a split page, a pane's split button SHALL open a menu offering Move Left and Move Right, a divider, Separate Tabs and Close This Tab, as in Dia. Move Left SHALL be disabled in the leading pane and Move Right in the trailing pane. Moving SHALL swap the panes, keeping the moved pane focused. Both panes SHALL slide to their new places in 0.2 seconds, the focused one over the other, or be there at once with Reduce Motion on.

#### Scenario: The leading pane's menu
- **WHEN** the user opens the split button's menu in the leading pane
- **THEN** it offers Move Left disabled, Move Right, a divider, Separate Tabs and Close This Tab

#### Scenario: Move Right
- **WHEN** the user chooses Move Right in the leading pane "News"
- **THEN** "News" slides over the other tab to the trailing pane, focused, and the other tab in the leading pane

### Requirement: Pane headers in a narrow pane
A pane too narrow for its header SHALL leave out more than `page-toolbar` does. Once its host has been cut short, with an ellipsis, down to no room, the host SHALL be hidden, and then its buttons SHALL go too, from the host outwards, × last, each whole or not shown, never cut or overlapping. Each SHALL return as the pane widens. The panes SHALL share the width meanwhile as "Panes in a narrow window" says.

#### Scenario: A small pane in a small window
- **WHEN** the user drags a split's divider in a wide window until the trailing pane is at its narrowest, and then drags the window down to its smallest size
- **THEN** the panes become equal, each header shows only the buttons that fit whole, × the last of them to go, and no button of either header is cut or overlaps another

#### Scenario: Widening again
- **WHEN** the user then widens the window
- **THEN** each header gets its buttons back as they fit, × first and the one nearest the host last; only once all of them are back does its host return, cut short until it has room; and last come the controls `page-toolbar` leaves out
