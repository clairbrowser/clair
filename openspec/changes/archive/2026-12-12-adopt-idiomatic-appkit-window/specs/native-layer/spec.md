# Spec Delta

## ADDED Requirements

### Requirement: Window layout checked by machine
The browser window's layout SHALL be checked without a person looking at it. The merge gate's unit tests SHALL fail when a view of the browser window, laid out at the sizes it can take, has an ambiguous layout or constraints that can't all hold. A run of the runtime suite SHALL fail when the packaged app reports either while the suite drives it.

#### Scenario: A view with an ambiguous layout
- **WHEN** a pull request adds a view to the browser window whose width nothing decides
- **THEN** the native layer's unit tests fail in the merge gate, naming the view

#### Scenario: Constraints that conflict at a small size
- **WHEN** a pull request gives a row of the sidebar two controls whose required widths don't fit the narrowest sidebar
- **THEN** the native layer's unit tests fail in the merge gate at that width

#### Scenario: A conflict only the packaged app meets
- **WHEN** the runtime suite drives a packaged Clair whose window reports constraints that can't all hold
- **THEN** the run fails, and its log has the report

### Requirement: The window follows its state on every supported macOS
What the browser window shows SHALL follow the state it shows, within the same turn of the event loop or the next, with no relaunch and no action by the user, on every macOS version Clair supports. Clair SHALL check at launch that the system keeps its views up to date this way, and SHALL log an error naming the macOS version when it doesn't.

#### Scenario: A tab's title changes
- **WHEN** the active tab's page changes its title while its row shows in the sidebar
- **THEN** the row shows the new title without the user doing anything

#### Scenario: A state shown in two places
- **WHEN** the active tab starts loading while the toolbar and the sidebar both show
- **THEN** reload shows as stop in the toolbar, and the tab's row shows its spinner, at the same time

#### Scenario: The system doesn't keep views up to date
- **WHEN** Clair launches on a macOS where the system's tracking of what views show isn't working
- **THEN** Clair's log has an error saying so, with the macOS version
