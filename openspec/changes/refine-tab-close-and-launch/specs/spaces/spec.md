## MODIFIED Requirements

### Requirement: Tab chosen after a close
When the user closes the active tab, the window SHALL show the tab it was selected from, if the Space still lists it; else the row above; else the row below, among every row the sidebar lists, one another window shows included. With no tab to show, the window SHALL stay on the Space, on a new tab page with the command bar, never on another Space's tab. Closing a clean new tab page, unpinned and with no history, that is the only tab the window could show SHALL close the window.

#### Scenario: Back to where the user came from
- **WHEN** the rows are E, D, C, B, A, and the user selects A, then C, then closes C
- **THEN** A is active

#### Scenario: The row above
- **WHEN** a close has just made E active in the rows F, E, B, and the user closes E
- **THEN** F, the row above, is active

#### Scenario: The top row
- **WHEN** the top row is active, wasn't selected from another tab, and the user closes it
- **THEN** the row below is active

#### Scenario: The Space's last tab
- **WHEN** the user closes the only tab of "Work" while "Home" has tabs and no favorite's page is open
- **THEN** the window keeps showing "Work", on one new tab page, first in its list, with the command bar open, and no tab of "Home" is shown or moved

#### Scenario: Closing an empty Space's new tab page
- **WHEN** the only tab of "Work" is a clean new tab page, no favorite's page is open, "Home" has tabs, and the user closes it
- **THEN** the window closes

#### Scenario: A tab that went back to its new tab page
- **WHEN** the only tab of "Work" opened `example.com` from its new tab page, the user goes back to the new tab page and closes the tab
- **THEN** the window keeps showing "Work", on a fresh new tab page with the command bar open

#### Scenario: A new tab page that is loading another page
- **WHEN** the only tab of "Work" is a new tab page, the user enters `example.com` in the command bar and closes the tab before the page has loaded
- **THEN** the window keeps showing "Work", on a fresh new tab page

#### Scenario: Staying on a page that asks
- **WHEN** the user closes the active tab, its page asks whether to leave, and the user cancels
- **THEN** the tab stays active, no new tab page opens, and closing it again still returns to the tab the user selected it from

#### Scenario: Leaving a page that asks
- **WHEN** the rows are B, P, A, the user selects A, then P, closes P, and confirms leaving its page
- **THEN** A is active, and the window shows the same Space

#### Scenario: The row above lives in another window
- **WHEN** the user closes the active tab, and the row above it was opened in another window and isn't showing there
- **THEN** this window shows the row above

#### Scenario: The next tab is showing in another window
- **WHEN** the user closes the active tab, and the row above it is showing in another window
- **THEN** this window shows the row above, and the other window shows its still

### Requirement: The next tab among pinned tabs and favorites
For the tab chosen after a close, a favorite the user came from SHALL count as the tab it was selected from, and pinned tabs whose page isn't open SHALL be passed over as rows. With no other open row, the window SHALL show the profile's most recently active open favorite, and closing a favorite SHALL show the Space's first open row, else another open favorite. A close SHALL NOT open a page that isn't open. With no tab to show, the window SHALL show a new tab page in the Space.

#### Scenario: A closed pinned tab above
- **WHEN** the rows are the pinned tab M, whose page isn't open, then the Today tabs T and U, U wasn't selected from another tab, and the user closes T
- **THEN** U is active, and M stays closed

#### Scenario: Back to a favorite
- **WHEN** the user selects the Today tab T from the open favorite "Mail", then closes T
- **THEN** "Mail" shows

#### Scenario: The last Today tab with an open pinned tab
- **WHEN** the rows are the open pinned tab P, the pinned tab M, whose page isn't open, and the Today tab T, and the user closes T
- **THEN** P is active, and M stays closed

#### Scenario: The Space's only open tab is a pinned tab
- **WHEN** the pinned tab "Mail" is the Space's only open tab, the Space has no Today tabs, no favorite's page is open, and the user chooses Close and Keep Pinned
- **THEN** the window stays on the Space, on a new tab page with the command bar, and "Mail" keeps its row

#### Scenario: Only pinned tabs that aren't open
- **WHEN** the Space's only open tab is the Today tab T, its pinned tabs' pages aren't open, no favorite's page is open, and the user closes T
- **THEN** the window stays on the Space, on one new tab page, first in its list, and no pinned tab's page opens

#### Scenario: The Space's last tab with an open favorite
- **WHEN** the favorite "Mail" is open, the Space's only tab T wasn't selected from another tab, and the user closes T
- **THEN** "Mail" shows, and no new tab page opens

#### Scenario: A favorite with another favorite open
- **WHEN** the favorites "Mail" and "Calendar" are open, the Space has no open row, and the user closes "Mail"
- **THEN** "Calendar" shows, and no new tab page opens

#### Scenario: The last open favorite
- **WHEN** the favorite "Mail" is the only open tab the window could show, and the user closes it
- **THEN** the window stays on the Space, on a new tab page with the command bar

#### Scenario: A new tab page with an open favorite
- **WHEN** the only tab of "Work" is a clean new tab page, the favorite "Mail" is open, and the user closes the new tab page
- **THEN** "Mail" shows, and the window stays open

#### Scenario: A pinned tab on the new tab page
- **WHEN** the Space's only open tab is a pinned tab showing the new tab page, no favorite's page is open, and the user closes it
- **THEN** the window stays on the Space, on a fresh new tab page with the command bar

## ADDED Requirements

### Requirement: A tab closed by its page or an extension
When a page closes its own tab, as with `window.close()`, or an extension closes it, and the window shows that tab, the window SHALL first show the tab a close by the user would: a row of the same Space, an open favorite, or else a new tab page in the Space. Such a close SHALL NOT change the window's Space and SHALL NOT close the window. A page that asks before leaving SHALL keep its tab active until the user answers.

#### Scenario: A page closes its tab
- **WHEN** "Work" lists T above U, "Home" has tabs, T is active and wasn't selected from another tab, and T's page calls `window.close()`
- **THEN** U is active and the window still shows "Work"

#### Scenario: A page closes the Space's last tab
- **WHEN** T is the only tab of "Work", "Home" has tabs, no favorite's page is open, and T's page calls `window.close()`
- **THEN** the window keeps showing "Work", on one new tab page, and no tab of "Home" is shown

#### Scenario: An extension closes the Space's new tab page
- **WHEN** the only tab of "Work" is a clean new tab page, "Home" has tabs, and an extension removes that tab
- **THEN** the window stays open on "Work", on one new tab page

#### Scenario: A page that asks before leaving
- **WHEN** the active tab's page asks before leaving, an extension removes the tab, and the user chooses to stay
- **THEN** the tab stays active, and no new tab page opens

#### Scenario: A pane of the shown split
- **WHEN** the window shows a split of T and U, and T's page calls `window.close()`
- **THEN** U shows by itself, in the same Space
