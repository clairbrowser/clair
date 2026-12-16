# Spec Delta

## MODIFIED Requirements

### Requirement: Closing a pinned tab keeps it pinned
On the selected pinned tab, the one the window shows, hovering its row SHALL show a − button with the tooltip "Close and Keep Pinned" and Cmd+W, as in Arc. The button, Cmd+W and, on any pinned tab whose page is open, Close Tab in its menu SHALL close its page and keep the row where it is. The window SHALL then show the next tab as `spaces` defines if the tab was selected, and otherwise keep its tab.

#### Scenario: Close and Keep Pinned
- **WHEN** the user selects the pinned tab "Mail" from the Today tab "News", and presses Cmd+W
- **THEN** "Mail" keeps its row, its page is closed, and "News" is active

#### Scenario: Selecting it again
- **WHEN** the user then clicks "Mail"
- **THEN** its pinned URL loads again

#### Scenario: Closing one that isn't selected
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user hovers the row of "Docs"
- **THEN** the row shows ×, "Remove Pin", and no −; Close Tab in its menu closes its page and keeps the row

#### Scenario: From its menu
- **WHEN** the user right-clicks the open pinned tab "Docs", which isn't shown, and chooses Close Tab
- **THEN** its page closes, its row stays, and the window keeps its tab

### Requirement: Removing a pin
On a pinned tab that isn't selected, whether its page is open or not, hovering its row SHALL show an × button with the tooltip "Remove Pin", as in Arc, which removes the pinned tab and closes its page if open. Restore Last Closed Tab SHALL bring a removed pinned tab back pinned, at its place, in its folder if it was in one that still exists, and otherwise at the end of the pinned section.

#### Scenario: × on a pinned tab
- **WHEN** the user clicks × on the pinned tab "Docs", whose page isn't open
- **THEN** "Docs" leaves the pinned section, and the window keeps its tab

#### Scenario: × on one whose page is open
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user clicks × on "Docs"
- **THEN** "Docs" leaves the pinned section, its page closes, and the window keeps "News"

#### Scenario: After closing the selected one
- **WHEN** the user clicks − on the selected pinned tab "Mail" and leaves the pointer on its row
- **THEN** the row of "Mail" stays and shows ×, and a click on that removes the pin

#### Scenario: Bringing it back
- **WHEN** the user removed "Docs", second of three pinned tabs, and chooses Restore Last Closed Tab
- **THEN** "Docs" is pinned second again, with its pinned URL

#### Scenario: Bringing it back into its folder
- **WHEN** the user removed "Spec", first in the folder "Work", and chooses Restore Last Closed Tab
- **THEN** "Spec" is first in "Work" again
