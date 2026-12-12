# Spec Delta

## MODIFIED Requirements

### Requirement: Navigation controls
The sidebar's top row SHALL hold, after the window controls, a button that hides the sidebar, then back, forward and reload. Back and forward SHALL be dimmed and inert when the active tab can't go that way. Reload SHALL become stop while the active tab loads. In a sidebar too narrow for it, as in Arc, the row SHALL hold back, forward and a menu offering reload (or stop) and Hide Sidebar. The toolbar SHALL take all but the window controls, and a split's pane headers back, forward and reload.

#### Scenario: Going back
- **WHEN** the user has followed a link in the active tab and clicks back
- **THEN** the tab returns to the previous page, and forward becomes available

#### Scenario: Loading
- **WHEN** the active tab starts loading a page
- **THEN** reload shows as stop until loading ends, and clicking it stops the load

#### Scenario: Narrow sidebar
- **WHEN** the toolbar is off and the user narrows the sidebar until the hide-sidebar button, back, forward and reload no longer fit after the window controls
- **THEN** the top row shows back, forward and a "More" menu with Reload and Hide Sidebar

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown
- **THEN** the sidebar's top row shows only the window controls, and the hide-sidebar button, back, forward and reload are in the toolbar

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split
- **THEN** the sidebar's top row shows the window controls and the hide-sidebar button where they were, and back, forward and reload are in the pane headers

### Requirement: Hiding the sidebar
Cmd+S, the sidebar button and View > Hide Sidebar SHALL hide the sidebar with the system's animation for a collapsing pane, the page resizing with it as it moves, and the card SHALL grow to fill the window, keeping a margin of about 10 points on every edge, as in Arc. Hiding SHALL also hide the window controls. The same commands SHALL show it again, and the View menu item SHALL read "Show Sidebar" while it is hidden. File > Save Page As… SHALL move to Shift+Cmd+S, as in Arc.

#### Scenario: Hiding and showing
- **WHEN** the user presses Cmd+S twice
- **THEN** the sidebar animates out and the card grows towards the leading edge with its other margins unchanged, then the sidebar animates back and the card returns to its inset

#### Scenario: Save Page As on Shift+Cmd+S
- **WHEN** the user presses Cmd+S with a page focused, and then Shift+Cmd+S
- **THEN** Cmd+S hides the sidebar without opening a save panel, and Shift+Cmd+S opens the save panel for the page
