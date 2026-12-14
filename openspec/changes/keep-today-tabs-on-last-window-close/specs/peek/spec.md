# Spec Delta

## MODIFIED Requirements

### Requirement: Peeks end with the session
Peeks SHALL NOT outlive the session. Session restore, after a quit or a crash, and reopening the last window after it closed (`spaces`, "Closing a window keeps its tabs") SHALL restore a Peek's parent tab without its Peek. A close or quit that a page's leave-page confirmation cancels SHALL leave the Peeks open. An expanded Peek is a normal tab and SHALL be restored as one.

#### Scenario: Quit with a Peek open
- **WHEN** a tab has a Peek open, and the user quits and relaunches Clair with session restore on
- **THEN** the tab is restored without its Peek, and no tab for the Peek's page is restored

#### Scenario: Reopening a closed window
- **WHEN** the last window, with a Today tab that has a Peek open, is closed, and the user reopens it from the Dock, with Cmd+N or with Cmd+Shift+T
- **THEN** the tab comes back without its Peek, and no tab for the Peek's page comes back

#### Scenario: Staying on a page that asks
- **WHEN** a window has a tab with a Peek and a page that asks before it's left, and the user closes the window and chooses to stay
- **THEN** the window stays open with the Peek
