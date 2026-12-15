## MODIFIED Requirements

### Requirement: Closing a pinned tab keeps it pinned
On a pinned tab whose page is open, selected or not, hovering its row SHALL show a − button with the tooltip "Close and Keep Pinned", and with Cmd+W on the selected one only. The button, Close Tab in its menu and, on the selected one, Cmd+W SHALL close its page and keep the row where it is. The window SHALL then show the next tab as `spaces` defines if the tab was selected, and otherwise keep its tab.

#### Scenario: Close and Keep Pinned
- **WHEN** the user selects the pinned tab "Mail" from the Today tab "News", and presses Cmd+W
- **THEN** "Mail" keeps its row, its page is closed, and "News" is active

#### Scenario: Selecting it again
- **WHEN** the user then clicks "Mail"
- **THEN** its pinned URL loads again

#### Scenario: Closing one that isn't selected
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user hovers the row of "Docs" and clicks its −
- **THEN** the page of "Docs" closes, its row stays in place and shows × under the pointer, and the window keeps "News"

#### Scenario: From its menu
- **WHEN** the user right-clicks the open pinned tab "Docs", which isn't shown, and chooses Close Tab
- **THEN** its page closes, its row stays, and the window keeps its tab

### Requirement: Removing a pin
On a pinned tab whose page isn't open, hovering its row SHALL show an × button with the tooltip "Remove Pin", which removes the pinned tab. Restore Last Closed Tab SHALL bring a removed pinned tab back pinned, at its place, in its folder if it was in one that still exists, and otherwise at the end of the pinned section.

#### Scenario: × on a pinned tab
- **WHEN** the user clicks × on the pinned tab "Docs", whose page isn't open
- **THEN** "Docs" leaves the pinned section, and the window keeps its tab

#### Scenario: Bringing it back
- **WHEN** the user removed "Docs", second of three pinned tabs, and chooses Restore Last Closed Tab
- **THEN** "Docs" is pinned second again, with its pinned URL

#### Scenario: Bringing it back into its folder
- **WHEN** the user removed "Spec", first in the folder "Work", and chooses Restore Last Closed Tab
- **THEN** "Spec" is first in "Work" again
