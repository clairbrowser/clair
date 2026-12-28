## MODIFIED Requirements

### Requirement: The command bar over the focused pane
While the page is split, a command bar whose page loads in the focused pane (Cmd+L, a pane's host, or a split's new pane) SHALL open centred on that pane rather than on the window, its top a fixed way above the pane's middle, and SHALL stay 80 points or more from the window's edges, or centred on a window too narrow for that. One opened for a new tab (Cmd+T, File > New Tab or the sidebar's "New Tab" row) SHALL open centred on the window, as it does outside a split.

#### Scenario: Cmd+L in the trailing pane
- **WHEN** a split's trailing pane is focused and the user presses Cmd+L
- **THEN** the command bar opens centred on the trailing pane, with its URL selected

#### Scenario: New Tab in a split
- **WHEN** a split's trailing pane is focused and the user clicks the sidebar's "New Tab" row or presses Cmd+T
- **THEN** the command bar opens empty, centred on the window

#### Scenario: A narrow pane
- **WHEN** the focused pane is narrower than the command bar
- **THEN** the command bar opens as near the pane's centre as it can while staying 80 points from the window's edge
