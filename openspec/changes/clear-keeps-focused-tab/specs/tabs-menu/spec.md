# tabs-menu

## MODIFIED Requirements

### Requirement: Clear Unpinned Tabs
Tabs › Clear Unpinned Tabs (⇧⌘K) SHALL close the shown Space's Today tabs as the sidebar's Clear does (`pinned-tabs`, "Clear Today"), and SHALL be disabled while the Space has none. In an incognito window it SHALL have the same title and clear that window's tabs (`pinned-tabs`, "Clear in incognito windows"). In a guest window it SHALL be disabled.

#### Scenario: Clearing
- **WHEN** "Work" has two pinned tabs and three Today tabs, the window shows a pinned tab, and the user presses Shift+Cmd+K
- **THEN** the three Today tabs close, and the two pinned tabs stay

#### Scenario: Incognito
- **WHEN** an incognito window lists two tabs
- **THEN** Tabs › Clear Unpinned Tabs is enabled, and choosing it closes the tab the window doesn't show
