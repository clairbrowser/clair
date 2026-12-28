## MODIFIED Requirements

### Requirement: Reordering and dragging pinned tabs
Pinned tabs SHALL be reorderable by dragging. Dragging a Today tab into the pinned section SHALL pin it where it's dropped, also while the Space has no pinned tabs, by dropping it above the divider. Dragging a pinned tab below the divider SHALL unpin it where it's dropped. A drop that makes a split follows `split-view`. Dragging into, within and out of folders follows `tab-folders`. Favorites follow `favorites`.

#### Scenario: Dragging a Today tab into the pinned section
- **WHEN** a Space has the pinned tabs "Mail" and "Docs" and the user drags a Today tab between them
- **THEN** it is pinned second, between "Mail" and "Docs"

#### Scenario: Dragging into an empty pinned section
- **WHEN** a Space has no pinned tabs and the user drags its third Today tab above the divider
- **THEN** it becomes the Space's only pinned tab, above the divider

#### Scenario: Dragging a pinned tab out
- **WHEN** the user drags the pinned tab "Docs" below the second Today tab
- **THEN** "Docs" is no longer pinned and is the third Today tab, with its page

#### Scenario: Dragging a pinned tab to the top of Today
- **WHEN** a Space has Today tabs and the user drags the pinned tab "Docs" between "New Tab" and the first Today tab
- **THEN** "Docs" is no longer pinned and is the first Today tab

#### Scenario: Dragging a pinned tab next to a folder
- **WHEN** the pinned section lists "Mail" and then the closed folder "Work", and the user drags "Mail" just below "Work"
- **THEN** "Mail" follows "Work", outside it

### Requirement: Closing a pinned tab keeps it pinned
On the selected pinned tab, the one the window shows, hovering its row SHALL show a − button with the tooltip "Close and Keep Pinned" and Cmd+W, as in Arc. The button and Cmd+W SHALL close its page and keep the row where it is. A click on the button SHALL draw the row at 90 % of its size about its middle and spring it back, without going past it, or leave it still with Reduce Motion on. The window SHALL then show the next tab as `spaces` defines. A pinned tab's menu SHALL offer no Close Tab.

#### Scenario: Close and Keep Pinned
- **WHEN** the user selects the pinned tab "Mail" from the Today tab "News", and presses Cmd+W
- **THEN** "Mail" keeps its row, its page is closed, and "News" is active

#### Scenario: With its button
- **WHEN** the window shows the pinned tab "Mail" and the user clicks the − on its row
- **THEN** its page closes, and the row jumps smaller and springs back to its size

#### Scenario: Selecting it again
- **WHEN** the user then clicks "Mail"
- **THEN** its pinned URL loads again

#### Scenario: Closing one that isn't selected
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user hovers the row of "Docs"
- **THEN** the row shows ×, "Remove Pin", and no −

#### Scenario: From its menu
- **WHEN** the user right-clicks the open pinned tab "Docs", which isn't shown
- **THEN** the menu offers no Close Tab, and ends with Remove Pin
