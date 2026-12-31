# pinned-tabs Specification

## Purpose
Pinned tabs keep the sites a user returns to in each Space, as in Arc: a pinned tab is a saved item with a pinned URL that stays in the sidebar whether or not its page is open, and comes back after every relaunch.

## Requirements

### Requirement: A pinned tab is a saved item
A pinned tab SHALL keep its pinned URL, its page title, its icon and any custom name whether or not its page is open. Its page SHALL open in a tab when the user selects it, and close without the pin going away. A pinned tab SHALL belong to one Space.

#### Scenario: Selecting a pinned tab whose page isn't open
- **WHEN** the pinned tab "Mail" has no open page and the user clicks its row
- **THEN** its pinned URL loads in a tab, and the row is highlighted

#### Scenario: Selecting a pinned tab whose page is open
- **WHEN** the pinned tab "Mail" has its page open and the user clicks its row
- **THEN** that page shows as it was, without reloading

### Requirement: Pinned section
Between the Space header and the "New Tab" row, the sidebar SHALL list the Space's pinned tabs, and its pinned splits as split rows (`split-view`), in the user's order, with the icon and title each had when last open. A pinned tab whose page isn't open SHALL look like one whose page is open and isn't selected. A divider SHALL separate the pinned section from "New Tab" while the Space has Today tabs.

#### Scenario: Pinned and Today tabs
- **WHEN** a Space has the pinned tabs "Mail" and "Docs" and two Today tabs
- **THEN** the sidebar lists "Mail" and "Docs", then a divider, then "New Tab" and the two Today tabs

#### Scenario: A pinned tab not open
- **WHEN** "Mail" is pinned and its page isn't open
- **THEN** its row shows its icon and title, undimmed

#### Scenario: Another Space
- **WHEN** "Mail" is pinned in "Work" and the window shows "Home"
- **THEN** the sidebar doesn't list "Mail"

#### Scenario: A pinned split
- **WHEN** "Work" has the pinned tab "Mail" and then a pinned split of "News" and "Docs"
- **THEN** the pinned section lists "Mail" and then one row holding a "News" chip and a "Docs" chip

### Requirement: Pinning and unpinning
Tabs › Pin Tab (Cmd+D) and Pin Tab in a Today tab's menu SHALL pin the tab at the bottom of the pinned section, keeping its page and its selection. On a pinned tab, the item SHALL read Unpin Tab and SHALL move the tab to the top of the Today tabs, keeping its page, or opening it if closed, and its custom name. The pinned URL SHALL be the page's URL when it was pinned.

#### Scenario: Pinning the active tab
- **WHEN** the active tab shows `https://example.com/inbox` and the user presses Cmd+D
- **THEN** it becomes the last pinned tab, stays active with its page, and its pinned URL is `https://example.com/inbox`

#### Scenario: Unpinning
- **WHEN** the active tab is pinned and the user presses Cmd+D
- **THEN** it becomes the first Today tab, active, with its page and name

#### Scenario: The menu item's title
- **WHEN** the active tab is pinned and the user opens the Tabs menu
- **THEN** the item reads "Unpin Tab"

### Requirement: Reordering and dragging pinned tabs
Pinned tabs SHALL be reorderable by dragging. Dragging a Today tab into the pinned section SHALL pin it where it's dropped, also while the Space has no pinned tabs, by dropping it above the divider. Dragging a pinned tab below the divider SHALL unpin it where it's dropped. A drop that makes a split follows `split-view`. Dragging into, within and out of folders follows `tab-folders`. Favorites follow `favorites`.

#### Scenario: Dragging a Today tab into the pinned section
- **WHEN** a Space has the pinned tabs "Mail" and "Docs" and the user drags a Today tab between them
- **THEN** it is pinned second, between "Mail" and "Docs"

#### Scenario: Dragging into an empty pinned section
- **WHEN** a Space has no pinned tabs and the user drags its third Today tab above the divider
- **THEN** it becomes the Space's only pinned tab, above the divider

#### Scenario: Dragging a pinned tab out
- **WHEN** the user drags the pinned tab "Docs" below the second Today tab
- **THEN** "Docs" is no longer pinned and is the third Today tab, with its page

#### Scenario: Dragging a pinned tab to the top of Today
- **WHEN** a Space has Today tabs and the user drags the pinned tab "Docs" between "New Tab" and the first Today tab
- **THEN** "Docs" is no longer pinned and is the first Today tab

#### Scenario: Dragging a pinned tab next to a folder
- **WHEN** the pinned section lists "Mail" and then the closed folder "Work", and the user drags "Mail" just below "Work"
- **THEN** "Mail" follows "Work", outside it

### Requirement: Dropping on the Space header
Dropping a Today tab, a pinned tab or a favorite on the header of the Space the window shows SHALL pin it last in that Space, keeping its page, as Pin Tab does, whether the pinned section is empty, expanded or collapsed. While a drag is over the header, an accent band SHALL cover the header. The drop SHALL be a move: the pointer SHALL show no "+". Incognito, guest and blank windows SHALL take no drop there.

#### Scenario: Pinning on the header
- **WHEN** a Space has the pinned tab "Mail" and the user drops a Today tab on its header
- **THEN** the tab is pinned second, after "Mail"

#### Scenario: The header highlights
- **WHEN** the user drags a Today tab over the Space header
- **THEN** a band in the accent color covers the header across the sidebar, and the pointer shows no "+"

#### Scenario: A collapsed section
- **WHEN** a Space's pinned section is collapsed and the user drops a Today tab on its header
- **THEN** the tab is pinned last, hidden with the other pinned tabs unless it's selected

#### Scenario: A favorite on the header
- **WHEN** the user drops the favorite "Calendar" on the Space header
- **THEN** "Calendar" leaves the grid and is the Space's last pinned tab, with its page

### Requirement: Closing a pinned tab keeps it pinned
On the selected pinned tab, the one the window shows, hovering its row SHALL show a − button with the tooltip "Close and Keep Pinned" and Cmd+W, as in Arc. The button and Cmd+W SHALL close its page and keep the row where it is. A click on the button SHALL draw the row at 90 % of its size about its middle and spring it back, without going past it, or leave it still with Reduce Motion on. The window SHALL then show the next tab as `spaces` defines. A pinned tab's menu SHALL offer no Close Tab.

#### Scenario: Close and Keep Pinned
- **WHEN** the user selects the pinned tab "Mail" from the Today tab "News", and presses Cmd+W
- **THEN** "Mail" keeps its row, its page is closed, and "News" is active

#### Scenario: With its button
- **WHEN** the window shows the pinned tab "Mail" and the user clicks the − on its row
- **THEN** its page closes, and the row jumps smaller and springs back to its size

#### Scenario: Selecting it again
- **WHEN** the user then clicks "Mail"
- **THEN** its pinned URL loads again

#### Scenario: Closing one that isn't selected
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user hovers the row of "Docs"
- **THEN** the row shows ×, "Remove Pin", and no −

#### Scenario: From its menu
- **WHEN** the user right-clicks the open pinned tab "Docs", which isn't shown
- **THEN** the menu offers no Close Tab, and ends with Remove Pin

### Requirement: × and − turn into each other
While a pinned row's button shows, × and − SHALL turn into each other by swinging the ×'s two strokes, with a small bounce, as in Arc, and at once under Reduce Motion.

#### Scenario: Selecting it under the pointer
- **WHEN** the pointer is on the row of the pinned tab "Mail", which shows ×, and the user clicks the row
- **THEN** the ×'s strokes swing flat into −; and when the user then clicks −, they swing back into ×

### Requirement: Removing a pin
On a pinned tab that isn't selected, whether its page is open or not, hovering its row SHALL show an × button with the tooltip "Remove Pin", as in Arc, which removes the pinned tab and closes its page if open. Remove Pin in the menu of any pinned tab, selected or not, SHALL do the same. Restore Last Closed Tab SHALL bring a removed pinned tab back pinned, at its place, in its folder if it was in one that still exists, and otherwise at the end of the pinned section.

#### Scenario: × on a pinned tab
- **WHEN** the user clicks × on the pinned tab "Docs", whose page isn't open
- **THEN** "Docs" leaves the pinned section, and the window keeps its tab

#### Scenario: × on one whose page is open
- **WHEN** the window shows the Today tab "News", the page of the pinned tab "Docs" is open, and the user clicks × on "Docs"
- **THEN** "Docs" leaves the pinned section, its page closes, and the window keeps "News"

#### Scenario: Remove Pin in the menu of the selected one
- **WHEN** the window shows the pinned tab "Mail" and the user chooses Remove Pin in its menu
- **THEN** "Mail" leaves the pinned section and doesn't join Today, its page closes, and the window shows the next tab as `spaces` defines

#### Scenario: After closing the selected one
- **WHEN** the user clicks − on the selected pinned tab "Mail" and leaves the pointer on its row
- **THEN** the row of "Mail" stays and shows ×, and a click on that removes the pin

#### Scenario: Bringing it back
- **WHEN** the user removed "Docs", second of three pinned tabs, and chooses Restore Last Closed Tab
- **THEN** "Docs" is pinned second again, with its pinned URL

#### Scenario: Bringing it back into its folder
- **WHEN** the user removed "Spec", first in the folder "Work", and chooses Restore Last Closed Tab
- **THEN** "Spec" is first in "Work" again

### Requirement: Middle-clicking a pinned tab
A middle-click on a pinned tab's row SHALL do what the row's button does: on the selected pinned tab, close its page and keep the row, and on any other, its page open or not, remove the pin and close its page.

#### Scenario: The selected one
- **WHEN** the window shows the pinned tab "Mail" and the user middle-clicks its row
- **THEN** its page closes, and "Mail" stays pinned

#### Scenario: Another one
- **WHEN** the window shows "News" and the user middle-clicks the row of the pinned tab "Docs"
- **THEN** "Docs" leaves the pinned section, and Restore Last Closed Tab brings it back

### Requirement: Navigated away from the pinned URL
While a pinned tab's page is at another URL than its pinned URL, its row SHALL show the current page's icon, or its custom icon (`tab-icons`), a grey "/" and the current page's title, or its custom name. Hovering the icon SHALL turn it into a button with the pinned page's icon, or the custom one, and show "Back to Pinned URL" under the title. Clicking it SHALL load the pinned URL as a new navigation. As in Arc, another query or fragment, or a redirect from the pinned URL, is still at it.

#### Scenario: Following a link
- **WHEN** the pinned tab "Docs" at `https://docs.example.com/` follows a link to `https://docs.example.com/guide` titled "Guide"
- **THEN** its row reads "/ Guide" after the icon of "Guide"

#### Scenario: Another site's page
- **WHEN** the pinned tab "Docs" shows a page of another site, and the pointer comes over its icon and leaves it
- **THEN** the icon turns from that page's into that of "Docs", and back

#### Scenario: Back to Pinned URL
- **WHEN** the user then clicks the row's icon
- **THEN** the tab loads `https://docs.example.com/`, its Peek closes if it has one (`peek`, "Closing a Peek"), the row shows its plain title again, and Back returns to "Guide"

#### Scenario: Another query
- **WHEN** the pinned tab at `https://docs.example.com/search?q=a` follows a link to `https://docs.example.com/search?q=b`
- **THEN** its row shows its plain title, with no "/"

#### Scenario: At the pinned URL
- **WHEN** the pinned tab is at its pinned URL and the user hovers its icon
- **THEN** the icon isn't a button and no "Back to Pinned URL" shows

#### Scenario: With a custom icon
- **WHEN** the pinned tab "Docs", whose icon is 📚, shows a page of another site, and the pointer comes over its icon
- **THEN** the row shows 📚 before and after, and "Back to Pinned URL" shows under the title

### Requirement: The look of a row away from its pinned URL
While a pinned tab away from its pinned URL isn't selected, hovering its row SHALL fill the row only after its icon and hide the "/", and hovering its icon SHALL fill only the button, as in Arc. The button SHALL be the leading end of the row's pill, as wide as the pill is high; on the selected row it SHALL tint the pill up to a straight edge after the icon. Under the pointer, the button SHALL hide the row's − or ×.

#### Scenario: Hovering a row that isn't selected
- **WHEN** the pointer comes over the title of a pinned tab that is away from its pinned URL and isn't selected
- **THEN** a fill shows from after its icon to the row's end, with the row's button, and the "/" doesn't show

#### Scenario: Hovering its icon
- **WHEN** the pointer then moves over the icon
- **THEN** a rounded square at the row's leading end shows behind the icon, "Back to Pinned URL" shows under the title, and the fill after the icon and the row's button go

#### Scenario: Hovering the selected row
- **WHEN** the pointer comes over the title of the selected pinned tab, away from its pinned URL
- **THEN** the row keeps its pill and its "/", and shows its −

#### Scenario: Hovering the selected row's icon
- **WHEN** the pointer then moves over the icon
- **THEN** the leading end of the pill is tinted up to a straight edge after the icon, and the − goes

### Requirement: Editing the pinned URL
A pinned tab's menu SHALL offer Edit Pinned Page › with "Back to Pinned URL", enabled while the page is at another URL than its pinned URL and loading the pinned URL as the row's icon does, "Replace Pinned URL with Current", which makes the page's current URL the pinned URL, and "Edit…", which opens a dialog titled "Edit Pinned URL" with the URL selected in a field, Cancel and Save. Save SHALL be disabled while the field holds no valid URL.

#### Scenario: Replacing with the current URL
- **WHEN** the pinned tab "Docs" shows `https://docs.example.com/guide` and the user chooses Replace Pinned URL with Current
- **THEN** its pinned URL is `https://docs.example.com/guide`, and its row no longer shows "/"

#### Scenario: Editing
- **WHEN** the user chooses Edit…, types `https://docs.example.com/api` and clicks Save
- **THEN** that is the pinned URL, and Back to Pinned URL loads it

#### Scenario: Not a URL
- **WHEN** the field holds "not a url"
- **THEN** Save is disabled

#### Scenario: Back to Pinned URL from the menu
- **WHEN** the favorite "Docs" at `https://docs.example.com/` follows a link to `https://docs.example.com/guide`, and the user chooses Edit Pinned Page › Back to Pinned URL on its tile
- **THEN** it loads `https://docs.example.com/`

#### Scenario: At the pinned URL
- **WHEN** the pinned tab is at its pinned URL
- **THEN** Edit Pinned Page › Back to Pinned URL is disabled

### Requirement: Pinned tab menu
A pinned tab's context menu SHALL offer, with a divider between each group: Copy Link; Change Icon…, Remove Icon (`tab-icons`), Rename…, Mute or Unmute, and Edit Pinned Page ›; Split with Tab › (`split-view`), Duplicate and Move to › (`spaces`); Remove Pin. It SHALL offer no Unpin Tab, which Cmd+D and the Tabs menu keep, and no Close Tab. Copy Link SHALL copy the page's current URL, or the pinned URL while the page is closed. Duplicate SHALL open the same URL as a new Today tab at the top.

#### Scenario: Copy Link on a closed pinned tab
- **WHEN** the pinned tab "Mail" has no open page and the user chooses Copy Link
- **THEN** its pinned URL is copied

#### Scenario: Duplicate
- **WHEN** the user chooses Duplicate on the pinned tab "Docs"
- **THEN** a new Today tab at the top of the list shows the same URL, and "Docs" stays pinned

#### Scenario: Split with Tab
- **WHEN** the user right-clicks the pinned tab "Mail" and chooses Split with Tab › "News"
- **THEN** the window shows a split of a copy of "Mail" and "News", "News" focused, as a split row where "News" was in Today, and "Mail" stays pinned with its page, not selected

#### Scenario: The menu's items
- **WHEN** the user right-clicks the pinned tab "Mail", whose page is open
- **THEN** the menu offers Copy Link, a divider, Change Icon…, Rename…, Mute, Edit Pinned Page, a divider, Split with Tab, Duplicate, Move to, a divider and Remove Pin

#### Scenario: The menu's last items
- **WHEN** the user right-clicks a pinned tab, whether or not its page is open
- **THEN** the menu ends with Remove Pin, after a divider

#### Scenario: A closed pinned tab
- **WHEN** the user right-clicks a pinned tab whose page isn't open
- **THEN** the menu offers the same items, and Mute is disabled

#### Scenario: Duplicating a named pinned tab with an icon
- **WHEN** the user chooses Duplicate on a pinned tab named "Docs" with the icon 📚
- **THEN** the new Today tab's row shows 📚 and "Docs"

#### Scenario: A pinned tab with a custom icon
- **WHEN** the user right-clicks a pinned tab whose icon is 📚
- **THEN** the menu offers Remove Icon between Change Icon… and Rename…

### Requirement: The Space header's chevron
While the Space has pinned tabs, hovering the Space header SHALL show a chevron at its leading edge, as in Arc: in a Space with an icon, in the icon's place, at once and without moving the name; in a Space without one, sliding the name aside. Without pinned tabs the header shows no chevron.

#### Scenario: Hovering a Space with an icon
- **WHEN** the Space "Work", whose icon is 💼, has pinned tabs and the pointer moves over its header, then away
- **THEN** the chevron replaces 💼 at once, then 💼 replaces the chevron at once, and "Work" doesn't move

#### Scenario: No pinned tabs
- **WHEN** a Space has no pinned tabs and the pointer is over its header
- **THEN** the header shows no chevron

### Requirement: Collapsing the pinned section
Clicking the Space header's chevron or anywhere else on the header, or View › Collapse Pinned Tabs, SHALL hide the pinned rows except the active one, and turn the chevron to point sideways, shown without hover. Clicking it again or View › Expand Pinned Tabs SHALL show them. Each Space SHALL remember the choice across windows and launches.

#### Scenario: Collapsing
- **WHEN** a Space has four pinned tabs, the second active, and the user clicks the chevron
- **THEN** only the second pinned tab is listed above the divider, and the chevron points sideways

#### Scenario: The last pinned tab unpinned while collapsed
- **WHEN** the user unpins a collapsed Space's last pinned tab
- **THEN** the header still shows the chevron pointing sideways, and clicking it expands the section

#### Scenario: After a relaunch
- **WHEN** the user collapsed the pinned section of "Work", quits and relaunches
- **THEN** "Work"'s pinned section is still collapsed

### Requirement: Pinned tabs after a relaunch
Pinned tabs SHALL come back after every relaunch, in their Spaces, folders and order, with their pinned URLs and names, whichever windows come back. A pinned tab whose page was open when Clair quit SHALL come back open at the URL it showed (`browser-window`); one whose page wasn't SHALL come back not open.

#### Scenario: Relaunch
- **WHEN** the user quits with three pinned tabs in "Work", one of them open, and relaunches
- **THEN** "Work" lists the three pinned tabs in order, the one that was open open again, and the other two not open

#### Scenario: In a folder
- **WHEN** the user quits with the pinned tab "Spec" open in the folder "Docs", and relaunches
- **THEN** "Spec" is in "Docs", open

#### Scenario: Navigated away
- **WHEN** the user quits with the pinned tab "Mail" open at another URL than its pinned URL, and relaunches
- **THEN** "Mail" is open at that URL, and its row shows "/"

#### Scenario: After a crash
- **WHEN** Clair crashes after the user pinned a tab and is launched again
- **THEN** the tab is still pinned

### Requirement: Clear Today
While the pointer is over the sidebar and the Space has Today tabs, the divider SHALL show "↓ Clear" at its trailing end, with the tooltip "Clear unpinned tabs" and Shift+Cmd+K. It and Tabs › Clear Unpinned Tabs (Shift+Cmd+K, `tabs-menu`) SHALL close the Space's Today tabs, in every window, each with its leave-page confirmation, but the one Clear keeps ("What Clear keeps"), and SHALL leave pinned tabs and favorites as they are.

#### Scenario: Clearing
- **WHEN** "Work" has two pinned tabs and the Today tabs A, B and C, the window shows B, and the user clicks Clear
- **THEN** A and C close, B stays active, and the two pinned tabs stay

#### Scenario: Restoring
- **WHEN** the user then chooses Restore Last Closed Tab
- **THEN** the last Today tab closed comes back

#### Scenario: No Today tabs
- **WHEN** the Space has no Today tabs
- **THEN** there is no divider and no Clear button, and Tabs › Clear Unpinned Tabs is disabled

### Requirement: What Clear keeps
Clear SHALL keep the Today tab that the window it was used in shows, a split with its two tabs and a tab with its Peek each counting as one tab. When that tab is the Space's only Today tab, Clear SHALL close it as Close Tab does (`spaces`, "Closing the active tab"). While the window shows a pinned tab or a favorite, or shows none of the tabs its Space lists (`spaces`, "A window with no tab"), it has no Today tab to keep, and Clear SHALL close every Today tab the Space lists.

#### Scenario: From a pinned tab
- **WHEN** "Work" has three Today tabs, the window shows a pinned tab, and the user clicks Clear
- **THEN** the three Today tabs close, and the pinned tab stays active

#### Scenario: The only Today tab
- **WHEN** the window shows `example.com`, the only Today tab of "Work", no pinned tab or favorite is open, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window shows "Work" with no tab and the command bar open

#### Scenario: The only Today tab is an unused new tab page
- **WHEN** the only tab the window could show is on its new tab page, and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window stays open with no tab

#### Scenario: From a window showing none of the Space's tabs
- **WHEN** "Work" lists three Today tabs, a new window shows "Work" without showing any of them, and the user clicks Clear in it
- **THEN** the three Today tabs close, and the new window still shows no tab

#### Scenario: A tab another window shows
- **WHEN** windows A and B show "Work", A on the Today tab "Docs" and B on the Today tab "Mail", and the user clicks Clear in A
- **THEN** "Mail" closes and "Docs" stays

#### Scenario: A split
- **WHEN** the window shows a split of two Today tabs, the Space has a third, and the user clicks Clear
- **THEN** the third closes, and the split stays as it was

### Requirement: Clear in incognito windows
While the pointer is over the sidebar and the window lists a tab, an incognito window SHALL show "Clear" at the trailing end of its "Incognito" badge's row, as Arc does, with the divider's tooltip and shortcut. It and Tabs › Clear Unpinned Tabs SHALL clear that window's own tabs as in a regular window ("What Clear keeps"); clearing its only tab leaves the window with no tab (`spaces`, "A window with no tab"). A guest window SHALL have no Clear.

#### Scenario: Incognito
- **WHEN** an incognito window lists A and B, shows A, and the user clicks Clear
- **THEN** B closes and A stays active

#### Scenario: The incognito window's only tab
- **WHEN** an incognito window lists one tab and the user presses Shift+Cmd+K
- **THEN** the tab closes, and the window stays open with no tab

#### Scenario: Guest
- **WHEN** a guest window lists two tabs and the pointer is over its sidebar
- **THEN** it shows no Clear, and Tabs › Clear Unpinned Tabs is disabled

### Requirement: No pins in private windows
Incognito, guest and blank windows SHALL show no pinned section or favorites, and SHALL disable Pin Tab, New Folder…, the Tabs menu's Move to › and Collapse Pinned Tabs. Their tabs' menus SHALL offer neither Pin Tab nor Move to ›.

#### Scenario: Incognito
- **WHEN** the user opens an incognito window and presses Cmd+D
- **THEN** nothing is pinned, and the sidebar has no pinned section or favorites

### Requirement: Pinned section collapse animation
Collapsing the pinned section SHALL slide the rows it hides up, the rows below following. Expanding it SHALL slide them back down, the rows below moving down with them. Both SHALL take as long as a folder's tabs do (`tab-folders`), also while the list scrolls. With Reduce Motion, the rows SHALL change at once.

#### Scenario: Collapsing
- **WHEN** a Space has four pinned tabs, the second active, and the user clicks the chevron
- **THEN** the other three slide away, the second stays listed, and the divider and the Today tabs move up

#### Scenario: Expanding a list that scrolls
- **WHEN** a collapsed Space has more rows than fit once expanded, and the user clicks the chevron
- **THEN** the pinned rows slide down as in a list that fits

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user collapses the pinned section
- **THEN** the rows change at once

### Requirement: A pinned tab's speaker button
A pinned tab's row, in a folder or outside, SHALL show the speaker button a Today tab's row shows (`sidebar`), between its icon and its title, while its page plays sound or is muted. Clicking it SHALL mute or unmute the page. While the tab is away from its pinned URL, the button SHALL come after the "/".

#### Scenario: Playing
- **WHEN** the page of the pinned tab "Song" plays sound
- **THEN** its row shows the speaker button between its icon and its title

#### Scenario: Muting
- **WHEN** the user clicks the speaker button of "Song"
- **THEN** the page is muted, "Song" isn't selected by the click, and the button shows as muted

#### Scenario: Away from the pinned URL
- **WHEN** "Song" plays sound at another URL than its pinned URL
- **THEN** its row shows its icon, the "/", the speaker button and the title, and a click on the icon still goes back to the pinned URL

### Requirement: The motion and press of Back to Pinned URL
When the pointer comes over or leaves the icon of a pinned tab away from its pinned URL, the title SHALL slide to make room for "Back to Pinned URL", or back, in about a tenth of a second, while that line fades, as in Arc; with Reduce Motion on, both SHALL change at once. While the mouse is down on the button, its fill SHALL be darker than under the pointer.

#### Scenario: Coming over the icon
- **WHEN** the pointer comes over the icon
- **THEN** the title slides up and "Back to Pinned URL" fades in under it, and the button's fill shows at once

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the pointer comes over the icon
- **THEN** the title and the line take their places at once

#### Scenario: Mouse down
- **WHEN** the user presses the mouse on the button
- **THEN** its fill darkens, and the icon doesn't move or change size
