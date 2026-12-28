## MODIFIED Requirements

### Requirement: Icon controls
Every icon control in the sidebar, buttons and menus alike, SHALL highlight under the pointer, as in Arc, except while disabled, and SHALL dim while the window isn't key. A tab's speaker and close buttons SHALL keep their grey while the window isn't key, as their row looks the same then, and a pinned extension keeps its own icon. Each icon control SHALL have a VoiceOver label in its tooltip's words.

#### Scenario: Highlight
- **WHEN** the pointer rests on the downloads button, or on the back button while the tab can't go back
- **THEN** a rounded highlight shows behind the downloads button, and none behind the disabled back button

#### Scenario: Window in the background
- **WHEN** another window is key
- **THEN** the sidebar's icon controls dim, and a hovered tab's close button keeps its grey

### Requirement: Tab list
Below the pinned section, the sidebar SHALL show a "New Tab" row and then every Today tab of the Space the window shows, from every window, in the Space's tab order, with its favicon and title. The active tab SHALL be highlighted, the same whether or not the window is key. A tab that plays sound or is muted SHALL show a speaker between its favicon and title, as in Arc, that mutes or unmutes it, with the tooltip "Mute this tab" or "Unmute this tab". It SHALL scroll when it doesn't fit.

#### Scenario: Selecting a tab
- **WHEN** the user clicks a tab row
- **THEN** that tab becomes active and its row is highlighted

#### Scenario: Muting a tab
- **WHEN** a tab plays sound and the user clicks its speaker
- **THEN** the tab is muted and its speaker shows as muted

#### Scenario: Many tabs
- **WHEN** the window has more tabs than the sidebar can show
- **THEN** the tab list scrolls, and the top row, URL field and footer stay in place

#### Scenario: Another Space's tabs
- **WHEN** "Home" has two tabs and "Work" has three, and the window shows "Work"
- **THEN** the list shows the three tabs of "Work" and none of "Home"

#### Scenario: A tab opened in another window
- **WHEN** two windows show "Home" and a tab is opened in the first
- **THEN** the second window's list shows it too

## ADDED Requirements

### Requirement: A pressed icon button
While an icon button is pressed, its highlight SHALL shrink to 93 % of its size about its middle and its glyph SHALL turn to 92 % opacity, both over 0.15 seconds, and back on release. The sidebar's sidebar button and its URL field's buttons SHALL shrink whole instead, their glyphs included. With Reduce Motion on, a press SHALL show at once. Tiles, pills, badges and the Space switcher's items SHALL dim to three quarters instead.

#### Scenario: Press
- **WHEN** the user holds the mouse button down on a hovered tab's close button
- **THEN** the highlight behind the × shrinks a little and the × darkens, without the button turning fainter

#### Scenario: Press dragged off
- **WHEN** the pointer leaves the button during a press
- **THEN** the button goes back to its resting look
