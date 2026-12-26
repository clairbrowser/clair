# Spec Delta

## MODIFIED Requirements

### Requirement: Adding favorites
Move to › Favorites in a Today or pinned tab's menu, and Tabs › Pin to Favorites (`tabs-menu`), SHALL make the tab the last favorite of its profile, keeping its page, its selection and its name; the tab leaves its list. Dragging a Today or pinned tab onto the grid SHALL add it where it's dropped, the tiles making room as it moves over them.

#### Scenario: Pin to Favorites
- **WHEN** the Today tab "Mail" is active and the user chooses Tabs › Pin to Favorites
- **THEN** "Mail" becomes the last favorite, still showing its page, and leaves the Today tabs

#### Scenario: Move to › Favorites
- **WHEN** the user chooses Move to › Favorites in the menu of the pinned tab "Docs", which isn't shown
- **THEN** "Docs" becomes the last favorite and leaves the pinned section, and the window keeps its tab

#### Scenario: Dragging onto the grid
- **WHEN** a profile has two favorites and the user drags a Today tab between them
- **THEN** it becomes the second of three favorites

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
