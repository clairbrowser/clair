# Spec Delta

## ADDED Requirements

### Requirement: A pinned tab's speaker button
A pinned tab's row, in a folder or outside, SHALL show the speaker button a Today tab's row shows (`sidebar`), between its icon and its title, while its page plays sound or is muted. Clicking it SHALL mute or unmute the page. While the tab is away from its pinned URL, the button SHALL come after the "/".

#### Scenario: Playing
- **WHEN** the page of the pinned tab "Song" plays sound
- **THEN** its row shows the speaker button between its icon and its title

#### Scenario: Muting
- **WHEN** the user clicks the speaker button of "Song"
- **THEN** the page is muted, "Song" isn't selected by the click, and the button shows as muted

#### Scenario: Away from the pinned URL
- **WHEN** "Song" plays sound at another URL than its pinned URL
- **THEN** its row shows its icon, the "/", the speaker button and the title, and a click on the icon still goes back to the pinned URL
