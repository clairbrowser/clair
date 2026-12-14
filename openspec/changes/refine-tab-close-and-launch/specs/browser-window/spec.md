## MODIFIED Requirements

### Requirement: Windows restored at launch
With "When opening Clair, restore windows from previous session" (`settings-window`) off, as by default and in Arc, Clair SHALL launch with one window on the Space last shown, on its tab last active, else on the most recently active open favorite, else on a new tab page with the command bar open. With it on, Clair SHALL reopen each window, showing the Space and the tab it showed. Either way the tabs come back in their Spaces, and incognito and guest windows SHALL NOT come back.

#### Scenario: Off, two windows
- **WHEN** the setting is off, and the user quits with one window showing "Work" and, last active, another showing "Travel", and relaunches
- **THEN** one window opens, showing "Travel" on the tab last active in it, with no new tab page and the command bar closed, and "Work" and "Travel" list the tabs they had

#### Scenario: Off, an empty Space
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while no favorite's page is open, and relaunches
- **THEN** one window opens, showing "Travel" on one new tab page with the command bar open

#### Scenario: Off, an empty Space with an open favorite
- **WHEN** the setting is off, and the user quits with the window showing "Travel", which has no open tab, while the favorite "Mail" is open, and relaunches
- **THEN** one window opens, showing "Travel" on "Mail", with no new tab page and the command bar closed

#### Scenario: Off, the last Space another profile's
- **WHEN** the setting is off, and the user quits with the window showing "Work", a Space of a profile other than the one Clair starts with, on a tab "Docs", and relaunches
- **THEN** one window opens, showing "Work" on "Docs", with no new tab page and the command bar closed, even when that profile's tabs come back after the window has shown; once the user has typed in the command bar or left its new tab page, the window stays where the user is

#### Scenario: On, two windows
- **WHEN** the setting is on, and the user quits with one window showing the tab "Docs" in "Work" and another showing "Maps" in "Travel", and relaunches
- **THEN** two windows open, one showing "Docs" in "Work" and the other "Maps" in "Travel"

#### Scenario: Never changed
- **WHEN** a user who never changed the setting quits with three windows open and relaunches
- **THEN** one window opens

### Requirement: New tab pages aren't restored
A tab showing the new tab page when Clair quits SHALL NOT come back at the next launch, so a launch adds no new tab page but the one it may open itself. A restored window that showed one SHALL show its Space on the Space's most recently active restored tab; or, without one, on the profile's most recently active open favorite; or, with neither, on a new tab page with the command bar open. A window that held nothing else SHALL NOT come back.

#### Scenario: Two launches
- **WHEN** restoring windows is off, and the user launches Clair with no tabs, quits without using the new tab page it opened, and launches again
- **THEN** the Space lists one new tab page, not two

#### Scenario: New tab pages left around
- **WHEN** the user quits with the tabs "Docs" and "Maps" and two new tab pages in "Work", and relaunches
- **THEN** "Work" lists "Docs" and "Maps", and no new tab page from before

#### Scenario: A restored window on a new tab page
- **WHEN** restoring windows is on, and the user quits with a window showing a new tab page in "Work", which also lists "Docs", and relaunches
- **THEN** the window comes back showing "Work" on "Docs", and "Work" lists "Docs" and no new tab page

#### Scenario: A restored window on a new tab page in a Space with no other tab
- **WHEN** restoring windows is on, and the user quits with a window showing a new tab page in "Work", whose only other tabs are in "Home", while no favorite's page is open, and relaunches
- **THEN** the window comes back showing "Work" on one new tab page with the command bar open, and "Home" lists the tabs it had
