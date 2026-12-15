# Spec Delta

## ADDED Requirements

### Requirement: The update banner covers no tabs
The tab list SHALL end above whatever the update banner shows, the pill or an open card, and SHALL take the room back as the banner shrinks or goes. A list that shows its last tab as the banner grows SHALL go on showing it, moving up as far as that takes. A list scrolled elsewhere SHALL NOT move.

#### Scenario: Update Complete with more tabs than fit
- **WHEN** the "Update Complete!" card shows and the tab list holds more tabs than fit above it
- **THEN** the list ends above the card, and scrolling it to its end shows the last Today tab whole above the card

#### Scenario: Hovering the pill with the last Today tab in view
- **WHEN** the tabs fill the list down to the waiting update's pill, the last Today tab in view, and the pointer moves onto the pill
- **THEN** the list moves up so that the last Today tab shows whole above the open card, and moves back once the pointer leaves

#### Scenario: Room to spare
- **WHEN** the tabs end further above the pill than the card grows, and the pointer moves onto the pill
- **THEN** the card opens and no tab moves

## MODIFIED Requirements

### Requirement: The banner opens on hover
While the pointer is over the waiting-update pill, it SHALL grow upward into a card holding the title "New Clair Version Available" and a "Restart and Update" button. When the pointer leaves the card, it SHALL collapse back into the pill. The card SHALL have no update settings.

#### Scenario: Hovering the pill
- **WHEN** the pointer moves onto the pill
- **THEN** the pill grows upward into a card with the title and a "Restart and Update" button, and the tab list ends above the card

#### Scenario: Pointer leaves
- **WHEN** the card is open and the pointer moves off it
- **THEN** the card collapses back into the pill
