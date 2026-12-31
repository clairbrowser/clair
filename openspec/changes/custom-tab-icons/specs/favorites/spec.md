# Spec Delta

## MODIFIED Requirements

### Requirement: Favorite menu
A favorite's context menu SHALL offer, with a divider between each group: Copy Link; Change Icon…, Remove Icon if it has a custom icon (`tab-icons`), Rename…, Mute or Unmute, and Edit Pinned Page › (`pinned-tabs`); Split with Tab › (`split-view`) and Duplicate; Remove Favorite. The items SHALL be the same whether or not the window shows its page or it's open (`sidebar`, "Mute in menus", says when Mute is disabled). Hovering a tile SHALL show no button.

#### Scenario: The shown favorite's menu
- **WHEN** the window shows "Mail", which plays sound, and the user right-clicks its tile
- **THEN** the menu offers Copy Link, a divider, Change Icon…, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, a divider and Remove Favorite

#### Scenario: A favorite that isn't shown
- **WHEN** the window shows another tab and the user right-clicks the tile of "Mail", whose page is open
- **THEN** the menu offers the same items

#### Scenario: A favorite whose page isn't open
- **WHEN** the user right-clicks the tile of "Calendar", whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

#### Scenario: A favorite with a custom icon
- **WHEN** the user right-clicks the tile of a favorite whose icon is 📬
- **THEN** the menu offers Remove Icon between Change Icon… and Rename…
