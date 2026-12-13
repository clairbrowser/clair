# Spec Delta

## ADDED Requirements

### Requirement: Download start animation
When a download starts from a tab of the window, a download glyph SHALL fly along a curved path into the sidebar's downloads button, shrinking as it lands, in about 0.8 seconds. As the glyph lands, the button's glyph SHALL dip a little and come back up, as if catching it. A download starts once where its file is saved is decided: at once when downloads are saved to a folder, and when the user confirms the save dialog when each download asks where to save. Each download SHALL have its own flight.

#### Scenario: Download saved to a folder
- **WHEN** downloads are saved to a folder and the user clicks a link to a file
- **THEN** a download glyph appears just above the pointer as the download starts and flies along a curved path into the downloads button, shrinking as it lands, and the button's glyph dips and comes back up as it lands

#### Scenario: Asking where to save
- **WHEN** each download asks where to save and the user clicks a link to a file
- **THEN** the save dialog shows and no glyph flies until the user confirms it, and then a glyph flies from just above where the pointer is to the downloads button

#### Scenario: Save dialog cancelled
- **WHEN** the user cancels the save dialog
- **THEN** no glyph flies

#### Scenario: Two downloads at once
- **WHEN** a second download starts while the first one's glyph is still flying
- **THEN** a second glyph flies, and the first one's flight carries on

### Requirement: Where the download animation starts and lands
The glyph SHALL start just above where the pointer is as the download starts, as Arc's does, with the pointer inside the window or outside it, and SHALL be drawn inside the window only. While the downloads button isn't on screen, the glyph SHALL fly to the window's leading edge at the button's height, and the sidebar SHALL stay hidden.

#### Scenario: Save confirmed with the keyboard
- **WHEN** the user confirms the save dialog with Return while the pointer rests somewhere else in the window
- **THEN** the glyph starts just above where the pointer rests

#### Scenario: Pointer outside the window
- **WHEN** a download starts while the pointer is outside the window
- **THEN** the glyph's path starts just above the pointer, and the glyph shows only once it is inside the window

#### Scenario: Sidebar hidden
- **WHEN** a download starts while the sidebar is hidden and not revealed
- **THEN** the glyph flies to the window's leading edge at the height of the downloads button, the sidebar stays hidden, and nothing dips

### Requirement: When no download animation shows
Only the window whose tab started the download SHALL show the flight, and a download that no tab of a window started SHALL show none. A download SHALL fly once only, whichever window its tab is moved to afterwards. With Reduce Motion on, no glyph SHALL fly. The flight SHALL take no clicks, and SHALL NOT change the downloads button's progress, its mark for unseen downloads or the downloads list.

#### Scenario: Two windows of one profile
- **WHEN** a profile has two windows and a download starts from a tab of the first
- **THEN** the first window shows the flight and the second shows none, and both downloads buttons show the download's progress

#### Scenario: Tab moved to another window
- **WHEN** a download's glyph has flown in one window and its tab is then moved to another window while the download runs
- **THEN** no second glyph flies

#### Scenario: Download that no tab started
- **WHEN** a download starts that no tab of a window started, such as one an extension starts
- **THEN** no glyph flies, and the downloads button shows its progress

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a download starts
- **THEN** no glyph flies, the downloads button doesn't dip, and it shows the download's progress

#### Scenario: Clicking under the glyph
- **WHEN** the user clicks a link in the page while the glyph passes over it
- **THEN** the page takes the click
