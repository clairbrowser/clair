# pinned-tabs

## MODIFIED Requirements

### Requirement: Clear Today
While the pointer is over the sidebar and the Space has Today tabs, the divider SHALL show "↓ Clear" at its trailing end, with the tooltip "Clear unpinned tabs" and Shift+Cmd+K. It and Tabs › Clear Unpinned Tabs (Shift+Cmd+K, `tabs-menu`) SHALL close the Space's Today tabs, in every window, each with its leave-page confirmation, but the one Clear keeps ("What Clear keeps"), and SHALL leave pinned tabs and favorites as they are.

#### Scenario: Clearing
- **WHEN** "Work" has two pinned tabs and the Today tabs A, B and C, the window shows B, and the user clicks Clear
- **THEN** A and C close, B stays active, and the two pinned tabs stay

#### Scenario: Restoring
- **WHEN** the user then chooses Restore Last Closed Tab
- **THEN** the last Today tab closed comes back

#### Scenario: No Today tabs
- **WHEN** the Space has no Today tabs
- **THEN** there is no divider and no Clear button, and Tabs › Clear Unpinned Tabs is disabled

## ADDED Requirements

### Requirement: What Clear keeps
Clear SHALL keep the Today tab that the window it was used in shows, a split with its two tabs and a tab with its Peek each counting as one tab. When that tab is the Space's only Today tab, Clear SHALL close it as Close Tab does (`spaces`, "Closing the active tab"). While the window shows a pinned tab or a favorite, Clear SHALL close every Today tab.

#### Scenario: From a pinned tab
- **WHEN** "Work" has three Today tabs, the window shows a pinned tab, and the user clicks Clear
- **THEN** the three Today tabs close, and the pinned tab stays active

#### Scenario: The only Today tab
- **WHEN** the window shows `example.com`, the only Today tab of "Work", no pinned tab or favorite is open, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window shows a new tab page in "Work" with the command bar open

#### Scenario: The only Today tab is an unused new tab page
- **WHEN** the only tab the window could show is a clean new tab page, and the user presses Shift+Cmd+K
- **THEN** the window closes

#### Scenario: A tab another window shows
- **WHEN** windows A and B show "Work", A on the Today tab "Docs" and B on the Today tab "Mail", and the user clicks Clear in A
- **THEN** "Mail" closes and "Docs" stays

#### Scenario: A split
- **WHEN** the window shows a split of two Today tabs, the Space has a third, and the user clicks Clear
- **THEN** the third closes, and the split stays as it was

### Requirement: Clear in incognito windows
While the pointer is over the sidebar and the window lists a tab, an incognito window SHALL show "Clear" at the trailing end of its "Incognito" badge's row, as Arc does, with the divider's tooltip and shortcut. It and Tabs › Clear Unpinned Tabs SHALL clear that window's own tabs as in a regular window ("What Clear keeps"); clearing its only tab closes the window. A guest window SHALL have no Clear.

#### Scenario: Incognito
- **WHEN** an incognito window lists A and B, shows A, and the user clicks Clear
- **THEN** B closes and A stays active

#### Scenario: The incognito window's only tab
- **WHEN** an incognito window lists one tab and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window with it

#### Scenario: Guest
- **WHEN** a guest window lists two tabs and the pointer is over its sidebar
- **THEN** it shows no Clear, and Tabs › Clear Unpinned Tabs is disabled
