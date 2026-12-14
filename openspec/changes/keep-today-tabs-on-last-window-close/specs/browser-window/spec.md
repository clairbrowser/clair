# Spec Delta

## ADDED Requirements

### Requirement: Reopening with no window open
With no window open that isn't incognito or guest, clicking the Dock icon, File › New Window (Cmd+N) and Restore Last Closed Tab (Cmd+Shift+T) SHALL open one window as a launch with restoring windows off does ("Windows restored at launch"): on the Space last shown, on its tab last active, with the tabs the last window kept (`spaces`, "Closing a window keeps its tabs") in their Spaces, and no new tab page but the one an empty Space shows.

#### Scenario: Dock icon
- **WHEN** the last window closes showing "Docs" in "Work", and the user clicks the Dock icon
- **THEN** one window opens showing "Work" on "Docs", with no new tab page and the command bar closed

#### Scenario: Cmd+N
- **WHEN** the last window closes showing "Docs" in "Work", and the user presses Cmd+N
- **THEN** one window opens showing "Work" on "Docs", and "Work" lists no new tab page

#### Scenario: The window showed a pinned tab
- **WHEN** the last window closes showing the pinned tab "Spec" in "Work", which also lists the Today tab "Docs", and the user reopens it
- **THEN** the window shows "Work" on "Docs", and "Spec" is listed, not open

#### Scenario: Nothing kept in the Space
- **WHEN** the last window closes showing "Work", whose only open pages were pinned tabs, and the user reopens it
- **THEN** the window shows "Work" on one new tab page with the command bar open

#### Scenario: Cmd+Shift+T
- **WHEN** the user closes the tab "Old", then the last window, which lists "Docs", and presses Cmd+Shift+T twice
- **THEN** the first press opens the window with "Docs" and without "Old", and the second brings "Old" back, and "Docs" is listed once

#### Scenario: An incognito window is still open
- **WHEN** the last regular window closes while an incognito window is open, and the user presses Cmd+N
- **THEN** a regular window opens with the Today tabs the closed window kept

### Requirement: A window opened for a page keeps the last window's tabs
With no window open that isn't incognito or guest, anything else that opens a window for a page, such as a link from another app, a History item or New Tab, SHALL show that page as it does today, and the tabs the last window kept SHALL come back in their Spaces behind it, without taking the window from that page and without a second window.

#### Scenario: A link from another app
- **WHEN** the last window, which listed "Docs" in "Home", is closed, and the user opens a link from another app that a link rule sends to "Work"
- **THEN** one window opens showing "Work" on the link's page, and "Home" lists "Docs"

#### Scenario: Restoring windows is on
- **WHEN** "When opening Clair, restore windows from previous session" is on, the last window is closed, and the user opens a link from another app
- **THEN** one window opens, not two

### Requirement: Tabs restored after a quit with no window open
When Clair quit with no window open that isn't incognito or guest, the next launch SHALL reopen the tabs the last window kept when it closed (`spaces`, "Closing a window keeps its tabs"): its Today tabs and Today splits, of every profile, and no pinned tab's or favorite's page. A later quit with a window open SHALL restore open pinned tabs and favorites as usual ("Tabs always restored at launch").

#### Scenario: Quit with no window open
- **WHEN** the user closes the last window, which listed the Today tab "Docs" and showed the open pinned tab "Spec", quits and relaunches
- **THEN** one window opens with "Docs" open, and "Spec" listed, not open

#### Scenario: Quit with no window open, tabs of two profiles
- **WHEN** the user closes the last window, which opened Today tabs in "Home" and in "Work", a Space of another profile, quits and relaunches
- **THEN** one window opens, and "Home" and "Work" list the Today tabs they had

#### Scenario: A later quit with a window open
- **WHEN** the user closes the last window, reopens it, opens the pinned tab "Spec", quits and relaunches
- **THEN** "Spec" is open again
