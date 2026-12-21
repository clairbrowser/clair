# Spec Delta

## MODIFIED Requirements

### Requirement: Recording dot on a favorite's tile
While a favorite's page uses the camera, the microphone or both, or is shared, its tile SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) at its bottom-trailing corner, the dot's centre 10 points from the tile's trailing and bottom edges, as in Arc, over the tile and clear of its icon, which keeps its place. The dot SHALL pulse and explain itself as a row's does.

#### Scenario: A favorite in a call
- **WHEN** a favorite's page starts using the camera
- **THEN** its tile shows the recording dot at its bottom-trailing corner, and its icon doesn't move

#### Scenario: Selected or not
- **WHEN** the user selects another tab while the favorite's page keeps the microphone
- **THEN** the favorite's tile, no longer selected, still shows the dot

#### Scenario: A favorite whose page isn't open
- **WHEN** a favorite's page is closed
- **THEN** its tile shows no dot
