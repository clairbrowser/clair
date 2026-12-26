# Spec Delta

## MODIFIED Requirements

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

### Requirement: Pin items
Pin Tab SHALL read Unpin Tab on a pinned tab, and SHALL be disabled on a favorite. Pin Tab and New Folder… SHALL be disabled in incognito and guest windows.

#### Scenario: On a pinned tab
- **WHEN** the window shows a pinned tab and the user opens the Tabs menu
- **THEN** the first item reads Unpin Tab, and is enabled

#### Scenario: On a favorite
- **WHEN** the window shows a favorite
- **THEN** Pin Tab is disabled

### Requirement: Move to submenu
Tabs › Move to › SHALL list what Move to › in a tab's menu does (`spaces`): Favorites first, beside a star, then, with more than one Space, a divider and every Space but the shown one, in the switcher's order, each with its icon. Favorites SHALL make the shown Today or pinned tab the last favorite (`favorites`), and a Space SHALL move the shown tab there (`spaces`). Move to › SHALL be disabled on a favorite and in incognito and guest windows.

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

## RENAMED Requirements

- FROM: `### Requirement: Move to Space submenu`
- TO: `### Requirement: Move to submenu`
