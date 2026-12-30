# Spec Delta

## MODIFIED Requirements

### Requirement: Navigation controls
The sidebar's top row SHALL hold, after the window controls, a button that hides the sidebar, then back, forward and reload. Back and forward SHALL be dimmed and inert when the active tab can't go that way. Reload SHALL become stop while the active tab loads. In a sidebar too narrow for it, the row SHALL hold back, forward and a menu offering reload (or stop) and Hide Sidebar. The toolbar SHALL take these buttons (but see `developer-mode`), and a split's pane headers back, forward and reload.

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
- **WHEN** the toolbar is shown, over a page that isn't in developer mode
- **THEN** the sidebar's top row shows only the window controls, and the hide-sidebar button, back, forward and reload are in the toolbar

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split
- **THEN** the sidebar's top row shows the window controls and the hide-sidebar button where they were, and back, forward and reload are in the pane headers

#### Scenario: A developer mode page with the toolbar on
- **WHEN** the toolbar is on, the sidebar is shown and the active tab shows `http://localhost:3000/`
- **THEN** the top row shows the hide-sidebar button, back, forward and reload after the window controls
