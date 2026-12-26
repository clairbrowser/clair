# Spec Delta

## ADDED Requirements

### Requirement: How a split's menu shows its pages
The page submenus of a split's menu SHALL be under a heading, "Tabs", which can't be chosen, as Dia heads a list of tabs in a menu. Each SHALL show the page's icon beside its title. A title of more than 25 characters SHALL be cut to its first 25, with an ellipsis.

#### Scenario: A long title
- **WHEN** the user opens the menu of a split whose first page is titled "Test Page With Really Long Title"
- **THEN** the first submenu under "Tabs" reads "Test Page With Really Lon…", beside the page's icon

#### Scenario: A title of 25 characters
- **WHEN** a page's title has exactly 25 characters
- **THEN** its submenu shows the whole title, with no ellipsis

## MODIFIED Requirements

### Requirement: The split row's menu
Right-clicking a split's row SHALL open one menu for the whole split, as in Arc, the same wherever the row is clicked. A Today split's SHALL offer, with a divider between each group: Separate Tabs, Pin Tab and Rename…, which names the split ("Naming a split"); the heading "Tabs" and a submenu per page; Duplicate and Move to › (`spaces`); Close Split View and Close Tabs Below. Items a tab's menu leaves out in incognito and guest windows (`sidebar`, "Today tab menu") SHALL be left out here too.

#### Scenario: Copy Link
- **WHEN** the user chooses "Docs" › Copy Link from that menu
- **THEN** the URL of "Docs" is copied

#### Scenario: Rename…
- **WHEN** the user chooses Rename… from that menu
- **THEN** the split's row turns into a field naming the split, and "Docs" keeps its title

#### Scenario: The same menu on either chip
- **WHEN** the user right-clicks the "News" chip instead
- **THEN** the menu is the same

#### Scenario: A Today split's menu
- **WHEN** the user right-clicks the "Docs" chip of a Today split of "News" and "Docs"
- **THEN** the menu offers Separate Tabs, Pin Tab, Rename…, a divider, the heading "Tabs", "News" ›, "Docs" ›, a divider, Duplicate, Move to, a divider, Close Split View and Close Tabs Below

#### Scenario: In an incognito window
- **WHEN** the user right-clicks a split's row in an incognito window
- **THEN** the menu offers Separate Tabs, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, a divider, Close Split View and Close Tabs Below

### Requirement: The menu of a pinned or favorited split
A pinned split's row SHALL have the split's menu ("The split row's menu") with no Pin Tab, and with Remove Pin alone in its last group. A favorited split's tile SHALL have it with Remove Favorite there, and no Move to ›. The items SHALL be the same whether or not the pages are open. Remove Pin and Remove Favorite SHALL remove the split and close its pages, as the × of "The pinned split row" does.

#### Scenario: A pinned split
- **WHEN** the user right-clicks a pinned split whose pages are open
- **THEN** the menu offers Separate Tabs, Rename…, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, Move to, a divider and Remove Pin

#### Scenario: A pinned split whose pages are closed
- **WHEN** the user right-clicks a pinned split whose pages aren't open
- **THEN** the menu offers the same items

#### Scenario: A favorited split
- **WHEN** the user right-clicks either segment of a favorited split's tile
- **THEN** the menu offers Separate Tabs, Rename…, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, a divider and Remove Favorite

#### Scenario: Remove Pin
- **WHEN** the user chooses Remove Pin on a pinned split of "News" and "Docs" whose pages are open
- **THEN** both pages close, and neither is in the pinned section or in Today

#### Scenario: Bringing it back
- **WHEN** the user then chooses Restore Last Closed Tab
- **THEN** the split is pinned again in its place

### Requirement: A split moves as one
Moving a split to another Space, showing it in another window, closing its window and Clear Today SHALL treat both tabs as one: they SHALL stay a split, with their order and ratio, and never show in two windows at once.

#### Scenario: Move to Space
- **WHEN** the user chooses Move to › "Work" on a split row
- **THEN** both tabs move to the top of "Work"'s Today tabs as one split

#### Scenario: Another window
- **WHEN** two windows show the same Space and the user clicks a split row in the second
- **THEN** the split moves to the second window, both panes, and the first window shows another tab

### Requirement: Pinning a split
Pin Tab (Cmd+D) on a split, Pin Tab in its row's menu, and dragging its row into the pinned section SHALL pin the split as one item, keeping its pages, ratio and selection. Move to › Favorites in its row's menu, Tabs › Pin to Favorites, and dragging it onto the favorites SHALL make it one favorite. Tabs › Unpin Tab (Cmd+D) and dragging it below the divider SHALL make it a Today split again.

#### Scenario: Dragging a split over the favorites
- **WHEN** the user drags a split's row over the favorites
- **THEN** the drag shows the tile it would become, a segment per page with its icon, as "The favorite split tile" describes

#### Scenario: Cmd+D on a split
- **WHEN** the window shows a Today split of "News" and "Docs" and the user presses Cmd+D
- **THEN** the split is the last item of the pinned section, as one row, and stays shown

#### Scenario: Unpinning
- **WHEN** the window shows a pinned split and the user presses Cmd+D
- **THEN** it becomes the first Today row, still a split

### Requirement: Closing a split from its menu or with a middle-click
Close Split View in a Today split's menu, and a middle-click anywhere on a split's row, selected or not, SHALL close both its tabs, each with its leave-page confirmation. A pinned or favorited split SHALL keep its place and both its pins, as its − does. Close Tabs Below SHALL close the Today tabs below the split's row.

#### Scenario: Close Split View
- **WHEN** the user chooses Close Split View on a Today split of "News" and "Docs"
- **THEN** "News" and "Docs" both close, and the row goes

#### Scenario: A middle-click on a chip
- **WHEN** the window shows a Today split of "News" and "Docs" and the user middle-clicks its "Docs" chip
- **THEN** "News" and "Docs" both close

#### Scenario: A pinned split
- **WHEN** the user middle-clicks the row of a pinned split whose pages are open
- **THEN** both pages close, and its row stays in the pinned section
