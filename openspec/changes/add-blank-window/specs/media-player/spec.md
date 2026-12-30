# Spec Delta

## MODIFIED Requirements

### Requirement: Which windows show a card
Every regular window SHALL show the cards of the tabs every regular window holds, of any Space and profile, in the same order. An incognito, guest or blank window SHALL show its own tabs' cards alone, and no other window SHALL show those.

#### Scenario: Another window
- **WHEN** a tab plays in window A, which shows it, and window B is open on any Space
- **THEN** B shows a card for the tab, whose controls act on it, and A shows none

#### Scenario: A window opened later
- **WHEN** the only window shows a tab whose media was played and paused there, and the user opens another window
- **THEN** the new window shows no card for it

#### Scenario: Another profile
- **WHEN** a tab in a Space of one profile plays and a window shows a Space of another
- **THEN** that window shows the tab's card

#### Scenario: Incognito
- **WHEN** a tab plays in the background of an incognito window and another in that of a regular window
- **THEN** each window shows the card of its own tab alone, and a second incognito window shows neither

### Requirement: The card's place
The cards SHALL sit at the bottom of the sidebar, across its width with the inset the update banner has, directly above the update banner when one shows and above the footer otherwise. The tab list SHALL end above them. They SHALL show in incognito, guest and blank windows too, for those windows' tabs.

#### Scenario: No update banner
- **WHEN** a card shows and no update banner does
- **THEN** the card sits directly above the footer, and the tab list ends above the card

#### Scenario: With the update pill
- **WHEN** a card shows while the update pill does
- **THEN** the card sits directly above the pill

#### Scenario: Many tabs
- **WHEN** the tab list has more rows than fit and a card shows
- **THEN** the list scrolls above the card, and no row shows behind it
