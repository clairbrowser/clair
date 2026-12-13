## ADDED Requirements

### Requirement: Naming a split
Rename… in a split row's menu SHALL name the split as a whole, as in Arc, whichever chip was right-clicked, and SHALL NOT rename its tabs. The row SHALL turn into the named split's row, its title a field as "Renaming a row in place" (`tab-names`) describes, holding the split's name, or "2 Tabs" while it has none, selected, with the placeholder "Title". Keeping "2 Tabs" unchanged SHALL leave the split without a name. Double-clicking a split's row SHALL NOT rename it, as in Arc.

#### Scenario: Naming a split
- **WHEN** the user right-clicks the "Docs" chip of a Today split of "News" and "Docs", chooses Rename…, types "Reading" and presses Return
- **THEN** the split's row reads "Reading", with no chips, and the tabs are still "News" and "Docs"

#### Scenario: Keeping the suggested name
- **WHEN** the user chooses Rename… on an unnamed split and presses Return without typing
- **THEN** the row shows its chips again, and the split has no name

### Requirement: Clearing a split's name
Keeping an empty name SHALL remove the split's name, and its row SHALL show its chips again.

#### Scenario: Clearing the name
- **WHEN** the user chooses Rename… on the split named "Reading", deletes the whole name and presses Return
- **THEN** the row shows a "News" chip and a "Docs" chip again

### Requirement: The named split's row
A named split SHALL show, in Today and in the pinned section, as one row in place of its chips: a badge with the number of its tabs where a tab's favicon is, and its name, as in Arc. Its tooltip SHALL show the name alone. Hovering a named Today split SHALL show one ×, "Close Split View", which closes both its tabs, as middle-clicking it does; a pinned one SHALL show the − or × of "The pinned split row". Its menu SHALL be the focused pane's, or else the leading pane's.

#### Scenario: A named split
- **WHEN** a Space's Today tabs are "Mail" and a split of "News" and "Docs" named "Reading"
- **THEN** the sidebar lists "Mail" and one row with a badge reading "2" and "Reading"

#### Scenario: Closing it
- **WHEN** the user hovers that row and clicks its ×
- **THEN** "News" and "Docs" both close

### Requirement: A split's name lasts
A split's name SHALL last through pinning, unpinning, Pin to Favorites, Move to Space, showing it in another window and relaunches that restore the split. Separate Tabs SHALL drop it.

#### Scenario: Pinning a named split
- **WHEN** the user drags the split named "Reading" into the pinned section
- **THEN** the pinned section shows one row reading "Reading" with its badge

#### Scenario: Relaunch
- **WHEN** the user quits with a Today split named "Reading" and relaunches with tabs restored
- **THEN** the split's row reads "Reading"

#### Scenario: Separating
- **WHEN** the user chooses Separate Tabs on the split named "Reading" and makes a split of the same two tabs again
- **THEN** the new split has no name

## MODIFIED Requirements

### Requirement: The split row's menu
Right-clicking a split row SHALL open the menu of its kind for the tab whose chip is under the pointer (Today tab menu, `pinned-tabs`, `favorites`), without Back to Pinned URL or Edit Pinned Page ›, and with Separate Tabs in place of Split with Tab ›. Pin Tab, Pin to Favorites, Unpin Tab, Remove Favorite and Move to Space SHALL act on the whole split, and Rename… SHALL name the split (see "Naming a split").

#### Scenario: A Today split's menu
- **WHEN** the user right-clicks the "Docs" chip of a Today split
- **THEN** the menu offers the Today tab menu's items for "Docs", with Separate Tabs where Split with Tab would be

#### Scenario: Copy Link
- **WHEN** the user chooses Copy Link from that menu
- **THEN** the URL of "Docs" is copied

#### Scenario: Rename…
- **WHEN** the user chooses Rename… from that menu
- **THEN** the split's row turns into a field naming the split, and "Docs" keeps its title
