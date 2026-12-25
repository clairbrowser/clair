# Spec Delta

## MODIFIED Requirements

### Requirement: What Clear keeps
Clear SHALL keep the Today tab that the window it was used in shows, a split with its two tabs and a tab with its Peek each counting as one tab. When that tab is the Space's only Today tab, Clear SHALL close it as Close Tab does (`spaces`, "Closing the active tab"). While the window shows a pinned tab or a favorite, or shows none of the tabs its Space lists (`spaces`, "A window with no tab"), it has no Today tab to keep, and Clear SHALL close every Today tab the Space lists.

#### Scenario: From a pinned tab
- **WHEN** "Work" has three Today tabs, the window shows a pinned tab, and the user clicks Clear
- **THEN** the three Today tabs close, and the pinned tab stays active

#### Scenario: The only Today tab
- **WHEN** the window shows `example.com`, the only Today tab of "Work", no pinned tab or favorite is open, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window shows "Work" with no tab and the command bar open

#### Scenario: The only Today tab is an unused new tab page
- **WHEN** the only tab the window could show is on its new tab page, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window stays open with no tab

#### Scenario: From a window showing none of the Space's tabs
- **WHEN** "Work" lists three Today tabs, a new window shows "Work" without showing any of them, and the user clicks Clear in it
- **THEN** the three Today tabs close, and the new window still shows no tab

#### Scenario: A tab another window shows
- **WHEN** windows A and B show "Work", A on the Today tab "Docs" and B on the Today tab "Mail", and the user clicks Clear in A
- **THEN** "Mail" closes and "Docs" stays

#### Scenario: A split
- **WHEN** the window shows a split of two Today tabs, the Space has a third, and the user clicks Clear
- **THEN** the third closes, and the split stays as it was

### Requirement: Clear in incognito windows
While the pointer is over the sidebar and the window lists a tab, an incognito window SHALL show "Clear" at the trailing end of its "Incognito" badge's row, as Arc does, with the divider's tooltip and shortcut. It and Tabs › Clear Unpinned Tabs SHALL clear that window's own tabs as in a regular window ("What Clear keeps"); clearing its only tab leaves the window with no tab (`spaces`, "A window with no tab"). A guest window SHALL have no Clear.

#### Scenario: Incognito
- **WHEN** an incognito window lists A and B, shows A, and the user clicks Clear
- **THEN** B closes and A stays active

#### Scenario: The incognito window's only tab
- **WHEN** an incognito window lists one tab and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window stays open with no tab

#### Scenario: Guest
- **WHEN** a guest window lists two tabs and the pointer is over its sidebar
- **THEN** it shows no Clear, and Tabs › Clear Unpinned Tabs is disabled
