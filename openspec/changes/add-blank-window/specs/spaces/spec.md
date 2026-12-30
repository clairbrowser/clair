# Spec Delta

## MODIFIED Requirements

### Requirement: Space header
Above the tab list, the sidebar SHALL show the current Space's icon, if it has one, and its name. Right-clicking the header SHALL open a menu offering Change Space Icon…, Remove Space Icon if it has one, Rename Space…, Set Profile (`profiles`), then between dividers New Folder (`tab-folders`), then Manage Spaces… and Delete Space. Hovering the header SHALL show a More button (…) at its end, at once, as in Arc, which opens the same menu. An incognito, guest or blank window SHALL show no Space header.

#### Scenario: Header shows the Space
- **WHEN** a window shows the Space "Work", whose icon is 💼
- **THEN** the sidebar shows 💼 and "Work" above the "New Tab" row

#### Scenario: Header menu
- **WHEN** the user right-clicks the header of a Space with an icon
- **THEN** the menu lists Change Space Icon…, Remove Space Icon, Rename Space…, Set Profile, New Folder, Manage Spaces… and Delete Space, in that order

#### Scenario: Header menu of a Space without an icon
- **WHEN** the user right-clicks the header of a Space without an icon
- **THEN** the menu offers no Remove Space Icon

#### Scenario: Incognito window
- **WHEN** the user opens an incognito window
- **THEN** its sidebar shows "Incognito" and no Space header or Space switcher

### Requirement: Where a swipe does nothing
A swipe SHALL do nothing in an incognito, guest or blank window, with one Space, or while the New Space form shows. Over the footer's switcher, while its strip has more Spaces than fit, it SHALL scroll the strip. A mouse wheel's sideways scroll and the momentum after a swipe SHALL NOT switch Spaces.

#### Scenario: One Space
- **WHEN** there is one Space and the user swipes over the sidebar
- **THEN** nothing moves

#### Scenario: A strip that scrolls
- **WHEN** there are more Spaces than the switcher's strip fits and the user swipes left over it
- **THEN** the strip scrolls, also at its end, and the window shows the same Space

#### Scenario: Over the page
- **WHEN** the user swipes right with two fingers over a page that has history
- **THEN** the page goes back, and the window shows the same Space

### Requirement: Tabs belong to a Space
Every tab outside incognito, guest and blank windows SHALL belong to exactly one Space, except a favorite's tab, which belongs to its profile (`favorites`). A new tab outside them SHALL join the Space its window shows, whether it comes from Cmd+T, a link, an extension or another app.

#### Scenario: New tab
- **WHEN** a window shows "Work" and the user opens a tab with Cmd+T
- **THEN** the tab is listed in "Work" and in no other Space

#### Scenario: Link opened in a new tab
- **WHEN** the user Cmd-clicks a link in a tab of "Work"
- **THEN** the new tab is listed in "Work"

#### Scenario: A favorite's tab
- **WHEN** the user opens the favorite "Mail" in "Work" and switches to "Home", which uses the same profile
- **THEN** "Mail" is in neither Space's list, and its tile shows in both

### Requirement: What Move to lists
Move to › in the menu of a Today tab, a pinned tab, a split of either or a selection of them SHALL list Favorites first, beside a star, which makes them favorites (`favorites`), then, with more than one Space, a divider and every other Space. Incognito, guest and blank windows SHALL offer no Move to ›.

#### Scenario: Several Spaces
- **WHEN** a window shows "Home", there are also "Work" and "Research", and the user opens Move to in a tab's menu
- **THEN** it lists Favorites beside a star, a divider, "Work" and "Research"

#### Scenario: One Space
- **WHEN** there is one Space and the user opens Move to in a tab's menu
- **THEN** it lists Favorites alone, with no divider

### Requirement: Closing a window keeps its tabs
Closing a window that isn't incognito, guest or blank while another such window is open SHALL keep its tabs, which stay listed in their Spaces in the remaining windows. Closing the last such window SHALL close its pages, each with its usual leave-page confirmation, and keep its Today tabs and Today splits for the window that opens next (`browser-window`, "Reopening with no window open"). Pinned tabs and favorites whose pages were open SHALL come back not open, as in Arc.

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
- **WHEN** the only tab of "Work" is on its new tab page, "Home" lists "Docs", and the user presses Cmd+W twice, which closes the tab and then the window, and reopens it
- **THEN** the window shows "Work" with no tab and the command bar open, and "Home" lists "Docs"

#### Scenario: Quitting isn't a window close
- **WHEN** the user quits with a window open, in which the pinned tab "Spec" is open, and relaunches
- **THEN** "Spec" is open again (`browser-window`, "Tabs always restored at launch")

### Requirement: A window with no tab
A window with no tab to show SHALL show none: no row highlighted, and the logo and shortcuts in the page area (`new-tab-page`). The Space's list SHALL gain no tab until the user opens a page, and the window SHALL leave none there when it closes or shows a tab. Incognito, guest and blank windows SHALL do the same with their own tabs.

#### Scenario: Opening a page
- **WHEN** a window shows "Work" with no tab, and the user types `example.com` in its command bar and presses Return
- **THEN** a tab opens `https://example.com/` at the top of "Work", and it is active

#### Scenario: Dismissing the command bar
- **WHEN** a window shows "Work" with no tab and the user presses Esc
- **THEN** the command bar closes, the window still shows no tab, and "Work" lists no new tab

#### Scenario: Selecting a tab
- **WHEN** a window shows "Work" with no tab and the user clicks the row "Docs"
- **THEN** the window shows "Docs", and "Work" lists the tabs it listed before

#### Scenario: Other windows
- **WHEN** window A shows "Work" and the user presses Cmd+N
- **THEN** A's sidebar lists no new row

#### Scenario: A new window closed unused
- **WHEN** a window shows "Work", and the user presses Cmd+N and closes the new window without opening a page
- **THEN** "Work" lists the tabs it listed before

#### Scenario: An incognito window
- **WHEN** the user opens an incognito window
- **THEN** it shows no tab, with the command bar open, and its sidebar lists no tab

#### Scenario: An incognito window's last tab
- **WHEN** an incognito window lists one tab and the user closes it
- **THEN** the window stays open, with no tab and the command bar open

### Requirement: What a new window shows
A window that isn't incognito, guest or blank, opened while another such window is open, SHALL show the Space of the window it was opened from, or the Space last shown when that window is incognito, guest or blank, with no tab and the command bar open. With none open, it SHALL open as `browser-window`, "Reopening with no window open", says.

#### Scenario: From a window
- **WHEN** a window shows "Work", and the user presses Cmd+N in it
- **THEN** the new window shows "Work" with no tab and the command bar open
