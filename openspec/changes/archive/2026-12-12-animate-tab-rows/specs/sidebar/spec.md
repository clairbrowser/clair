## ADDED Requirements

### Requirement: Tab rows coming and going
When a tab opens in the Space shown, its row SHALL fade in where it goes while the rows below slide down to make room; when a tab closes, its row SHALL fade out while the rows below slide up into its place; each in about 0.1 seconds, as in Arc. Other changes to the list, such as a reorder or a row replaced by another, SHALL stay at once. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Opening a tab
- **WHEN** the Today list holds "Mail" and the user opens a URL from the command bar with Cmd+T
- **THEN** the new tab's row fades in at the top of the list while "Mail" slides down below it, within about 0.1 seconds

#### Scenario: Closing a tab
- **WHEN** the Today list holds "Mail" and "Docs" and the user closes "Mail"
- **THEN** "Mail"'s row fades out while "Docs" slides up into its place, within about 0.1 seconds

#### Scenario: Reordering
- **WHEN** the user drags the third tab above the first
- **THEN** the rows change at once, without fading

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens or closes a tab
- **THEN** the rows change at once
