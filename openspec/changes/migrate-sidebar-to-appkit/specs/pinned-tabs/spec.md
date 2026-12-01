# Spec Delta

## ADDED Requirements

### Requirement: Pinned section collapse animation
Collapsing the pinned section SHALL slide the rows it hides up, the rows below following. Expanding it SHALL slide them back down, the rows below moving down with them. Both SHALL take as long as a folder's tabs do (`tab-folders`), also while the list scrolls. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Collapsing
- **WHEN** a Space has four pinned tabs, the second active, and the user clicks the chevron
- **THEN** the other three slide away, the second stays listed, and the divider and the Today tabs move up

#### Scenario: Expanding a list that scrolls
- **WHEN** a collapsed Space has more rows than fit once expanded, and the user clicks the chevron
- **THEN** the pinned rows slide down as in a list that fits

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user collapses the pinned section
- **THEN** the rows change at once

## MODIFIED Requirements

### Requirement: Dropping on the Space header
Dropping a Today tab, a pinned tab or a favorite on the header of the Space the window shows SHALL pin it last in that Space, keeping its page, as Pin Tab does, whether the pinned section is empty, expanded or collapsed. While a drag is over the header, an accent band SHALL cover the header. The drop SHALL be a move: the pointer SHALL show no "+". Incognito and guest windows SHALL take no drop there.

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
