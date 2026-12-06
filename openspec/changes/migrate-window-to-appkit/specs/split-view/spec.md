# Spec Delta

## MODIFIED Requirements

### Requirement: The focused pane
One pane of a split SHALL be focused. It SHALL have a 2-point ring in the accent colour, as in Arc. Clicking anywhere in the other pane, its header included, SHALL focus it. A newly made split SHALL focus the pane that was added.

#### Scenario: Clicking the other pane
- **WHEN** the leading pane is focused and the user clicks in the trailing pane's page
- **THEN** the trailing pane is focused and ringed, the click reaches its page, and the leading pane loses its ring

#### Scenario: Clicking a blank part of the other pane's header
- **WHEN** the leading pane is focused and the user presses on a part of the trailing pane's header that holds no control
- **THEN** the trailing pane is focused and ringed, and a drag from that press still moves the window
