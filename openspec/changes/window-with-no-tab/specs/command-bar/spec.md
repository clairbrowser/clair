# Spec Delta

## MODIFIED Requirements

### Requirement: Editing the current URL
Cmd+L, File > Open Location Bar and a click on the URL field SHALL open the command bar holding the active tab's full URL, all selected. Choosing a result SHALL navigate the active tab. Cmd+L while that command bar is open SHALL close it. In a window with no tab (`spaces`, "A window with no tab"), they SHALL open the command bar empty, for a new tab, as Cmd+T does. The menu item SHALL read "Open Location Bar" rather than Chromium's "Open Location…".

#### Scenario: Navigating the current tab
- **WHEN** the user presses Cmd+L, types `example.org` and presses Return
- **THEN** the active tab navigates to `https://example.org/`, and no new tab is created

#### Scenario: With no tab
- **WHEN** a window shows no tab, and the user presses Cmd+L, types `example.org` and presses Return
- **THEN** a tab opens `https://example.org/` at the top of the tab list, and it is active

#### Scenario: Pressing Cmd+L again
- **WHEN** the user presses Cmd+L twice
- **THEN** the second press closes the command bar and the active tab is unchanged

### Requirement: Command bar in a new window
A window that opens with no tab (`spaces`, "A window with no tab") SHALL open with the command bar showing, for a new tab, so typing goes straight into it, as in Arc. Esc SHALL close it and leave the window with no tab.

#### Scenario: New window
- **WHEN** the user presses Cmd+N and types `example.org` and Return
- **THEN** a tab opens `https://example.org/` in the new window, at the top of its Space's list

#### Scenario: Esc in a new window
- **WHEN** the user presses Cmd+N and then Esc
- **THEN** the command bar closes, the new window shows no tab, and its Space lists no new tab
