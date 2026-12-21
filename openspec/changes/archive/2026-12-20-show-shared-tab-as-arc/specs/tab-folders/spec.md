# Spec Delta

## MODIFIED Requirements

### Requirement: A closed folder keeps a playing or recording tab listed
A closed folder SHALL also list a tab in it, at any depth, while its page or its Peek's plays sound, muted or not, uses the camera or the microphone, or is shared, so the row's speaker button and recording dot stay in view. Once that ends, the folder SHALL list the tab only if "What a closed folder lists" has it.

#### Scenario: Playing as the folder closes
- **WHEN** "Song" in the open folder "Music" plays sound, the window shows a Today tab, and the user closes "Music"
- **THEN** "Music" lists "Song" with its speaker button, and its icon shows "•••"

#### Scenario: Starting in a closed folder
- **WHEN** the closed folder "Music" lists nothing, and the page of "Song" in it, which is open, starts to play
- **THEN** "Music" lists "Song"

#### Scenario: It stops
- **WHEN** "Music" lists "Song" only because it plays, and the sound ends
- **THEN** "Music" no longer lists "Song", and the page of "Song" stays open

#### Scenario: A call
- **WHEN** "Meeting" in the open folder "Work" uses the microphone, the window shows a Today tab, and the user closes "Work"
- **THEN** "Work" lists "Meeting" with its recording dot
