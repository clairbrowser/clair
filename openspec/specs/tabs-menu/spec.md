# tabs-menu Specification

## Purpose

The menu bar's Tabs menu holds Clair's commands for the shown tab and the Space's tabs, in place of Chromium's Tab menu, with the items and shortcuts the owner chose after Arc's.

## Requirements

### Requirement: Tabs menu items
The menu bar SHALL have a Tabs menu just after the Spaces menu, offering, with a divider between each group:
- Pin Tab (⌘D) and New Folder…
- Next Tab (⌥⌘↓) and Previous Tab (⌥⌘↑)
- Split with Tab › and Move to ›
- Clear Unpinned Tabs (⇧⌘K)

It SHALL offer nothing else.

#### Scenario: The items
- **WHEN** the user opens the Tabs menu
- **THEN** it offers Pin Tab, New Folder…, a divider, Next Tab, Previous Tab, a divider, Split with Tab, Move to, a divider and Clear Unpinned Tabs

#### Scenario: Its place in the menu bar
- **WHEN** the user looks at the menu bar of a browser window
- **THEN** the Tabs menu comes right after Spaces and before History

### Requirement: Chromium's Tab menu is gone
The menu bar SHALL have no Chromium Tab menu, and none of its items, such as Move Tab to New Window, Search Tabs or Close Tabs to the Right, SHALL appear elsewhere in it. Their shortcuts SHALL do nothing unless Clair gives them another meaning.

#### Scenario: The menu bar
- **WHEN** the user looks at the menu bar of a browser window
- **THEN** it has a Tabs menu and no Tab menu

### Requirement: Acting on the shown tab
The Tabs menu's items SHALL act on the main browser window and its shown tab, as `pinned-tabs`, `favorites`, `tab-folders`, `split-view` and `spaces` define for the same commands. Without a browser window, every item SHALL be disabled.

#### Scenario: Pin Tab
- **WHEN** the window shows the Today tab "Mail" and the user chooses Tabs › Pin Tab
- **THEN** "Mail" becomes the last pinned tab, as Cmd+D does

#### Scenario: No window
- **WHEN** no browser window is open and the user opens the Tabs menu
- **THEN** every item is disabled

### Requirement: Pin items
Pin Tab SHALL read Unpin Tab on a pinned tab, and SHALL be disabled on a favorite. Pin Tab and New Folder… SHALL be disabled in incognito, guest and blank windows.

#### Scenario: On a pinned tab
- **WHEN** the window shows a pinned tab and the user opens the Tabs menu
- **THEN** the first item reads Unpin Tab, and is enabled

#### Scenario: On a favorite
- **WHEN** the window shows a favorite
- **THEN** Pin Tab is disabled

### Requirement: Move to submenu
Tabs › Move to › SHALL list what Move to › in a tab's menu does (`spaces`): Favorites first, beside a star, then, with more than one Space, a divider and every Space but the shown one, in the switcher's order, each with its icon. Favorites SHALL make the shown Today or pinned tab the last favorite (`favorites`), and a Space SHALL move the shown tab there (`spaces`). Move to › SHALL be disabled on a favorite and in incognito, guest and blank windows.

#### Scenario: Moving the shown tab
- **WHEN** the window shows "Docs" in "Home", and the user chooses Tabs › Move to › "Research"
- **THEN** the window shows "Research" with "Docs" first in its list and active

#### Scenario: One Space
- **WHEN** there is one Space, and the window shows a Today tab
- **THEN** Tabs › Move to is enabled and lists Favorites alone, with no divider

#### Scenario: Favorites
- **WHEN** the window shows the pinned tab "Docs", and the user chooses Tabs › Move to › Favorites
- **THEN** "Docs" becomes the last favorite, still showing its page, and leaves the pinned section

#### Scenario: On a favorite
- **WHEN** the window shows a favorite
- **THEN** Tabs › Move to is disabled

### Requirement: Clear Unpinned Tabs
Tabs › Clear Unpinned Tabs (⇧⌘K) SHALL close the shown Space's Today tabs as the sidebar's Clear does (`pinned-tabs`, "Clear Today"), and SHALL be disabled while the Space has none. In an incognito or blank window it SHALL have the same title and clear that window's tabs (`pinned-tabs`, "Clear in incognito windows"). In a guest window it SHALL be disabled.

#### Scenario: Clearing
- **WHEN** "Work" has two pinned tabs and three Today tabs, the window shows a pinned tab, and the user presses Shift+Cmd+K
- **THEN** the three Today tabs close, and the two pinned tabs stay

#### Scenario: Incognito
- **WHEN** an incognito window lists two tabs
- **THEN** Tabs › Clear Unpinned Tabs is enabled, and choosing it closes the tab the window doesn't show
