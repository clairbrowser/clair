# Spec Delta

## ADDED Requirements

### Requirement: Room between the tab list and the update banner
The tab list SHALL end 8 points above whatever the update banner shows, the pill or an open card, as in Arc. While the list scrolls, the line that marks its end (`sidebar`, `Sidebar footer`) SHALL show there, 8 points clear of the banner, and none SHALL show between the banner and the footer. While a media player card shows above the banner, the list SHALL end above that card instead (`media-player`, `Room between the tab list and the cards`).

#### Scenario: A list that scrolls behind the pill's place
- **WHEN** the waiting update's pill shows and the window has more tabs than fit above it
- **THEN** the list's rows end at a line 8 points above the pill, with nothing but the sidebar's background between the line and the pill

#### Scenario: The open card
- **WHEN** the list scrolls and the pointer opens the pill into its card
- **THEN** the line is 8 points above the card's top edge as it grows and once it is open

#### Scenario: A list that fits
- **WHEN** the tabs fit above the banner
- **THEN** no line shows

#### Scenario: A player card above the banner
- **WHEN** the list scrolls while a media player card shows above the pill
- **THEN** the line shows 8 points above the player card, and none shows directly above the pill
