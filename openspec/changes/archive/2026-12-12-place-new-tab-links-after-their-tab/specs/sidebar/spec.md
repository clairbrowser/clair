## ADDED Requirements

### Requirement: Links opened in a new foreground tab
A link opened in a new active tab, as a `target="_blank"` link or Cmd+Shift-click, SHALL be inserted directly below the row of the tab it was clicked in, before the rows that came from that tab, as Chromium places it, and SHALL count as having come from that tab ("Links opened in the background"). A tab, its Peek and its split are one row. From a tab not in the list, as a pinned tab or a favorite, it SHALL go at the top of the list.

#### Scenario: A link with a target
- **WHEN** the user clicks a `target="_blank"` link in the third tab of five
- **THEN** the new tab is fourth in the list, directly below the third, and active

#### Scenario: Before the tabs opened in the background
- **WHEN** tab "Root" opened "A" in the background, and the user clicks a `target="_blank"` link to "B" in "Root"
- **THEN** the list reads "Root", "B", "A"

#### Scenario: Another link from the first tab
- **WHEN** "Root" is followed by "B", opened from it in the foreground, and "A", opened from it in the background, and the user Cmd-clicks a link in "Root"
- **THEN** the new tab follows "A"

#### Scenario: A link with a target from a pinned tab
- **WHEN** the user clicks a `target="_blank"` link in a pinned tab
- **THEN** the new tab is at the top of the tab list, and active

## MODIFIED Requirements

### Requirement: New tabs at the top
Every new tab SHALL be inserted at the top of the tab list, directly under the "New Tab" row, whether it comes from Cmd+T, the "New Tab" row, the command bar, or an extension or page that doesn't ask for a position, except a link opened in a new tab ("Links opened in the background", "Links opened in a new foreground tab"). Whether a new tab becomes active SHALL follow Chromium. Tabs that come back through session restore or Reopen Closed Tab SHALL return to their previous positions.

#### Scenario: Command bar tab
- **WHEN** the user opens a URL from the command bar with Cmd+T
- **THEN** the new tab is first in the list and active

### Requirement: An expanded Peek goes below its tab
A Peek expanded into a tab SHALL be inserted directly below its parent tab, an exception to new tabs going to the top of the list, as links opened in a new tab are. A Peek of a pinned tab or favorite SHALL be expanded into a Today tab at the top of the list.

#### Scenario: Expanded Peek
- **WHEN** the user expands a Peek open on the third tab of five
- **THEN** the new tab is fourth in the list, directly below the third, and active

#### Scenario: Expanded Peek of a pinned tab
- **WHEN** the user expands a Peek open on a pinned tab
- **THEN** the new tab is the first Today tab, active, and the pinned tab keeps its page
