# tab-switcher Specification Delta

## ADDED Requirements

### Requirement: Tabs opened in the background
A new tab that opens in the window in the background, as from a Cmd-clicked link or an extension, SHALL join the window's recent tabs right after the shown tab, so that the newest is second. A tab restored at launch, imported, or opened in another window SHALL join them only when the window shows it.

#### Scenario: Two links
- **WHEN** the window shows "Mail" and then "Docs", and the user Cmd-clicks a link to "News" and then one to "Recipes"
- **THEN** its recent tabs are "Docs", "Recipes", "News" and "Mail", in that order

#### Scenario: Opened in another window
- **WHEN** a link opens "News" in the background in another window
- **THEN** this window's recent tabs don't change

#### Scenario: Restored at launch
- **WHEN** Clair relaunches with "Docs" shown and "Mail" and "News" restored behind it
- **THEN** the window's only recent tab is "Docs"

## MODIFIED Requirements

### Requirement: Choosing a tab
Releasing Ctrl SHALL close the switcher and show the selected tab, as clicking its row or tile does, and a tab of another Space of the same profile SHALL first switch the window to that Space. A quick Ctrl+Tab, released at once, SHALL therefore show the previous tab, or the newest one opened in the background since the window showed its tab. Selecting the first card and releasing Ctrl SHALL leave the window as it is.

#### Scenario: Releasing Ctrl
- **WHEN** the switcher has "MDN" selected and the user releases Ctrl
- **THEN** the switcher closes and the window shows "MDN"

#### Scenario: A quick Ctrl+Tab
- **WHEN** the window shows "Docs", which it showed after "Mail", and the user presses and releases Ctrl+Tab
- **THEN** the window shows "Mail"

#### Scenario: A quick Ctrl+Tab after opening a link in the background
- **WHEN** the window shows "Docs", which it showed after "Mail", and the user Cmd-clicks a link to "News" and then presses and releases Ctrl+Tab
- **THEN** the window shows "News"

#### Scenario: Another Space
- **WHEN** the window shows "Work", the switcher has "Recipes" of "Home" selected, and the user releases Ctrl
- **THEN** the window shows "Home" with "Recipes" active
