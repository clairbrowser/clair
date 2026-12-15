# Spec Delta

## MODIFIED Requirements

### Requirement: Closing a window keeps its tabs
Closing a window while another window that isn't incognito or guest is open SHALL keep its tabs, which stay listed in their Spaces in the remaining windows. Closing the last such window SHALL close its pages, each with its usual leave-page confirmation, and keep its Today tabs and Today splits for the window that opens next (`browser-window`, "Reopening with no window open"). Pinned tabs and favorites whose pages were open SHALL come back not open, as in Arc.

#### Scenario: Another window is open
- **WHEN** two windows are open and the user closes the one showing the tab "Docs"
- **THEN** "Docs" is still listed in the other window, and selecting it shows the page without reloading it

#### Scenario: The last window
- **WHEN** one window is open, with the Today tabs "Docs" and "Maps" in "Work", and the user closes it and clicks Clair's Dock icon
- **THEN** a window opens showing "Work", which lists "Docs" and "Maps" in the order they had

#### Scenario: Open pinned tabs and favorites
- **WHEN** the last window closes while the pinned tab "Spec" and the favorite "Mail" are open, and the user reopens the window
- **THEN** "Spec" is listed and "Mail" has its tile, neither is open, and selecting either opens it at its pinned URL

#### Scenario: Tabs of two profiles
- **WHEN** the last window, which opened Today tabs in "Home" and in "Work", a Space of another profile, is closed and reopened
- **THEN** "Home" and "Work" list the Today tabs they had, each loaded in its profile

#### Scenario: Closing an emptied Space's new tab page
- **WHEN** the only tab of "Work" is a clean new tab page, "Home" lists "Docs", the user presses Cmd+W, which closes the window, and reopens it
- **THEN** the window shows "Work" on one new tab page, and "Home" lists "Docs"

#### Scenario: Quitting isn't a window close
- **WHEN** the user quits with a window open, in which the pinned tab "Spec" is open, and relaunches
- **THEN** "Spec" is open again (`browser-window`, "Tabs always restored at launch")

## ADDED Requirements

### Requirement: Staying keeps every tab of the window
A window whose close the user cancels, by staying on a page that asks before it's left, SHALL keep every tab it had, of every profile, with its page as it was: no tab SHALL close or reload before every page that asks has agreed.

#### Scenario: Staying on a page that asks
- **WHEN** the last window opened tabs in "Home" and in "Work", a Space of another profile, a page in "Home" asks before it's left, and the user closes the window and chooses to stay
- **THEN** the window stays open, and every tab of "Home" and "Work" is still listed with its page as it was, none reloaded

### Requirement: Closing a window keeps the Space last shown
Closing a window SHALL leave the Space last shown as it was when the user closed it, whichever order its tabs close in, and the sidebar SHALL NOT show another Space while they close. A page that asks before it's left SHALL still show its tab, in its Space, while it asks; if the user stays, the window SHALL stay on that tab and its Space SHALL be the Space last shown.

#### Scenario: The last window of several Spaces
- **WHEN** the last window shows "Work", "Home" and "Travel" also have tabs, and the user closes the window and reopens it
- **THEN** the sidebar shows no other Space while the window closes, and the reopened window shows "Work"

#### Scenario: Quitting after the window closed
- **WHEN** the last window shows "Work" while "Travel", the last Space in the switcher, has tabs, and the user closes the window, quits and relaunches
- **THEN** Clair launches showing "Work"

#### Scenario: A page that asks in another Space
- **WHEN** the window shows "Work", a page in "Home" asks before it's left, and the user closes the window
- **THEN** the window shows that page's tab in "Home" with the confirmation over it

#### Scenario: Staying after the Space changed
- **WHEN** the user then chooses to stay
- **THEN** the window stays on that tab in "Home", and a new window opens on "Home"

#### Scenario: Leaving after the Space changed
- **WHEN** the user instead chooses to leave, and reopens the window
- **THEN** the window shows "Work"
