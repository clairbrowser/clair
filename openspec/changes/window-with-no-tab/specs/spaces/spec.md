# Spec Delta

## MODIFIED Requirements

### Requirement: Switching Spaces
A window SHALL show one Space at a time. The user SHALL be able to switch with the footer's Space switcher, with Spaces › Next Space (Opt+Cmd+Right) and Previous Space (Opt+Cmd+Left), and with Spaces › the Space's name (Ctrl+1 to Ctrl+9 for the first nine). Next and Previous SHALL wrap around at the ends of the list, as in Arc. Switching SHALL keep the window's frame, sidebar width and sidebar visibility.

#### Scenario: Switching from the footer
- **WHEN** a window shows "Home" and the user clicks "Work" in the footer's switcher
- **THEN** the sidebar shows "Work" and its tabs, and the card shows the tab last active in "Work" in this window

#### Scenario: Switching with the keyboard
- **WHEN** a window shows the first of three Spaces and the user presses Ctrl+3
- **THEN** the window shows the third Space

#### Scenario: At the end of the list
- **WHEN** a window shows the last of three Spaces and the user presses Opt+Cmd+Right
- **THEN** the window shows the first Space

#### Scenario: Switching while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Home", where the window last showed "News", in the footer's switcher once
- **THEN** the command bar closes and the window shows "Home" on "News"

#### Scenario: Switching to another empty Space while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Travel", which has no tabs, in the footer's switcher once
- **THEN** the window shows "Travel" with no tab, with its own command bar open

### Requirement: Showing a Space that has no tab here
A window SHALL show a tab of its Space or no tab ("A window with no tab"), never one made only to fill it. Switching to a Space, it SHALL show the tab it last showed in that Space, taking it from a window that shows it now, which keeps a still ("A tab shows in one window at a time"). With no such tab, a window Clair opened at launch or by reopening the last window (`browser-window`) SHALL show the Space's most recently active tab, taken the same way, and any other window SHALL show no tab.

#### Scenario: Empty Space
- **WHEN** the user switches to a Space that has no tabs
- **THEN** the window shows that Space with no tab and the command bar open, and the Space lists no tab

#### Scenario: New window
- **WHEN** the user presses Cmd+N in a window showing "Work"
- **THEN** a new window shows "Work" with no tab and the command bar open, "Work" lists the tabs it had and no other, and the first window still shows its tab

#### Scenario: The Space's tabs are elsewhere
- **WHEN** "Work" has two tabs, both opened in window A and neither showing there, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows the more recently active of the two

#### Scenario: Every tab is showing elsewhere
- **WHEN** the only tab of "Work" is showing in window A, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows the tab's live page, and A shows a faded still of it

#### Scenario: The most recent tab is showing elsewhere
- **WHEN** "Work" lists "Docs", its most recently active tab, which window A shows, and "Mail", which no window shows, and the user switches window B, which Clair opened at launch and which never showed "Work", to "Work"
- **THEN** B shows "Docs" and A a still of it, and "Mail" stays as it was

#### Scenario: Coming back to a Space
- **WHEN** window B showed "Mail" in "Work" and switched to "Home", window A then selected "Mail", and the user switches B back to "Work"
- **THEN** B shows "Mail" and A a still of it

#### Scenario: A new window switching Spaces
- **WHEN** the user presses Cmd+N in a window showing "Home", and switches the new window to "Work", which lists "Docs"
- **THEN** the command bar closes, the new window shows "Work" with no tab, and the first window is unchanged

#### Scenario: A new window coming back to a Space
- **WHEN** the user selects "Docs" in a new window showing "Work", switches it to "Home", where it never showed a tab, and back to "Work"
- **THEN** the new window shows "Home" with no tab, and then "Work" on "Docs"

### Requirement: Creating a Space
Spaces › New Space… and the footer's plus menu SHALL replace the sidebar's content with a form, as in Arc: a name field with an icon button, a profile popup (`profiles`), "Create Space" and "Cancel". "Create Space" SHALL be disabled until a name is typed. Creating SHALL add the Space after the last one and show it in the window. Cancel or Esc SHALL return to the Space shown before, creating nothing.

#### Scenario: Creating a Space
- **WHEN** the user opens the form, types "Work" and clicks "Create Space"
- **THEN** a Space "Work" is last in the switcher, and the window shows it with no tab and the command bar open

#### Scenario: No name
- **WHEN** the form's name field is empty
- **THEN** "Create Space" is disabled

#### Scenario: Cancelling
- **WHEN** the user types a name and presses Esc
- **THEN** the sidebar shows the earlier Space again and no Space is created

### Requirement: Tab chosen after a close
When the user closes the active tab, the window SHALL show the tab it was selected from, if the Space still lists it; else the row above; else the row below, among every row the sidebar lists, one another window shows included. With no tab to show, the window SHALL stay on the Space with no tab and the command bar open ("A window with no tab"), never on another Space's tab.

#### Scenario: Back to where the user came from
- **WHEN** the rows are E, D, C, B, A, and the user selects A, then C, then closes C
- **THEN** A is active

#### Scenario: The row above
- **WHEN** a close has just made E active in the rows F, E, B, and the user closes E
- **THEN** F, the row above, is active

#### Scenario: The top row
- **WHEN** the top row is active, wasn't selected from another tab, and the user closes it
- **THEN** the row below is active

#### Scenario: The Space's last tab
- **WHEN** the user closes the only tab of "Work" while "Home" has tabs and no favorite's page is open
- **THEN** the window keeps showing "Work", with no tab and the command bar open, "Work" lists no tab, and no tab of "Home" is shown or moved

#### Scenario: Closing an empty Space's new tab page
- **WHEN** the only tab of "Work" is on its new tab page, as one opened on `chrome://newtab`, no favorite's page is open, "Home" has tabs, and the user closes it
- **THEN** the window keeps showing "Work", with no tab and the command bar open

#### Scenario: A tab that went back to its new tab page
- **WHEN** the only tab of "Work" was opened on `chrome://newtab` and loaded `example.com`, and the user goes back to the new tab page and closes the tab
- **THEN** the window keeps showing "Work", with no tab and the command bar open

#### Scenario: A new tab page that is loading another page
- **WHEN** the only tab of "Work" is on its new tab page, the user presses Cmd+L, enters `example.com` and closes the tab before the page has loaded
- **THEN** the window keeps showing "Work", with no tab

#### Scenario: Staying on a page that asks
- **WHEN** the user closes the active tab, its page asks whether to leave, and the user cancels
- **THEN** the tab stays active, the command bar stays closed, and closing it again still returns to the tab the user selected it from

#### Scenario: Leaving a page that asks
- **WHEN** the rows are B, P, A, the user selects A, then P, closes P, and confirms leaving its page
- **THEN** A is active, and the window shows the same Space

#### Scenario: The row above lives in another window
- **WHEN** the user closes the active tab, and the row above it was opened in another window and isn't showing there
- **THEN** this window shows the row above

#### Scenario: The next tab is showing in another window
- **WHEN** the user closes the active tab, and the row above it is showing in another window
- **THEN** this window shows the row above, and the other window shows its still

### Requirement: One tab list for every window
Every window showing a Space SHALL list the same tabs for it, in the same order, whichever window they were opened in. A change made in one window, such as opening, closing or reordering a tab, SHALL show in the others at once.

#### Scenario: Two windows on one Space
- **WHEN** two windows show "Home" and the user opens a tab in the first
- **THEN** the second window's sidebar lists the new tab at the top too

#### Scenario: Reordering
- **WHEN** the user drags a tab to the bottom of the list in one window
- **THEN** it is at the bottom of the list in the other window

#### Scenario: New window
- **WHEN** the user presses Cmd+N in a window showing "Work", which has three tabs
- **THEN** the new window shows no tab, and its sidebar lists the three tabs and no other

### Requirement: A window that loses its tab shows no tab
When the tab a window shows a still of is closed, the window SHALL show no tab in the Space it shows ("A window with no tab"), with the command bar open. A click in a window showing a still first takes its tab back, as for any click in it; the user then selects another tab or Space there as usual.

#### Scenario: The still's tab closes
- **WHEN** window A shows a still of "Docs" and the user closes "Docs" in window B
- **THEN** A shows no tab, with the command bar open, and the Space lists no new tab

#### Scenario: Moving on
- **WHEN** window A shows a still of "Docs", the user clicks another tab's row in A, then clicks it again
- **THEN** the first click shows "Docs" live in A and leaves B a still of it, as in Arc, and the second shows the other tab in A and "Docs" live in B again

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
- **WHEN** the only tab of "Work" is on its new tab page, "Home" lists "Docs", and the user presses Cmd+W twice, which closes the tab and then the window, and reopens it
- **THEN** the window shows "Work" with no tab and the command bar open, and "Home" lists "Docs"

#### Scenario: Quitting isn't a window close
- **WHEN** the user quits with a window open, in which the pinned tab "Spec" is open, and relaunches
- **THEN** "Spec" is open again (`browser-window`, "Tabs always restored at launch")

### Requirement: Stills end with the session
After a relaunch with session restore, no window SHALL show a still, and no tab SHALL be listed twice.

#### Scenario: Relaunch with a still showing
- **WHEN** the user quits while a window shows a still of a tab, and relaunches
- **THEN** that window shows no still, on another tab of its Space or with no tab, and the tab is listed once

### Requirement: The next tab among pinned tabs and favorites
For the tab chosen after a close, a favorite the user came from SHALL count as the tab it was selected from, and pinned tabs whose page isn't open SHALL be passed over as rows. With no other open row, the window SHALL show the profile's most recently active open favorite, and closing a favorite SHALL show the Space's first open row, else another open favorite. A close SHALL NOT open a page that isn't open. With no tab to show, the window SHALL show no tab in the Space.

#### Scenario: A closed pinned tab above
- **WHEN** the rows are the pinned tab M, whose page isn't open, then the Today tabs T and U, U wasn't selected from another tab, and the user closes T
- **THEN** U is active, and M stays closed

#### Scenario: Back to a favorite
- **WHEN** the user selects the Today tab T from the open favorite "Mail", then closes T
- **THEN** "Mail" shows

#### Scenario: The last Today tab with an open pinned tab
- **WHEN** the rows are the open pinned tab P, the pinned tab M, whose page isn't open, and the Today tab T, and the user closes T
- **THEN** P is active, and M stays closed

#### Scenario: The Space's only open tab is a pinned tab
- **WHEN** the pinned tab "Mail" is the Space's only open tab, the Space has no Today tabs, no favorite's page is open, and the user chooses Close and Keep Pinned
- **THEN** the window stays on the Space, with no tab and the command bar open, and "Mail" keeps its row

#### Scenario: Only pinned tabs that aren't open
- **WHEN** the Space's only open tab is the Today tab T, its pinned tabs' pages aren't open, no favorite's page is open, and the user closes T
- **THEN** the window stays on the Space, with no tab, the Space lists no Today tab, and no pinned tab's page opens

#### Scenario: The Space's last tab with an open favorite
- **WHEN** the favorite "Mail" is open, the Space's only tab T wasn't selected from another tab, and the user closes T
- **THEN** "Mail" shows, and the command bar stays closed

#### Scenario: A favorite with another favorite open
- **WHEN** the favorites "Mail" and "Calendar" are open, the Space has no open row, and the user closes "Mail"
- **THEN** "Calendar" shows, and the command bar stays closed

#### Scenario: The last open favorite
- **WHEN** the favorite "Mail" is the only open tab the window could show, and the user closes it
- **THEN** the window stays on the Space, with no tab and the command bar open

#### Scenario: A new tab page with an open favorite
- **WHEN** the only tab of "Work" is on its new tab page, the favorite "Mail" is open, and the user closes that tab
- **THEN** "Mail" shows, and the window stays open

#### Scenario: A pinned tab on the new tab page
- **WHEN** the Space's only open tab is a pinned tab showing the new tab page, no favorite's page is open, and the user closes it
- **THEN** the window stays on the Space, with no tab and the command bar open

### Requirement: A tab closed by its page or an extension
When a page closes its own tab, as with `window.close()`, or an extension closes it, and the window shows that tab, the window SHALL first show the tab a close by the user would: a row of the same Space, an open favorite, or else no tab. Such a close SHALL NOT change the window's Space and SHALL NOT close the window. A page that asks before leaving SHALL keep its tab active until the user answers.

#### Scenario: A page closes its tab
- **WHEN** "Work" lists T above U, "Home" has tabs, T is active and wasn't selected from another tab, and T's page calls `window.close()`
- **THEN** U is active and the window still shows "Work"

#### Scenario: A page closes the Space's last tab
- **WHEN** T is the only tab of "Work", "Home" has tabs, no favorite's page is open, and T's page calls `window.close()`
- **THEN** the window keeps showing "Work", with no tab, and no tab of "Home" is shown

#### Scenario: An extension closes the Space's new tab page
- **WHEN** the only tab of "Work" is on its new tab page, "Home" has tabs, and an extension removes that tab
- **THEN** the window stays open on "Work", with no tab

#### Scenario: A page that asks before leaving
- **WHEN** the active tab's page asks before leaving, an extension removes the tab, and the user chooses to stay
- **THEN** the tab stays active, and the command bar stays closed

#### Scenario: A pane of the shown split
- **WHEN** the window shows a split of T and U, and T's page calls `window.close()`
- **THEN** U shows by itself, in the same Space

## RENAMED Requirements

- FROM: `### Requirement: A window that loses its tab shows a new tab page`
- TO: `### Requirement: A window that loses its tab shows no tab`

## ADDED Requirements

### Requirement: A window with no tab
A window with no tab to show SHALL show none: no row highlighted, and the logo and shortcuts in the page area (`new-tab-page`). The Space's list SHALL gain no tab until the user opens a page, and the window SHALL leave none there when it closes or shows a tab. Incognito and guest windows SHALL do the same with their own tabs.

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

### Requirement: The command bar opens by itself with no tab
The command bar SHALL open by itself, for a new tab (`command-bar`), when a window opens with no tab, when a close leaves it with none, and when it switches to a Space that lists no tab, where opening one is what the user does next. A Space switch SHALL otherwise close the command bar, and SHALL leave it closed on a Space that lists tabs, also when the window shows none of them.

#### Scenario: A Space that lists no tab
- **WHEN** a window switches to a Space that lists no tab
- **THEN** the window shows no tab, with the command bar open

#### Scenario: A Space whose tabs the window never showed
- **WHEN** a new window switches to "Work", which lists "Docs" and which it never showed
- **THEN** the window shows no tab, with the command bar closed

#### Scenario: A close that leaves none
- **WHEN** the user closes the only tab a window could show
- **THEN** the window shows no tab, with the command bar open

### Requirement: What a new window shows
A new window SHALL show the Space of the window it was opened from, or the Space last shown when no window is open, with no tab and the command bar open.

#### Scenario: From a window
- **WHEN** a window shows "Work", and the user presses Cmd+N in it
- **THEN** the new window shows "Work" with no tab and the command bar open

### Requirement: Commands in a window with no tab
In a window with no tab, Close Tab SHALL close the window. The commands that act on the shown tab or its page, such as Reload, Back, Forward, Find, Print, Copy URL and the developer tools, SHALL do nothing, and their menu items SHALL be disabled. Commands that need no tab, such as New Tab, New Window, switching Spaces and selecting a row, SHALL work as in any window.

#### Scenario: Close Tab
- **WHEN** a window shows "Work" with no tab, "Home" has tabs, and the user presses Cmd+W
- **THEN** the window closes

#### Scenario: Closing the last tab, then the window
- **WHEN** the user closes the only tab of "Work" and presses Cmd+W again
- **THEN** the first press leaves the window with no tab, and the second closes the window

#### Scenario: Reload
- **WHEN** a window shows no tab and the user presses Cmd+R
- **THEN** nothing happens, and View › Reload This Page is disabled

#### Scenario: A tab's number shortcut
- **WHEN** a window shows "Work" with no tab, "Work" lists "Docs" first, and the user presses Cmd+1
- **THEN** the window shows "Docs"
