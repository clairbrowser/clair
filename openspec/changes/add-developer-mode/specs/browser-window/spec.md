# Spec Delta

## MODIFIED Requirements

### Requirement: Top row follows the window controls
The sidebar's top-row buttons SHALL be vertically centred on the window controls, and the first of them SHALL start after the zoom button, wherever the system draws the window controls and whatever their size and spacing. The sidebar SHALL NOT narrow so far that the compact top row reaches the zoom button. While the toolbar shows, the top row SHALL hold no buttons, only the window controls; beside a developer mode page it SHALL hold what `developer-mode` says.

#### Scenario: Wherever the window controls are
- **WHEN** a native window opens with the sidebar shown and the toolbar off, wherever the system draws the window controls
- **THEN** the top-row buttons are centred on the window controls' centre line, and the hide-sidebar button starts after the zoom button, clear of it

#### Scenario: Narrowest sidebar
- **WHEN** the toolbar is off and the user drags the sidebar's edge as far left as it goes
- **THEN** the compact top row's back button starts after the zoom button

#### Scenario: Toolbar shown
- **WHEN** a native window opens with the sidebar and the toolbar shown
- **THEN** the sidebar's top row shows the window controls at their place and no buttons

#### Scenario: A developer mode page with the toolbar on
- **WHEN** the toolbar is on and a developer mode page shows beside the sidebar at its narrowest
- **THEN** the compact top row shows, centred on the window controls, and its back button starts after the zoom button
