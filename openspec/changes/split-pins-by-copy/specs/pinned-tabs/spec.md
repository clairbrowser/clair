# Spec Delta

## MODIFIED Requirements

### Requirement: Pinned tab menu
A pinned tab's context menu SHALL offer, with a divider between each group: Copy Link and Duplicate; Unpin Tab and Pin to Favorites; Split with Tab › (`split-view`) and Move to Space (with more than one Space); Rename…, Mute or Unmute, and Edit Pinned Page ›; Close Tab while its page is open. It SHALL offer no Remove Pin. Copy Link SHALL copy the page's current URL, or the pinned URL while the page is closed. Duplicate SHALL open the same URL as a new Today tab at the top.

#### Scenario: Copy Link on a closed pinned tab
- **WHEN** the pinned tab "Mail" has no open page and the user chooses Copy Link
- **THEN** its pinned URL is copied

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the pinned tab "Docs"
- **THEN** a new Today tab at the top of the list shows the same URL, and "Docs" stays pinned

#### Scenario: The menu's items
- **WHEN** there is one Space and the user right-clicks the pinned tab "Mail", whose page is open
- **THEN** the menu offers Copy Link, Duplicate, a divider, Unpin Tab, Pin to Favorites, a divider, Split with Tab, a divider, Rename…, Mute, Edit Pinned Page, a divider and Close Tab

#### Scenario: The menu's last items
- **WHEN** the user right-clicks a pinned tab whose page is open
- **THEN** the menu ends with Close Tab, after a divider

#### Scenario: A closed pinned tab
- **WHEN** the user right-clicks a pinned tab whose page isn't open
- **THEN** the menu has no Close Tab and no divider before where it would be, and Mute is disabled

#### Scenario: Split with Tab
- **WHEN** the user right-clicks the pinned tab "Mail" and chooses Split with Tab › "News"
- **THEN** the window shows a split of a copy of "Mail" and "News", "News" focused, as a split row where "News" was in Today, and "Mail" stays pinned with its page, not selected
