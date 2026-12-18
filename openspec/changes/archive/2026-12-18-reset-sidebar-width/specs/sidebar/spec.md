# Spec Delta

## MODIFIED Requirements

### Requirement: Resizing the sidebar
The user SHALL be able to resize the sidebar by dragging its trailing edge, between Arc's limits of 164 and 500 points. A double-click on the edge SHALL set the sidebar to its default width, 228 points, as in Arc, unless the window is too narrow to leave the page its minimum. New windows SHALL open with the most recently chosen width and hidden state.

#### Scenario: Narrowest sidebar
- **WHEN** the user drags the sidebar's edge as far left as it goes
- **THEN** the sidebar stops at 164 points wide

#### Scenario: Wider sidebar
- **WHEN** the user drags the sidebar's edge to make it wider and opens a new window
- **THEN** the new window's sidebar has the wider width

#### Scenario: Double-click resets the width
- **WHEN** the sidebar is 400 points wide and the user double-clicks its edge, then opens a new window
- **THEN** the sidebar is 228 points wide, and so is the new window's

### Requirement: Extension actions
The sidebar SHALL show the actions of extensions the user has pinned as tiles with their icons and badges, in a row of their own below the URL field at every sidebar width, while the toolbar is off. Clicking an action SHALL run it as Chromium's toolbar would, opening its popup window beside the tile, as `extensions` defines. An action that's off for the active tab SHALL be dimmed and SHALL NOT run when clicked. The row SHALL show only while some extension is pinned.
#### Scenario: Icon size
- **WHEN** an extension is pinned and the toolbar is off
- **THEN** its tile in the sidebar is 28 points tall and draws the extension's icon at 16 points, as in Arc

#### Scenario: Pinned extension with a popup
- **WHEN** the user clicks a pinned extension's tile and its action has a popup
- **THEN** the popup window opens beside that tile and is interactive

#### Scenario: Pinned extension that's off for the tab
- **WHEN** a pinned extension's action is off for the active tab and the user clicks its tile
- **THEN** the tile stays dimmed and the action doesn't run, and right-clicking the tile still shows the extension's menu

#### Scenario: Badge text
- **WHEN** an extension sets its action's badge text to "3"
- **THEN** its tile in the sidebar shows a "3" badge

#### Scenario: Badge with the default colours
- **WHEN** an extension sets badge text without setting its colours
- **THEN** the badge shows black text on white in Light Mode, and white text on near-black in Dark Mode

#### Scenario: Badge colours set by the extension
- **WHEN** an extension sets its badge's background with `chrome.action.setBadgeBackgroundColor` and its text colour with `chrome.action.setBadgeTextColor`
- **THEN** the badge uses both colours, and without a text colour it uses black or white, whichever contrasts more with the background

#### Scenario: Extension without a pin
- **WHEN** the user opens the Site Control Center and chooses an unpinned extension
- **THEN** its action runs, and its popup window opens beside the site-controls button

#### Scenario: Nothing pinned
- **WHEN** extensions are installed and none of them is pinned
- **THEN** the sidebar shows no row for them

#### Scenario: Newly installed extension
- **WHEN** the user installs an extension with an action
- **THEN** its tile appears among the pinned actions, and the row shows if it was hidden

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown and an extension is pinned
- **THEN** the sidebar shows no row for it, and its tile is in the toolbar

