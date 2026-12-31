# Spec Delta

## MODIFIED Requirements

### Requirement: The menu of selected tabs
For a selection without a folder, the menu SHALL offer, with a divider between each group: Copy Links, and Pin Tabs when every row is in Today; Mute or Unmute, Duplicate, Move to › (`spaces`) and New Folder with N Items; Remove Pins when every row is pinned, and otherwise Close Tabs. It SHALL NOT offer Change Icon…, Remove Icon, Rename…, Split with Tab ›, Edit Pinned Page ›, Unpin Tabs or Close Tabs Below.

#### Scenario: Three Today tabs
- **WHEN** the user right-clicks one of three selected Today tabs
- **THEN** the menu offers Copy Links, Pin Tabs, a divider, Mute, Duplicate, Move to, New Folder with 3 Items, a divider and Close Tabs

#### Scenario: Pinned tabs
- **WHEN** two pinned tabs are selected
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, Move to, New Folder with 2 Items, a divider and Remove Pins

#### Scenario: Pinned and Today tabs
- **WHEN** a pinned tab and a Today tab are selected
- **THEN** the menu offers Copy Links, a divider, Mute, Duplicate, Move to, New Folder with 2 Items, a divider and Close Tabs

#### Scenario: With another Space
- **WHEN** there are two Spaces, and two Today tabs are selected in "Home"
- **THEN** Move to comes after Duplicate and lists Favorites, a divider and the other Space

#### Scenario: No open page
- **WHEN** two pinned tabs without open pages are selected
- **THEN** Mute is disabled, as in a pinned tab's own menu, and the menu still ends with Remove Pins
