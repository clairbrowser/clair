# Spec Delta

## MODIFIED Requirements

### Requirement: Dropping on the Space header
Dropping a Today tab, a pinned tab or a favorite on the header of the Space the window shows SHALL pin it last in that Space, keeping its page, as Pin Tab does, whether the pinned section is empty, expanded or collapsed. While a drag is over the header, an accent band SHALL cover the header. The drop SHALL be a move: the pointer SHALL show no "+". Incognito, guest and blank windows SHALL take no drop there.

#### Scenario: Pinning on the header
- **WHEN** a Space has the pinned tab "Mail" and the user drops a Today tab on its header
- **THEN** the tab is pinned second, after "Mail"

#### Scenario: The header highlights
- **WHEN** the user drags a Today tab over the Space header
- **THEN** a band in the accent color covers the header across the sidebar, and the pointer shows no "+"

#### Scenario: A collapsed section
- **WHEN** a Space's pinned section is collapsed and the user drops a Today tab on its header
- **THEN** the tab is pinned last, hidden with the other pinned tabs unless it's selected

#### Scenario: A favorite on the header
- **WHEN** the user drops the favorite "Calendar" on the Space header
- **THEN** "Calendar" leaves the grid and is the Space's last pinned tab, with its page

### Requirement: No pins in private windows
Incognito, guest and blank windows SHALL show no pinned section or favorites, and SHALL disable Pin Tab, New Folder…, the Tabs menu's Move to › and Collapse Pinned Tabs. Their tabs' menus SHALL offer neither Pin Tab nor Move to ›.

#### Scenario: Incognito
- **WHEN** the user opens an incognito window and presses Cmd+D
- **THEN** nothing is pinned, and the sidebar has no pinned section or favorites
