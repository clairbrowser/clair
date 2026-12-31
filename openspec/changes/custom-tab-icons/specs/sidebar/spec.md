# Spec Delta

## MODIFIED Requirements

### Requirement: Today tab menu
A Today tab's context menu SHALL offer, with a divider between each group: Copy Link and Pin Tab; Change Icon…, Remove Icon if it has a custom icon (`tab-icons`), Rename… and Mute or Unmute; Split with Tab › (`split-view`), Duplicate and Move to › (`spaces`); Close Tab and Close Tabs Below. A group whose items are all left out SHALL be left out with its divider. Close Tabs Below SHALL close only the Today tabs below it.

#### Scenario: Close Tabs Below leaves pinned tabs
- **WHEN** the user chooses Close Tabs Below on the first Today tab of a Space with pinned tabs
- **THEN** the Today tabs below it close, and the pinned tabs stay

#### Scenario: Today tab's menu
- **WHEN** the user right-clicks a Today tab's row
- **THEN** the menu offers Copy Link, Pin Tab, a divider, Change Icon…, Rename…, Mute, a divider, Split with Tab, Duplicate, Move to, a divider, Close Tab and Close Tabs Below

#### Scenario: With another Space
- **WHEN** there are two Spaces, "Home" and "Work", and the user right-clicks a Today tab's row in "Home"
- **THEN** Move to lists Favorites, a divider and "Work"

#### Scenario: Incognito
- **WHEN** the user right-clicks a tab's row in an incognito window
- **THEN** the menu offers Copy Link, a divider, Mute, a divider, Split with Tab, Duplicate, a divider, Close Tab and Close Tabs Below

#### Scenario: A Today tab with a custom icon
- **WHEN** the user right-clicks the row of a Today tab whose icon is 🍎
- **THEN** the menu offers Remove Icon between Change Icon… and Rename…
