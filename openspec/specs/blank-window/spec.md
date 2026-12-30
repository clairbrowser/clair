# blank-window Specification

## Purpose

Gives the user a normal, signed-in window with tabs of its own, outside every Space, for a task that shouldn't add tabs to one.

## Requirements

### Requirement: Opening a blank window
File › Blank Window (Ctrl+Cmd+N), after New Window, SHALL open a blank window with no tab and the command bar open, sized and placed as New Window's. It SHALL work with no window open, and SHALL be disabled during onboarding. The shortcut SHALL come before the page's own use of it, and holding it down SHALL open one window.

#### Scenario: From a window
- **WHEN** a window shows "Work", which lists three tabs, and the user presses Ctrl+Cmd+N
- **THEN** a window opens with no tab, an empty tab list and the command bar open, and "Work" still lists its three tabs

#### Scenario: A page that uses the shortcut
- **WHEN** the page has the focus and handles Ctrl+Cmd+N, and the user presses it
- **THEN** a blank window opens, and the page doesn't get the key

#### Scenario: No window open
- **WHEN** no window is open and the user chooses File › Blank Window
- **THEN** one blank window opens, and no other

#### Scenario: Onboarding
- **WHEN** onboarding shows and the user opens the File menu
- **THEN** Blank Window is disabled

### Requirement: A blank window's profile
A blank window SHALL use the profile of the window it was opened from, or, opened from an incognito or guest window or with no window open, the profile of the Space last shown. It SHALL keep that profile while it's open. Its pages SHALL have that profile's logins, extensions, history and settings, and it SHALL have the system's appearance.

#### Scenario: Signed in
- **WHEN** the user is signed in to a site in "Work" and opens the site in a blank window opened from "Work"
- **THEN** the site shows them signed in, and the visit is in the profile's history

#### Scenario: From an incognito window
- **WHEN** the Space last shown is "Work", and the user presses Ctrl+Cmd+N in an incognito window
- **THEN** a blank window opens on the profile of "Work", not incognito

#### Scenario: The Space's profile changes
- **WHEN** a blank window was opened from "Work", and the user gives "Work" another profile
- **THEN** the blank window keeps its tabs and its profile

#### Scenario: Its profile is removed
- **WHEN** a blank window uses the profile "Client", and the user removes "Client"
- **THEN** the blank window closes with it

### Requirement: Tabs of its own
A blank window SHALL list only the tabs it holds, and they SHALL be in no Space and in no other window's sidebar. A tab opened in it, or from a link in it, SHALL stay in it. New Window from a blank window, and a link opened from it in a new window, SHALL open a regular window.

#### Scenario: Opening a page
- **WHEN** the user opens `https://example.com/` in a blank window
- **THEN** the window lists that tab, and no Space or other blank window does

#### Scenario: A link in a new tab
- **WHEN** the user Cmd-clicks a link in a blank window
- **THEN** the tab opens in the background in that window

#### Scenario: Tabs opened elsewhere
- **WHEN** a blank window is open and the user opens a tab in "Work" in another window
- **THEN** the blank window's list doesn't change

#### Scenario: New Window
- **WHEN** the Space last shown is "Work", and the user presses Cmd+N in a blank window
- **THEN** a regular window opens showing "Work"

### Requirement: Switching to a tab across blank windows
Choosing "Switch to Tab" for a tab that another window holds, when either window is blank, SHALL bring that window forward on the tab, and SHALL NOT move the tab.

#### Scenario: From a blank window
- **WHEN** "Docs" is open in "Work", and the user chooses its "Switch to Tab" row in a blank window's command bar
- **THEN** the window holding "Docs" comes forward showing it, and the blank window lists no new tab

#### Scenario: To a blank window
- **WHEN** a blank window holds "Maps", and the user chooses its "Switch to Tab" row in a regular window
- **THEN** the blank window comes forward showing "Maps"

### Requirement: A blank window's sidebar
Where a regular window shows its Space header, a blank window SHALL show "This Window", with no icon. It SHALL have no pinned section, favorites, folders or Space switcher, and no name of its own to change. The Spaces menu's items that switch or change a Space SHALL be disabled, and no Clear button SHALL show; Tabs › Clear Unpinned Tabs SHALL work.

#### Scenario: What it shows
- **WHEN** the user has two Spaces, a favorite and a pinned tab, and opens a blank window
- **THEN** its sidebar shows "This Window", the New Tab row and no pinned tab, favorite or Space switcher

#### Scenario: Shortcuts for Spaces
- **WHEN** the user presses Opt+Cmd+Right, or swipes over the sidebar, in a blank window
- **THEN** the window stays as it is

#### Scenario: Clear
- **WHEN** a blank window lists A and B, shows A, and the user presses Shift+Cmd+K
- **THEN** B closes and A stays

### Requirement: Move to a Space
While a blank window lists a tab and the pointer is over its sidebar, its header SHALL show "Move to…" at its trailing end. Clicking it, or right-clicking the header, SHALL open a menu of every Space, in the switcher's order, each with its icon. "Move to…" SHALL stay while the menu is open, and SHALL be available to VoiceOver whether or not the pointer is there. With no tab, neither SHALL show.

#### Scenario: The button
- **WHEN** a blank window lists a tab and the pointer moves over its sidebar
- **THEN** "Move to…" shows in the header, and it goes when the pointer leaves

#### Scenario: The menu
- **WHEN** the user has the Spaces "Home" and "Work" and clicks "Move to…"
- **THEN** a menu lists "Home" and "Work" with their icons

#### Scenario: One Space
- **WHEN** the user has one Space, "Home", and clicks "Move to…"
- **THEN** the menu lists "Home"

#### Scenario: No tab
- **WHEN** a blank window shows no tab and the pointer is over its sidebar
- **THEN** no "Move to…" shows

### Requirement: Moving every tab
Choosing a Space in "Move to…" SHALL move all the window's tabs to the top of that Space's Today tabs, in their order, with their names, splits and Peeks, and close the blank window. The most recently active regular window, or a new one with none open, SHALL come forward showing that Space on the tab the blank window showed. Within the profile, pages SHALL NOT reload; to another profile, each SHALL reopen as `profiles`, "Moving a tab to a Space of another profile", says.

#### Scenario: Same profile
- **WHEN** a blank window lists A and B, shows B, and the user moves it to "Work", of the same profile, which lists C
- **THEN** the blank window closes, "Work" lists A, B and C, and a regular window shows B without reloading it

#### Scenario: Another profile
- **WHEN** the user moves a blank window showing `https://example.com/` to "Client", a Space of another profile
- **THEN** the page opens at `https://example.com/` in "Client", with that profile's logins, and the blank window closes

#### Scenario: A split
- **WHEN** a blank window shows a split of A and B, and the user moves it to "Work"
- **THEN** "Work" lists the split, and a regular window shows it

#### Scenario: No regular window open
- **WHEN** the last regular window was closed while it listed "Docs" in "Work", and the user moves a blank window's tab "Maps" to "Work"
- **THEN** one regular window opens showing "Maps", and "Work" lists "Maps" and "Docs"

#### Scenario: Nothing to restore
- **WHEN** the user has moved a blank window's tabs to "Work" and chooses Restore Last Closed Tab
- **THEN** the blank window doesn't come back

### Requirement: Closing a blank window
Closing a blank window SHALL close its tabs, each with its usual leave-page confirmation, whichever other windows are open, and add none to a Space. Restore Last Closed Tab SHALL reopen it as a blank window, with its tabs, their order, names and splits. A tab closed in a blank window SHALL come back there, or, once that window is closed, in the Space shown.

#### Scenario: Closing
- **WHEN** a regular window shows "Work", and the user closes a blank window that lists A and B
- **THEN** both tabs close, and "Work" lists the tabs it listed before

#### Scenario: A page that asks
- **WHEN** a page in a blank window asks before it's left, and the user closes the window and chooses to stay
- **THEN** the window stays open with every tab it had

#### Scenario: Restoring it
- **WHEN** a regular window is open, and the user closes a blank window that lists A and B, then presses Cmd+Shift+T
- **THEN** a blank window opens listing A and B

#### Scenario: Restoring a tab
- **WHEN** the user closes A in a blank window that also lists B, and presses Cmd+Shift+T there
- **THEN** A comes back in that window

### Requirement: Restoring with no regular window open
With no regular window open, Restore Last Closed Tab SHALL bring back what closed last, from any window: a blank window or one of its tabs when it closed after the last regular window did, and otherwise that regular window (`browser-window`, "Reopening with no window open"). Further presses SHALL go on in the same order.

#### Scenario: A tab closed last
- **WHEN** the user closes the last regular window, which lists "Docs", then A in a blank window that also lists B, and presses Cmd+Shift+T
- **THEN** A comes back in the blank window, and no regular window opens

#### Scenario: The blank window closed last
- **WHEN** the user closes the last regular window, which lists "Docs", then a blank window that lists A and B, and presses Cmd+Shift+T twice
- **THEN** the first press opens a blank window listing A and B, and the second a regular window listing "Docs"

#### Scenario: The regular window closed last
- **WHEN** the user closes A in a blank window that also lists B, then the last regular window, which lists "Docs", and presses Cmd+Shift+T twice in the blank window
- **THEN** the first press opens a regular window listing "Docs", and the second brings A back in the blank window

### Requirement: The last regular window's tabs with a blank window open
An open blank window SHALL NOT count as a regular window. Closing the last regular window while one is open, or opening or closing a blank window after that, SHALL leave the tabs that window kept (`spaces`, "Closing a window keeps its tabs") for the regular window that opens next. That window SHALL NOT bring back a blank window or list an open one's tabs.

#### Scenario: A blank window is open
- **WHEN** a blank window is open, the user closes the last regular window, which lists "Docs" in "Work", and presses Cmd+N
- **THEN** one regular window opens showing "Work" on "Docs", and the blank window is unchanged

#### Scenario: A blank window opened afterwards
- **WHEN** the user closes the last regular window, which lists "Docs", opens a blank window, closes it, and clicks the Dock icon
- **THEN** one regular window opens listing "Docs", and no blank window does

#### Scenario: Quitting with only a blank window open
- **WHEN** the user closes the last regular window, which lists "Docs", opens a blank window with "Maps", quits and relaunches with restoring windows off
- **THEN** one regular window opens listing "Docs", and "Maps" is in no Space

### Requirement: Pages opened from outside
A link from another app, and anything else that opens a page without a window of its own, such as a notification or a Help menu item, SHALL open in the most recently active regular window, or in a new one with none open, never in a blank window.

#### Scenario: A blank window in front
- **WHEN** a blank window is in front of a window showing "Work", and the user opens a link from another app
- **THEN** the link opens in "Work" in the regular window, and the blank window's list doesn't change

#### Scenario: Only a blank window open
- **WHEN** only a blank window is open, and the user opens a link from another app
- **THEN** a regular window opens showing the link

### Requirement: Blank windows after a relaunch
When Clair launches after a quit or a crash, blank windows SHALL come back only with "When opening Clair, restore windows from previous session" (`settings-window`) on. With it off, their tabs SHALL NOT come back, in a Space or elsewhere. When Clair relaunches to install an update, they SHALL come back whatever the setting. One that comes back SHALL be blank still, with its tabs, their order, names and splits, the tab it showed, its profile, size and place.

#### Scenario: Setting on
- **WHEN** the setting is on, and the user quits with a window showing "Work" and a blank window listing A and B, showing B, and relaunches
- **THEN** both windows open, the blank one listing A and B and showing B, and "Work" lists neither

#### Scenario: Setting off
- **WHEN** the setting is off, and the user quits with the same windows and relaunches
- **THEN** one window opens, showing "Work", and A and B are in no Space

#### Scenario: Update with the setting off
- **WHEN** the setting is off, and the user chooses "Restart and Update" with the same windows open
- **THEN** Clair relaunches with both windows, the blank one listing A and B

#### Scenario: Crash with the setting off
- **WHEN** the setting is off, and Clair crashes with the same windows open and is launched again
- **THEN** one window opens, showing "Work", and A and B are in no Space

#### Scenario: A blank window with no tab
- **WHEN** the setting is on, and the user quits with a blank window that shows no tab, and relaunches
- **THEN** that window doesn't come back
