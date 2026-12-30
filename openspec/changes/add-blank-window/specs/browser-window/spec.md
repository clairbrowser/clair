# Spec Delta

## MODIFIED Requirements

### Requirement: Windows restored at launch
With "When opening Clair, restore windows from previous session" (`settings-window`) off, as by default, Clair SHALL launch with one window on the Space last shown, on its tab last active, else on the most recently active open favorite, else with no tab (`spaces`, "A window with no tab") and the command bar open. With it on, Clair SHALL reopen each window, showing the Space and the tab it showed. Either way the Spaces' tabs come back in them, and incognito and guest windows SHALL NOT come back.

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

#### Scenario: A blank window
- **WHEN** the user quits with a blank window open and relaunches
- **THEN** it comes back, or doesn't, as `blank-window`, "Blank windows after a relaunch", says, and its tabs are in no Space

### Requirement: Tabs always restored at launch
When Clair launches, it SHALL reopen the tabs that were open in regular windows when it quit: Today tabs, and pinned tabs and favorites whose pages were open (`pinned-tabs`). They SHALL come back until the user closes them or Clair closes them as idle (`tab-auto-close`), with no setting to start without them: `chrome://settings` SHALL NOT show Chromium's "On startup" section, and a startup choice an extension or a stored preference makes SHALL be ignored. Incognito tabs SHALL NOT come back.

#### Scenario: Quit and relaunch
- **WHEN** a user who never changed a setting quits Clair with several tabs open and launches it again
- **THEN** those tabs are open again

#### Scenario: No "On startup" section
- **WHEN** the user opens `chrome://settings`
- **THEN** it has no "On startup" section

#### Scenario: A startup choice made elsewhere
- **WHEN** Chromium's startup preference is stored as "Open the New Tab page", or an extension sets startup pages, and the user quits with tabs open and relaunches
- **THEN** those tabs are open again, and no startup page opens

#### Scenario: After a crash
- **WHEN** Clair crashes with tabs open and is launched again
- **THEN** the tabs reopen

#### Scenario: Open pins
- **WHEN** the user quits with a pinned tab and a favorite open, and relaunches
- **THEN** both are open again, and the pinned tabs and favorites that weren't open are listed, still not open

#### Scenario: Tabs idle past the chosen time
- **WHEN** "Automatically close unpinned tabs" is 24 hours, and the user quits with a Today tab last shown 20 hours earlier and relaunches 5 hours later
- **THEN** the tab is restored and then closes shortly after the launch, and the restored tabs that aren't idle for 24 hours, and the pinned tabs and favorites, stay open

#### Scenario: A blank window's tabs
- **WHEN** the setting to restore windows is off, and the user quits with tabs open in a blank window and relaunches
- **THEN** those tabs aren't open again (`blank-window`, "Blank windows after a relaunch")

### Requirement: Reopening with no window open
With no window open that isn't incognito, guest or blank, clicking the Dock icon, File › New Window (Cmd+N) and Restore Last Closed Tab (Cmd+Shift+T, but see `blank-window`) SHALL open one window as a launch with restoring windows off does ("Windows restored at launch"): on the Space last shown, on its tab last active, with the tabs the last window kept (`spaces`, "Closing a window keeps its tabs") in their Spaces, and with no tab when its Space has none to show.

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

#### Scenario: Something closed in a blank window since
- **WHEN** the user closes the last regular window, then a tab of an open blank window, and presses Cmd+Shift+T twice
- **THEN** the first press brings the tab back in the blank window, and the second opens the regular window (`blank-window`, "Restoring with no regular window open")

### Requirement: A window opened for a page keeps the last window's tabs
With no window open that isn't incognito, guest or blank, anything else that opens a window for a page, such as a link from another app, a History item or New Tab, SHALL show that page as it does today, and the tabs the last window kept SHALL come back in their Spaces behind it, without taking the window from that page and without a second window.

#### Scenario: A link from another app
- **WHEN** the last window, which listed "Docs" in "Home", is closed, and the user opens a link from another app that a link rule sends to "Work"
- **THEN** one window opens showing "Work" on the link's page, and "Home" lists "Docs"

#### Scenario: Restoring windows is on
- **WHEN** "When opening Clair, restore windows from previous session" is on, the last window is closed, and the user opens a link from another app
- **THEN** one window opens, not two

### Requirement: Tabs restored after a quit with no window open
When Clair quit with no window open that isn't incognito, guest or blank, the next launch SHALL reopen the tabs the last window kept when it closed (`spaces`, "Closing a window keeps its tabs"): its Today tabs and Today splits, of every profile, and no pinned tab's or favorite's page. A later quit with a window open SHALL restore open pinned tabs and favorites as usual ("Tabs always restored at launch").

#### Scenario: Quit with no window open
- **WHEN** the user closes the last window, which listed the Today tab "Docs" and showed the open pinned tab "Spec", quits and relaunches
- **THEN** one window opens with "Docs" open, and "Spec" listed, not open

#### Scenario: Quit with no window open, tabs of two profiles
- **WHEN** the user closes the last window, which opened Today tabs in "Home" and in "Work", a Space of another profile, quits and relaunches
- **THEN** one window opens, and "Home" and "Work" list the Today tabs they had

#### Scenario: A later quit with a window open
- **WHEN** the user closes the last window, reopens it, opens the pinned tab "Spec", quits and relaunches
- **THEN** "Spec" is open again
