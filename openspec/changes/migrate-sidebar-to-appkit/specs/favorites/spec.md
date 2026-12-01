# Spec Delta

## ADDED Requirements

### Requirement: Overshooting the drop zone
While the drop zone is open, a drag up to 10 pt above the zone SHALL count as over it, as in Arc: the zone shows as it does under a drag, and the drag shows its tile. The zone SHALL therefore show so as it opens, with the pointer just above the Space header, without the pointer moving back down.

#### Scenario: As the zone opens
- **WHEN** a profile has no favorites, its box was dismissed, and the user drags a Today tab up until the zone opens, and stops
- **THEN** the zone shows its solid border and the drag its tile, and a drop there makes the tab the profile's first favorite

#### Scenario: Just above the zone
- **WHEN** the zone is open and the pointer is 8 pt above it
- **THEN** the zone still shows as under the drag

#### Scenario: Further above
- **WHEN** the pointer is 14 pt above the zone
- **THEN** the zone shows its dashed border, and the drag its own image
