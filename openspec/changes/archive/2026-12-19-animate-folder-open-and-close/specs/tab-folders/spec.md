# Spec Delta

## MODIFIED Requirements

### Requirement: The folder row
A folder's row SHALL show a folder icon and its name, bold, as in Arc. Its items SHALL be listed under it while it's open, indented 16 pt from it. The icon SHALL be drawn open while the folder is open, closed while it's closed, and closed with "•••" while it's closed and lists a tab. The icon SHALL have Arc's closed and open shapes, filled and tinted with the Mac's accent colour, where Arc's takes its Space's colour.

#### Scenario: Open
- **WHEN** the folder "Docs" holds "Spec" and "Plan" and is open
- **THEN** its row shows the open icon, and "Spec" and "Plan" are listed under it, indented

#### Scenario: Closed with an open tab
- **WHEN** "Docs" is closed and lists "Spec"
- **THEN** its icon shows "•••"

#### Scenario: Nested
- **WHEN** the open folder "Docs" holds the open folder "Drafts", which holds "Plan"
- **THEN** the row of "Drafts" is indented 16 pt, and the row of "Plan" 32 pt

#### Scenario: An open tab deeper in
- **WHEN** "Docs" is closed and holds "Drafts", which holds "Plan", and the window shows "Plan"
- **THEN** the icon of "Docs" shows "•••"

#### Scenario: Closed with an open tab it doesn't list
- **WHEN** "Docs" is closed and lists nothing, though the page of "Spec" is open
- **THEN** its icon is the closed one, without "•••"

#### Scenario: Light Mode
- **WHEN** the sidebar is in Light Mode and the accent colour is blue
- **THEN** a folder's icon has a blue outline, a lighter blue back and a front that's nearly white

#### Scenario: Dark Mode
- **WHEN** the sidebar is in Dark Mode and the accent colour is blue
- **THEN** a folder's icon has a nearly white outline, a lighter blue back and a blue front

#### Scenario: Another accent colour
- **WHEN** the user changes the Mac's accent colour to green
- **THEN** every folder's icon is tinted green, without a relaunch

### Requirement: Folder open and close animation
Opening a folder SHALL slide the rows it shows, its folders' and their tabs' included, down from under its row as one block, each hidden until it has passed the row's lower edge, the rows below moving down with them. Closing it SHALL slide the rows it hides up under its row the same way, their titles showing, the rows below following. Each SHALL take about 0.2 seconds for any number of rows, as in Arc, also while the list scrolls. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening
- **WHEN** the closed folder "Docs" holds "Spec" and "Plan", "Mail" is listed below it, and the user clicks its row
- **THEN** "Spec" and "Plan" slide down from under "Docs", and "Mail" moves down with them, within about 0.2 seconds

#### Scenario: Opening, partway
- **WHEN** "Docs" is halfway through opening
- **THEN** "Plan" shows just below "Docs" with "Mail" right under it, "Spec" is still hidden, and no row is drawn over "Docs" or over "Mail"

#### Scenario: Closing
- **WHEN** the open folder "Docs" holds "Spec" and "Plan", neither page open, and the user clicks its row
- **THEN** "Spec" and "Plan" slide up under "Docs" with their titles showing, and the rows below follow them up

#### Scenario: Closing, partway
- **WHEN** "Docs" is halfway through closing
- **THEN** "Plan" still shows just below "Docs", with its title, and "Mail" right under it

#### Scenario: Closing with an open tab
- **WHEN** the window shows "Spec", the page of "Plan" isn't open, and the user closes "Docs"
- **THEN** "Plan" slides away, and "Spec" stays listed under "Docs"

#### Scenario: A list that scrolls
- **WHEN** the list has more rows than fit and the user opens a folder
- **THEN** its tabs slide down as in a list that fits

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens a folder
- **THEN** its tabs are listed at once

#### Scenario: A folder with many tabs
- **WHEN** the user opens a folder that holds thirty tabs
- **THEN** they slide down in the time two would take, moving faster, and the icon opens as it does for two

#### Scenario: A nested folder
- **WHEN** the closed folder "Docs" holds the open folder "Drafts" with "Plan", no page open, and the user clicks the row of "Docs"
- **THEN** "Drafts" and "Plan" slide down together from under "Docs"

## ADDED Requirements

### Requirement: Folder icon animation
As a folder opens, its icon's front SHALL lean out from the closed drawing to the open one, and as it closes, swing back, starting with the rows' slide and taking as long, as in Arc. The "•••" of a closed folder that lists a tab SHALL fade out as it opens and in as it closes. An icon whose folder didn't just open or close SHALL be drawn in its state at once. With Reduce Motion, the icon SHALL change at once.

#### Scenario: Opening
- **WHEN** the user clicks the closed folder "Docs"
- **THEN** its icon's front leans out to the open drawing within about 0.2 seconds, while its tabs slide down

#### Scenario: Closing with a listed tab
- **WHEN** the window shows "Spec" and the user closes "Docs"
- **THEN** the icon's front swings back to the closed drawing while "•••" fades in

#### Scenario: An empty folder
- **WHEN** the user clicks the closed folder "Reading", which holds nothing
- **THEN** its icon leans open the same way, though no row moves

#### Scenario: A folder that comes into view
- **WHEN** the user scrolls an open folder into view, or switches to a Space that has one
- **THEN** its icon is the open one from the first frame

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens a folder
- **THEN** its icon is the open one at once
