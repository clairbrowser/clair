# Spec Delta

## MODIFIED Requirements

### Requirement: Pin items
Pin Tab SHALL read Unpin Tab on a pinned tab, and SHALL be disabled on a favorite. Pin to Favorites SHALL make the shown Today or pinned tab the last favorite, as Move to › Favorites in its menu does, and SHALL be disabled on a favorite. Both, and New Folder…, SHALL be disabled in incognito and guest windows.

#### Scenario: On a pinned tab
- **WHEN** the window shows a pinned tab and the user opens the Tabs menu
- **THEN** the first item reads Unpin Tab, and Pin to Favorites is enabled

#### Scenario: On a favorite
- **WHEN** the window shows a favorite
- **THEN** Pin Tab and Pin to Favorites are disabled

### Requirement: Move to Space submenu
Tabs › Move to Space › SHALL list every Space but the shown one, in the switcher's order, each with its icon, and move the shown tab there as choosing a Space in a tab's Move to › does (`spaces`). It SHALL be disabled with one Space, on a favorite, and in incognito and guest windows.

#### Scenario: Moving the shown tab
- **WHEN** the window shows "Docs" in "Home", and the user chooses Tabs › Move to Space › "Research"
- **THEN** the window shows "Research" with "Docs" first in its list and active

#### Scenario: One Space
- **WHEN** there is one Space
- **THEN** Tabs › Move to Space is disabled
