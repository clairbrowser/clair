# Spec Delta

## MODIFIED Requirements

### Requirement: Splits after a relaunch
Splits SHALL come back after a relaunch, when the last window is reopened after it closed (`spaces`, "Closing a window keeps its tabs") and after a crash, as splits of the same tabs, in the same order and place, with their ratio and focused pane. When the last window closed, only Today splits SHALL come back open: a pinned or favorite split SHALL come back not open, and a split of a Today tab with a pinned tab's or favorite's page SHALL come back as the Today tab alone, in the split's place.

#### Scenario: Relaunch
- **WHEN** the user quits with a split of "News" and "Docs" at a 2:1 ratio and relaunches
- **THEN** the sidebar shows the split's row in its place, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: Reopening the last window
- **WHEN** the last window closes with a Today split of "News" and "Docs" at a 2:1 ratio, and the user reopens it
- **THEN** the sidebar shows the split's row in its place, once, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: A split with a favorite
- **WHEN** the last window closes with a Today split of "News" and the favorite "Mail", and the user reopens it
- **THEN** "News" is a Today row in the split's place, not a split, and "Mail"'s tile shows it not open

#### Scenario: A pinned split
- **WHEN** the last window closes with a pinned split open, and the user reopens it
- **THEN** the pinned split's row is listed, not open, and selecting it opens both its pages
