# Spec Delta

## MODIFIED Requirements

### Requirement: What Clear keeps
Clear SHALL keep the Today tab that the window it was used in shows, a split with its two tabs and a tab with its Peek each counting as one tab. When that tab is the Space's only Today tab, Clear SHALL close it as Close Tab does (`spaces`, "Closing the active tab"). While the window shows a pinned tab or a favorite, Clear SHALL close every Today tab.

#### Scenario: From a pinned tab
- **WHEN** "Work" has three Today tabs, the window shows a pinned tab, and the user clicks Clear
- **THEN** the three Today tabs close, and the pinned tab stays active

#### Scenario: The only Today tab
- **WHEN** the window shows `example.com`, the only Today tab of "Work", no pinned tab or favorite is open, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window shows "Work" with no tab and the command bar open

#### Scenario: The only Today tab is an unused new tab page
- **WHEN** the only tab the window could show is on its new tab page, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window stays open with no tab

#### Scenario: A tab another window shows
- **WHEN** windows A and B show "Work", A on the Today tab "Docs" and B on the Today tab "Mail", and the user clicks Clear in A
- **THEN** "Mail" closes and "Docs" stays

#### Scenario: A split
- **WHEN** the window shows a split of two Today tabs, the Space has a third, and the user clicks Clear
- **THEN** the third closes, and the split stays as it was
