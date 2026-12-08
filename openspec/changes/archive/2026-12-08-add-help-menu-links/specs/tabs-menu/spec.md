# Spec Delta

## MODIFIED Requirements

### Requirement: Tabs menu items
The menu bar SHALL have a Tabs menu just after the Spaces menu, offering, with a divider between each group:
- Pin Tab (⌘D), Pin to Favorites and New Folder…
- Next Tab (⌥⌘↓) and Previous Tab (⌥⌘↑)
- Split with Tab › and Move to Space ›
- Clear Unpinned Tabs (⇧⌘K)

It SHALL offer nothing else.

#### Scenario: The items
- **WHEN** the user opens the Tabs menu
- **THEN** it offers Pin Tab, Pin to Favorites, New Folder…, a divider, Next Tab, Previous Tab, a divider, Split with Tab, Move to Space, a divider and Clear Unpinned Tabs

#### Scenario: Its place in the menu bar
- **WHEN** the user looks at the menu bar of a browser window
- **THEN** the Tabs menu comes right after Spaces and before History
