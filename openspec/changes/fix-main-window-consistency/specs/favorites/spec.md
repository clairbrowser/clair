## MODIFIED Requirements

### Requirement: Favorite menu
A favorite's context menu SHALL offer, with a divider between each group: Copy Link; Rename…, Mute or Unmute, and Edit Pinned Page › (`pinned-tabs`); Split with Tab › (`split-view`) and Duplicate; Remove Favorite. The items SHALL be the same whether or not the window shows its page or it's open (`sidebar`, "Mute in menus", says when Mute is disabled). Hovering a tile SHALL show no button.

#### Scenario: The shown favorite's menu
- **WHEN** the window shows "Mail", which plays sound, and the user right-clicks its tile
- **THEN** the menu offers Copy Link, a divider, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, a divider and Remove Favorite

#### Scenario: A favorite that isn't shown
- **WHEN** the window shows another tab and the user right-clicks the tile of "Mail", whose page is open
- **THEN** the menu offers the same items

#### Scenario: A favorite whose page isn't open
- **WHEN** the user right-clicks the tile of "Calendar", whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

### Requirement: Double-clicking a favorite goes back to its pinned URL
Double-clicking a favorite's tile while its page is open at another URL than its pinned URL SHALL load its pinned URL, as Back to Pinned URL does (`pinned-tabs`), as in Arc. The first click SHALL select the favorite, as a click does. A double-click SHALL NOT reload a favorite at its pinned URL. On a favorited split's tile it SHALL do the same to the page double-clicked alone (`split-view`, "Clicking the favorite split tile").

#### Scenario: A favorite navigated away
- **WHEN** the favorite "Mail", pinned at `https://mail.example.com/`, shows `https://mail.example.com/settings` and the user double-clicks its tile
- **THEN** "Mail" loads `https://mail.example.com/`, its tile is selected, and Back returns to `https://mail.example.com/settings`

#### Scenario: A favorite at its pinned URL
- **WHEN** "Mail" shows `https://mail.example.com/` and the user double-clicks its tile
- **THEN** "Mail" is selected and its page isn't reloaded

#### Scenario: A favorite that isn't open
- **WHEN** "Mail"'s page isn't open and the user double-clicks its tile
- **THEN** "Mail" opens at `https://mail.example.com/`, loaded once

#### Scenario: A favorited split navigated away
- **WHEN** a favorited split's "Mail" pane shows another page of its site and the user double-clicks the split's tile
- **THEN** if it was "Mail"'s half, "Mail"'s pane loads its pinned URL; if it was the other, neither pane navigates; either way the focus is where it was last
