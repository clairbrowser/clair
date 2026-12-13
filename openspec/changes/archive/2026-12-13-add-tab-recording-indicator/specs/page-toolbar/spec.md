# Spec Delta

## MODIFIED Requirements

### Requirement: Toolbar controls
The toolbar SHALL hold, from its leading edge, the sidebar toggle, back, forward and reload, and the host in the middle. At its trailing end it SHALL hold the split button (`split-view`) nearest the card's edge, as in Arc, then to its left the site-controls button, the pinned extensions and the permission indicators. Both groups SHALL be evenly spaced, alike, with the same margin from the card's edges, and every control SHALL be vertically centred in the toolbar.

#### Scenario: Leading controls
- **WHEN** a window shows the toolbar, with the sidebar shown or hidden
- **THEN** the sidebar toggle, back, forward and reload sit at the toolbar's leading end in that order, evenly spaced, in the same place relative to the card's leading edge

#### Scenario: Trailing controls
- **WHEN** the active tab shares the screen and two extensions are pinned
- **THEN** from the trailing end, the toolbar shows the split button, the site-controls button, the second and first pinned extensions and the screen-sharing indicator, in that order, evenly spaced, with the split button as far from the card's trailing edge as the sidebar toggle is from its leading edge

#### Scenario: A tab using the camera
- **WHEN** the active tab uses the camera, the microphone and the user's location, with the sidebar shown or hidden
- **THEN** the toolbar shows no indicator for any of them
