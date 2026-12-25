# Spec Delta

## MODIFIED Requirements

### Requirement: Windows restored at launch
With "When opening Clair, restore windows from previous session" (`settings-window`) off, as by default and in Arc, Clair SHALL launch with one window on the Space last shown, on its tab last active, else on the most recently active open favorite, else with no tab (`spaces`, "A window with no tab") and the command bar open. With it on, Clair SHALL reopen each window, showing the Space and the tab it showed. Either way the tabs come back in their Spaces, and incognito and guest windows SHALL NOT come back.

#### Scenario: Off, two windows
- **WHEN** the setting is off, and the user quits with one window showing "Work" and, last active, another showing "Travel", and relaunches
- **THEN** one window opens, showing "Travel" on the tab last active in it, with the command bar closed, and "Work" and "Travel" list the tabs they had and no other

#### Scenario: Off, an empty Space
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while no favorite's page is open, and relaunches
- **THEN** one window opens, showing "Travel" with no tab and the command bar open

#### Scenario: Off, an empty Space with an open favorite
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while the favorite "Mail" is open, and relaunches
- **THEN** one window opens, showing "Travel" on "Mail", with the command bar closed

#### Scenario: Off, the last Space another profile's
- **WHEN** the setting is off, and the user quits with the window showing "Work", a Space of a profile other than the one Clair starts with, on a tab "Docs", and relaunches
- **THEN** one window opens, showing "Work" on "Docs", with the command bar closed, even when that profile's tabs come back after the window has shown; once the user has typed in the command bar or shown a tab, the window stays where the user is

#### Scenario: On, two windows
- **WHEN** the setting is on, and the user quits with one window showing the tab "Docs" in "Work" and another showing "Maps" in "Travel", and relaunches
- **THEN** two windows open, one showing "Docs" in "Work" and the other "Maps" in "Travel"

#### Scenario: Never changed
- **WHEN** a user who never changed the setting quits with three windows open and relaunches
- **THEN** one window opens

### Requirement: A launch that opens a page
A launch that opens a page, such as a link from another app while Clair isn't running, SHALL show that page in its Space, as Arc does, in place of the tab the window showed or of no tab, whether windows are restored or not. The command bar SHALL stay closed.

#### Scenario: Off, launched by a link
- **WHEN** the setting is off, Clair isn't running, and the user opens a link from another app
- **THEN** Clair launches showing that page, with the command bar closed, and its Space lists no other new tab

#### Scenario: On, launched by a link
- **WHEN** the setting is on, and the user quits with a window showing the tab "Docs", then opens a link from another app
- **THEN** Clair launches showing that page, with "Docs" still listed

### Requirement: New tab pages aren't restored
A tab showing the new tab page when Clair quits SHALL NOT come back at the next launch, and a launch SHALL add no tab of its own. A restored window that showed one, or showed no tab, SHALL show its Space on the Space's most recently active restored tab; or, without one, on the profile's most recently active open favorite; or, with neither, with no tab and the command bar open. A window that held nothing else SHALL NOT come back.

#### Scenario: Two launches
- **WHEN** restoring windows is off, and the user launches Clair with no tabs, quits without opening a page, and launches again
- **THEN** the window shows no tab, and the Space lists none

#### Scenario: New tab pages left around
- **WHEN** the user quits with the tabs "Docs" and "Maps" in "Work" and a third tab that went back to its new tab page, and relaunches
- **THEN** "Work" lists "Docs" and "Maps" and no third tab

#### Scenario: A restored window on a new tab page
- **WHEN** restoring windows is on, and the user quits with a window showing a tab that went back to its new tab page in "Work", which also lists "Docs", and relaunches
- **THEN** the window comes back showing "Work" on "Docs", and "Work" lists "Docs" and no other tab

#### Scenario: A restored window on a new tab page in a Space with no other tab
- **WHEN** restoring windows is on, and the user quits with a window showing a tab that went back to its new tab page in "Work", whose only other tabs are in "Home", while no favorite's page is open, and relaunches
- **THEN** the window comes back showing "Work" with no tab and the command bar open, and "Home" lists the tabs it had

### Requirement: Reopening with no window open
With no window open that isn't incognito or guest, clicking the Dock icon, File › New Window (Cmd+N) and Restore Last Closed Tab (Cmd+Shift+T) SHALL open one window as a launch with restoring windows off does ("Windows restored at launch"): on the Space last shown, on its tab last active, with the tabs the last window kept (`spaces`, "Closing a window keeps its tabs") in their Spaces, and with no tab when its Space has none to show.

#### Scenario: Dock icon
- **WHEN** the last window closes showing "Docs" in "Work", and the user clicks the Dock icon
- **THEN** one window opens showing "Work" on "Docs", with the command bar closed

#### Scenario: Cmd+N
- **WHEN** the last window closes showing "Docs" in "Work", and the user presses Cmd+N
- **THEN** one window opens showing "Work" on "Docs", and "Work" lists no other tab

#### Scenario: The window showed a pinned tab
- **WHEN** the last window closes showing the pinned tab "Spec" in "Work", which also lists the Today tab "Docs", and the user reopens it
- **THEN** the window shows "Work" on "Docs", and "Spec" is listed, not open

#### Scenario: Nothing kept in the Space
- **WHEN** the last window closes showing "Work", whose only open pages were pinned tabs, and the user reopens it
- **THEN** the window shows "Work" with no tab and the command bar open

#### Scenario: Cmd+Shift+T
- **WHEN** the user closes the tab "Old", then the last window, which lists "Docs", and presses Cmd+Shift+T twice
- **THEN** the first press opens the window with "Docs" and without "Old", and the second brings "Old" back, and "Docs" is listed once

#### Scenario: An incognito window is still open
- **WHEN** the last regular window closes while an incognito window is open, and the user presses Cmd+N
- **THEN** a regular window opens with the Today tabs the closed window kept
