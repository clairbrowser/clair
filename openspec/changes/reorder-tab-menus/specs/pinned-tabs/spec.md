# Spec Delta

## MODIFIED Requirements

### Requirement: Closing a pinned tab keeps it pinned
On the selected pinned tab, the one the window shows, hovering its row SHALL show a − button with the tooltip "Close and Keep Pinned" and Cmd+W, as in Arc. The button and Cmd+W SHALL close its page and keep the row where it is. The window SHALL then show the next tab as `spaces` defines. A pinned tab's menu SHALL offer no Close Tab.

#### Scenario: Close and Keep Pinned
- **WHEN** the user selects the pinned tab "Mail" from the Today tab "News", and presses Cmd+W
- **THEN** "Mail" keeps its row, its page is closed, and "News" is active

#### Scenario: Selecting it again
- **WHEN** the user then clicks "Mail"
- **THEN** its pinned URL loads again

#### Scenario: Closing one that isn't selected
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user hovers the row of "Docs"
- **THEN** the row shows ×, "Remove Pin", and no −

#### Scenario: From its menu
- **WHEN** the user right-clicks the open pinned tab "Docs", which isn't shown
- **THEN** the menu offers no Close Tab, and ends with Remove Pin

### Requirement: Removing a pin
On a pinned tab that isn't selected, whether its page is open or not, hovering its row SHALL show an × button with the tooltip "Remove Pin", as in Arc, which removes the pinned tab and closes its page if open. Remove Pin in the menu of any pinned tab, selected or not, SHALL do the same. Restore Last Closed Tab SHALL bring a removed pinned tab back pinned, at its place, in its folder if it was in one that still exists, and otherwise at the end of the pinned section.

#### Scenario: × on a pinned tab
- **WHEN** the user clicks × on the pinned tab "Docs", whose page isn't open
- **THEN** "Docs" leaves the pinned section, and the window keeps its tab

#### Scenario: × on one whose page is open
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user clicks × on "Docs"
- **THEN** "Docs" leaves the pinned section, its page closes, and the window keeps "News"

#### Scenario: Remove Pin in the menu of the selected one
- **WHEN** the window shows the pinned tab "Mail" and the user chooses Remove Pin in its menu
- **THEN** "Mail" leaves the pinned section and doesn't join Today, its page closes, and the window shows the next tab as `spaces` defines

#### Scenario: After closing the selected one
- **WHEN** the user clicks − on the selected pinned tab "Mail" and leaves the pointer on its row
- **THEN** the row of "Mail" stays and shows ×, and a click on that removes the pin

#### Scenario: Bringing it back
- **WHEN** the user removed "Docs", second of three pinned tabs, and chooses Restore Last Closed Tab
- **THEN** "Docs" is pinned second again, with its pinned URL

#### Scenario: Bringing it back into its folder
- **WHEN** the user removed "Spec", first in the folder "Work", and chooses Restore Last Closed Tab
- **THEN** "Spec" is first in "Work" again

### Requirement: Pinned tab menu
A pinned tab's context menu SHALL offer, with a divider between each group: Copy Link; Rename…, Mute or Unmute, and Edit Pinned Page ›; Split with Tab › (`split-view`), Duplicate and Move to › (`spaces`); Remove Pin. It SHALL offer no Unpin Tab, which Cmd+D and the Tabs menu keep, and no Close Tab. Copy Link SHALL copy the page's current URL, or the pinned URL while the page is closed. Duplicate SHALL open the same URL as a new Today tab at the top.

#### Scenario: Copy Link on a closed pinned tab
- **WHEN** the pinned tab "Mail" has no open page and the user chooses Copy Link
- **THEN** its pinned URL is copied

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the pinned tab "Docs"
- **THEN** a new Today tab at the top of the list shows the same URL, and "Docs" stays pinned

#### Scenario: Split with Tab
- **WHEN** the user right-clicks the pinned tab "Mail" and chooses Split with Tab › "News"
- **THEN** the window shows a split of a copy of "Mail" and "News", "News" focused, as a split row where "News" was in Today, and "Mail" stays pinned with its page, not selected

#### Scenario: The menu's items
- **WHEN** the user right-clicks the pinned tab "Mail", whose page is open
- **THEN** the menu offers Copy Link, a divider, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, Move to, a divider and Remove Pin

#### Scenario: The menu's last items
- **WHEN** the user right-clicks a pinned tab, whether or not its page is open
- **THEN** the menu ends with Remove Pin, after a divider

#### Scenario: A closed pinned tab
- **WHEN** the user right-clicks a pinned tab whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

### Requirement: No pins in private windows
Incognito and guest windows SHALL show no pinned section or favorites, and SHALL disable Pin Tab, New Folder…, the Tabs menu's Move to › and Collapse Pinned Tabs. Their tabs' menus SHALL offer neither Pin Tab nor Move to ›.

#### Scenario: Incognito
- **WHEN** the user opens an incognito window and presses Cmd+D
- **THEN** nothing is pinned, and the sidebar has no pinned section or favorites
