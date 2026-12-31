# split-view Specification

## Purpose

Split view shows two tabs side by side in one window, as in Arc and Dia, so the user can read or work on two pages at once. A split shows as one row in the sidebar, can be pinned or favorited as one item, and comes back after a relaunch.

## Requirements

### Requirement: Two panes side by side
A split SHALL show two tabs' pages side by side in the window's page area, each in its own pane card with rounded corners, the panes separated by a gap of about 10 points, as in Arc. A split SHALL hold exactly two tabs, and SHALL never stack its panes top to bottom. Each pane SHALL be an ordinary tab, with its own history, Peek and DevTools.

#### Scenario: A new split
- **WHEN** the user makes a split of "News" and "Docs"
- **THEN** "News" shows in the leading pane and "Docs" in the trailing one, each in its own card, of equal width, with a gap between them

#### Scenario: Resizing the window
- **WHEN** the user resizes a window showing a split
- **THEN** both panes resize, keeping their share of the width as far as "Panes in a narrow window" says

### Requirement: The focused pane
One pane of a split SHALL be focused. It SHALL have a 2-point ring in the accent colour, as in Arc, and in Dark Mode a soft white glow around the ring, on the window and not on the other pane. Clicking anywhere in the other pane, its header included, SHALL focus it. A newly made split SHALL focus the pane that was added.

#### Scenario: Clicking the other pane
- **WHEN** the leading pane is focused and the user clicks in the trailing pane's page
- **THEN** the trailing pane is focused and ringed, the click reaches its page, and the leading pane loses its ring

#### Scenario: Clicking a blank part of the other pane's header
- **WHEN** the leading pane is focused and the user presses on a part of the trailing pane's header that holds no control
- **THEN** the trailing pane is focused and ringed, and a drag from that press still moves the window

#### Scenario: Dark Mode
- **WHEN** the Mac is in Dark Mode and the window shows a split
- **THEN** the focused pane has a glow around its ring, and the other pane none

### Requirement: The window acts on the focused pane
The URL field, back, forward, reload and stop, Copy URL, find in page, DevTools, Print, zoom, site controls, page info, pinned extensions and permission indicators SHALL act on the focused pane's tab. Find SHALL open at the focused pane's top-trailing corner, and DevTools SHALL dock inside its tab's pane.

#### Scenario: Find in a split
- **WHEN** the trailing pane is focused and the user presses Cmd+F
- **THEN** the find field opens at the trailing pane's top-trailing corner and searches its page

#### Scenario: Cmd+L
- **WHEN** the leading pane is focused and the user presses Cmd+L, types a URL and presses Return
- **THEN** the leading pane loads the URL, and the trailing pane doesn't change

### Requirement: The command bar over the focused pane
While the page is split, a command bar whose page loads in the focused pane (Cmd+L, a pane's host, or a split's new pane) SHALL open centred on that pane rather than on the window, its top a fixed way above the pane's middle, and SHALL stay 80 points or more from the window's edges, or centred on a window too narrow for that. One opened for a new tab (Cmd+T, File > New Tab or the sidebar's "New Tab" row) SHALL open centred on the window, as it does outside a split.

#### Scenario: Cmd+L in the trailing pane
- **WHEN** a split's trailing pane is focused and the user presses Cmd+L
- **THEN** the command bar opens centred on the trailing pane, with its URL selected

#### Scenario: New Tab in a split
- **WHEN** a split's trailing pane is focused and the user clicks the sidebar's "New Tab" row or presses Cmd+T
- **THEN** the command bar opens empty, centred on the window

#### Scenario: A narrow pane
- **WHEN** the focused pane is narrower than the command bar
- **THEN** the command bar opens as near the pane's centre as it can while staying 80 points from the window's edge

### Requirement: Pane headers
While the page is split, each pane SHALL have a header, whatever the toolbar preference, laid out as the toolbar (`page-toolbar`, or see `developer-mode`), holding back, forward, the link icon, the host and ×, with × nearest its trailing edge. With the toolbar on, the leading pane's SHALL also lead with the sidebar toggle. The focused pane's SHALL also show reload and, left of ×, spaced as the toolbar's controls, the split button, site controls, pinned extensions and indicators, as in Arc.

#### Scenario: Headers of a split
- **WHEN** the toolbar preference is on and the window shows a split with the trailing pane focused
- **THEN** the leading pane's header shows the sidebar toggle, back, forward, the link icon, its host and ×, and the trailing pane's shows back, forward, reload, the link icon, its host, the indicators, pinned extensions, site controls, the split button and ×

#### Scenario: Toolbar preference off
- **WHEN** the toolbar preference is off and the user makes a split
- **THEN** both panes show headers without the sidebar toggle, and the sidebar keeps its top row's height and hide-sidebar button, its URL field, showing the focused pane's URL, and its pinned extensions, as in Arc, so nothing in it moves; only back, forward and reload leave its top row until the split ends

#### Scenario: Bubbles with the toolbar off
- **WHEN** the toolbar preference is off, the window shows a split, and the user clicks a pinned extension or the site-controls button in the sidebar
- **THEN** its popup or the Site Control Center opens beside the sidebar's control, as without a split; clicking one in the focused pane's header opens it there instead

#### Scenario: A developer mode page in a pane
- **WHEN** the window shows a split of `https://example.org/` and `http://localhost:3000/`
- **THEN** the first pane has a header laid out as the toolbar, and the second the developer bar

### Requirement: Controls of the other pane
While the pointer is near the header of the pane that isn't focused, in that pane's width from the window's top to about 28 points below the header, its header SHALL show its reload, split button, site-controls button, pinned extensions and indicators too, fading in and out, as Arc does. The pointer elsewhere over that pane's page SHALL NOT show them. Clicking one of them SHALL focus that pane and act on its tab.

#### Scenario: Hovering the other pane's header
- **WHEN** the leading pane is focused and the pointer moves over the trailing pane's header, or just below it
- **THEN** the trailing pane's header shows its reload, split button, site-controls button, pinned extensions and indicators, and hides them once the pointer moves further down or out of the pane

#### Scenario: Hovering the other pane's page
- **WHEN** the leading pane is focused and the pointer moves over the middle of the trailing pane's page
- **THEN** the trailing pane's header keeps showing only its navigation, URL and close controls

#### Scenario: Clicking site controls there
- **WHEN** the user clicks the site-controls button in the header of the pane that isn't focused
- **THEN** that pane is focused, and the Site Control Center opens for its page

### Requirement: Resizing the panes
A divider in the gap between the panes SHALL show the resize pointer and a faint grabber. Dragging it SHALL resize both panes, stopping when either pane's page would be narrower than about 210 points, as in Dia. The split SHALL keep the ratio, across tab switches and relaunches. A new split SHALL start with equal panes, and the divider SHALL snap to equal panes while it's dragged near the centre.

#### Scenario: Dragging the divider
- **WHEN** the user drags the divider of an equal split in a wide window 200 points toward the trailing edge
- **THEN** the leading pane widens and the trailing pane narrows by 200 points

#### Scenario: Past the limit
- **WHEN** the user keeps dragging toward the trailing edge
- **THEN** the trailing pane's page stops at about 210 points wide

#### Scenario: Snapping to the centre
- **WHEN** the user drags the divider to within about 12 points of the page area's centre
- **THEN** the panes become equal before the user lets go, and stay equal once the user does

#### Scenario: The grabber
- **WHEN** the pointer moves over the divider
- **THEN** the grabber fades to a darker colour, and back to faint once the pointer leaves

#### Scenario: Coming back to the split
- **WHEN** the user resized a split, selects another tab and then selects the split again
- **THEN** the split shows with the ratio it had

### Requirement: Panes in a narrow window
As the page area narrows, the panes SHALL keep their ratio until one page would be narrower than 210 points: that page SHALL keep them, taken from the wider pane. While the page area is too narrow for two such pages, the panes SHALL be equal. The split's ratio SHALL stay as the user chose it, and show again as the page area widens.

#### Scenario: Narrowing the window
- **WHEN** the user makes a window with a split at a 1:3 ratio narrower and narrower
- **THEN** the narrower page stops at 210 points while the wider one shrinks, and once that has 210 points too, both shrink together

#### Scenario: Widening it again
- **WHEN** the user then makes the window as wide as it was
- **THEN** the split shows at a 1:3 ratio

### Requirement: Centring the divider
Double-clicking the divider SHALL slide it to the centre in 0.2 seconds, without passing it, resizing the panes as it moves, and keep the panes equal. With Reduce Motion on, it SHALL be there at once.

#### Scenario: Double-clicking the divider
- **WHEN** the user double-clicks the divider of a split whose leading pane is wider
- **THEN** the divider slides to the centre, the panes resize with it, and they stay equal

### Requirement: Dragging a tab onto the page
Dragging a Today tab, pinned tab or favorite over the page SHALL turn the drag into a portrait card with the tab's favicon and title, as in Arc. While the page isn't split, the half under the pointer SHALL become a translucent drop zone with an accent border and, in its middle, a capsule that says "Add Left Split" or "Add Right Split", the page sliding to the other half, and moving across SHALL swap them. Dropping SHALL make a split with the tab in that half.

#### Scenario: Dropping on the trailing half
- **WHEN** the window shows "News" and the user drags the Today tab "Docs" over the trailing half of the page and drops it
- **THEN** the window shows a split of "News" and "Docs", "Docs" trailing and focused

#### Scenario: Moving across
- **WHEN** the user drags a tab over the trailing half and then over the leading half
- **THEN** the drop zone moves to the leading half and says "Add Left Split", and the page slides to the trailing half

#### Scenario: Leaving the page
- **WHEN** the user drags a tab over the page and then back over the sidebar
- **THEN** the drop zone closes, the page fills the page area again, and the drag shows the tab's row

### Requirement: Dragging a tab beside the sidebar
The first 40 points of the page area beside the docked sidebar SHALL offer no split, the drag staying as it is over the sidebar.

#### Scenario: Just past the sidebar's edge
- **WHEN** the user drags a tab from the docked sidebar 30 points into the page
- **THEN** the page stays where it is, the drag still shows the tab's row, and a drop there does nothing

### Requirement: The favicon on a dragged tab's card
The favicon on the card a tab dragged over the page turns into SHALL be drawn as a row's (`sidebar`, `A row's favicon`), for the card it lies on, white in Light Mode and dark grey in Dark Mode.

#### Scenario: A black glyph in Dark Mode
- **WHEN** the Mac is in Dark Mode and the user drags a tab whose favicon is a black shape on nothing over the page
- **THEN** the card shows the shape in white above the tab's title

### Requirement: Dragging a tab without a favicon
For a page without a favicon, the card a tab dragged over the page turns into SHALL show the square of a row without a favicon (`sidebar`, `A row without a favicon`), in the colour of the card's title.

#### Scenario: Over the page
- **WHEN** the user drags a tab whose page has no favicon from the sidebar over the page
- **THEN** the card shows the square above the tab's title

### Requirement: Dragging the tab the page shows
While the dragged tab is the one the page shows, the page SHALL show in its place the tab the window showed most recently before it that is neither in a split nor a Peek, as in Arc, and a drop SHALL split the two. A drag that leaves the page or ends elsewhere SHALL show the dragged tab again. With no such tab to show there SHALL be no drop zone, and a drop SHALL do nothing.

#### Scenario: Dropping the shown tab
- **WHEN** the window shows "Docs", having shown "News" before it, and the user drags the Today tab "Docs" over the trailing half of the page and drops it
- **THEN** the page shows "News" during the drag, and the drop makes a split of "News" and "Docs", "Docs" trailing

#### Scenario: No other tab
- **WHEN** the window's only tab is "Docs" and the user drags its row over the page and drops it
- **THEN** no drop zone shows, and nothing changes

### Requirement: Dropping on a split page
While the page is split, the pane under a dragged tab SHALL take the focused pane's ring, and its glow in Dark Mode, for as long as the tab is over it, with no drop zone. Dropping SHALL put the dropped tab in that pane, focused, and the tab it replaces SHALL leave the split with its page and become its own row directly below the split's row. Dropping a tab on the page where it already shows SHALL do nothing.

#### Scenario: Replacing a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the Today tab "Mail" on the trailing pane
- **THEN** the split shows "News" and "Mail", "Mail" focused, and "Docs" is its own row below the split's row

#### Scenario: The pane that would be replaced
- **WHEN** the window shows a split of "News", focused, and "Docs", and the user drags the favorite "Mail" over "Docs" and then back over the sidebar
- **THEN** the ring moves from "News" to "Docs", and then back to "News"

#### Scenario: A tab from the list
- **WHEN** the window shows a split of "News" and "Docs" and the user drags the row of the Today tab "Mail" over the pane of "Docs"
- **THEN** the split stays on the page through the press and the drag, the ring is on the pane of "Docs", and a drop there puts "Mail" in its place

#### Scenario: A tab already in the split
- **WHEN** the user drags the tab of the split's own row over the page
- **THEN** the focused pane keeps its ring, and a drop does nothing

### Requirement: Option+click opens a split
In a native window, Option+clicking a link SHALL open it in a new tab beside the page it was clicked in, as the trailing pane of a split, focused, instead of downloading it. Opening a link from a pinned tab or favorite whose page isn't in a split this way SHALL make a split, not a Peek, with a copy of its page as the leading pane ("A split with a pinned tab or favorite").

#### Scenario: A page that isn't split
- **WHEN** the window shows "News" alone and the user Option+clicks a link to `https://example.com/`
- **THEN** a split shows "News" leading and a new tab at `https://example.com/` trailing and focused, and nothing is downloaded

#### Scenario: A favorite
- **WHEN** the window shows the favorite "Mail" and the user Option+clicks a link to another site
- **THEN** the link opens in a Today split with a copy of "Mail", no Peek opens, and "Mail" keeps its page

### Requirement: Option+click in a split
While the page is split, Option+clicking a link in either pane SHALL load it in the other pane as a new navigation and focus that pane. No tab SHALL be created, and Back in that pane SHALL return to the page it showed before.

#### Scenario: Option+click in the leading pane
- **WHEN** a split shows "News" and "Docs" and the user Option+clicks a link to `https://example.com/` in "News"
- **THEN** the trailing pane shows `https://example.com/` and is focused, the sidebar has no new row, and Back in that pane returns to "Docs"'s page

#### Scenario: Option+click in the trailing pane
- **WHEN** the user Option+clicks a link in the trailing pane
- **THEN** the link loads in the leading pane

### Requirement: Option+click in a Peek
Option+clicking a link inside a Peek SHALL close the Peek and open the link as if it had been Option+clicked in the page of the Peek's parent tab: beside that page in a new split, or in the other pane of the split it's in. The link SHALL open only once the Peek has closed: when its page asks before it's left and the user stays, nothing SHALL open or navigate.

#### Scenario: A Peek whose page asks
- **WHEN** the user Option+clicks a link in a Peek whose page asks before it's left, and chooses to stay
- **THEN** the Peek stays, no split is made, and no page navigates

#### Scenario: A Peek over a page that isn't split
- **WHEN** a Peek is open over "News" and the user Option+clicks a link to `https://example.com/` in the Peek
- **THEN** the Peek closes, and a split shows "News" leading and a new tab at `https://example.com/` trailing and focused

#### Scenario: A Peek over a split
- **WHEN** a Peek is open over the leading pane of a split and the user Option+clicks a link in the Peek
- **THEN** the Peek closes, and the link loads in the trailing pane, focused

### Requirement: The link status names the split
While Option is held and the pointer rests on a link in a page, the link status (`browser-window`) SHALL read "Open <URL> in Split View", where Option+click opens it in a split. Pressing or releasing Option while the status shows SHALL update it at once.

#### Scenario: Holding Option over a link
- **WHEN** the pointer rests on a link to `https://example.com/` and the user holds Option
- **THEN** the link status reads "Open https://example.com/ in Split View"

#### Scenario: Releasing Option
- **WHEN** the user then releases Option
- **THEN** the link status reads `https://example.com/`

### Requirement: Link status in a split
While the page is split, the link status SHALL show at the bottom-leading corner of the pane holding the link.

#### Scenario: A link in the trailing pane
- **WHEN** the pointer rests on a link in the trailing pane
- **THEN** the link status shows at the trailing pane's bottom-leading corner

### Requirement: Open Link in Split View
A link's context menu SHALL offer Open Link in Split View, after Open Link in New Tab, which SHALL act as Option+click on that link.

#### Scenario: From the context menu
- **WHEN** the window shows "News" alone and the user chooses Open Link in Split View on a link
- **THEN** the link opens in a new tab as the trailing, focused pane of a split with "News"

### Requirement: The split button
The toolbar SHALL show a split button at its trailing end (`page-toolbar`), and a split's pane headers just before their close buttons (see "Pane headers"), as in Arc, with the tooltip "Split view". Its menu SHALL open below it on the press (`sidebar`, "A button while its menu or popover is open"). No split button SHALL show on a Peek's toolbar, nor while the toolbar preference is off and the page isn't split.

#### Scenario: The toolbar
- **WHEN** the toolbar shows a page that isn't split
- **THEN** the split button sits at its trailing end, with the site-controls button to its left

#### Scenario: Sidebar layout
- **WHEN** the toolbar preference is off, the page isn't split, and the pointer is over the URL field
- **THEN** no split button shows

#### Scenario: A Peek's toolbar
- **WHEN** a Peek is open with the toolbar shown
- **THEN** the Peek's toolbar shows no split button

### Requirement: The split button's menu on a single page
On a page that isn't split, the split button's menu SHALL offer the heading "Split with Tab", the Today tabs of the window's Space other than the shown tab and those in a split, in the sidebar's order, each with its favicon and title, a divider and New Tab, as in Dia. Choosing a tab SHALL make a split with it trailing and focused. The list SHALL have no cap, and SHALL scroll when long.

#### Scenario: Two other Today tabs
- **WHEN** the window shows "Mail" and the Space's Today tabs are "News", "Mail" and "Docs"
- **THEN** the menu offers "Split with Tab", "News", "Docs", a divider and New Tab

#### Scenario: A tab already in a split
- **WHEN** the window shows "Mail", and the Space's Today tabs are "Mail", "Plan" and a split of "News" and "Docs"
- **THEN** the menu offers "Split with Tab", "Plan", a divider and New Tab

#### Scenario: Choosing a tab
- **WHEN** the user chooses "Docs"
- **THEN** a split shows "Mail" leading and "Docs" trailing and focused, and the sidebar shows one row for both

### Requirement: Splitting with a new tab
New Tab in a Split with Tab menu, View › Add Split View (⌃⇧=) and the plus menu's New Split SHALL make a split of its target tab (see "The tab a new-tab split splits") and a new tab on the new tab page, trailing and focused, and open the command bar centred on the new pane, as in Arc. While the page is split, Add Split View and New Split SHALL show the toast "Cannot Add New Pane".

#### Scenario: Add Split View
- **WHEN** the window shows "News" alone and the user presses ⌃⇧=
- **THEN** a split shows "News" and a new tab page, the new tab trailing and focused, with the command bar centred on it

#### Scenario: Choosing a page
- **WHEN** the user presses ⌃⇧=, types `example.com` and presses Return
- **THEN** the trailing pane loads `example.com`, and its back button is disabled

#### Scenario: Esc
- **WHEN** the user presses ⌃⇧= and then Esc
- **THEN** the command bar closes, the new pane closes with it, and "News" shows alone, with no new tab listed

#### Scenario: Already split
- **WHEN** the page is split and the user presses ⌃⇧=
- **THEN** the toast "Cannot Add New Pane" shows, and the split doesn't change

### Requirement: The tab a new-tab split splits
New Tab in a tab's Split with Tab › context menu SHALL split that tab, whichever tab the window shows. View › Add Split View, New Split in the plus menu, New Tab in Tabs › Split with Tab › and New Tab in the split button's menu SHALL split the shown tab. In a window with no tab (`spaces`, "A window with no tab"), which has none to split, they SHALL be disabled.

#### Scenario: From another tab's menu
- **WHEN** the window shows "Mail" and the user chooses New Tab from the Split with Tab › menu of the Today tab "News"
- **THEN** the window shows a split of "News" and a new tab page, the new tab trailing and focused, and "Mail" isn't in a split

#### Scenario: From the menu bar
- **WHEN** the window shows "Mail" and the user chooses Tabs › Split with Tab › New Tab
- **THEN** the window shows a split of "Mail" and a new tab page

#### Scenario: No tab
- **WHEN** a window shows no tab
- **THEN** View › Add Split View and the plus menu's New Split are disabled, and ⌃⇧= makes no tab and no split

### Requirement: The split button's menu on a split
On a split page, a pane's split button SHALL open a menu offering Move Left and Move Right, a divider, Separate Tabs and Close This Tab, as in Dia. Move Left SHALL be disabled in the leading pane and Move Right in the trailing pane. Moving SHALL swap the panes, keeping the moved pane focused. Both panes SHALL slide to their new places in 0.2 seconds, the focused one over the other, or be there at once with Reduce Motion on.

#### Scenario: The leading pane's menu
- **WHEN** the user opens the split button's menu in the leading pane
- **THEN** it offers Move Left disabled, Move Right, a divider, Separate Tabs and Close This Tab

#### Scenario: Move Right
- **WHEN** the user chooses Move Right in the leading pane "News"
- **THEN** "News" slides over the other tab to the trailing pane, focused, and the other tab in the leading pane

### Requirement: Split with Tab in the menus
Tabs › Split with Tab › SHALL list the Today tabs as the split button's menu does, with New Tab, and SHALL be disabled while the page is split. The menus of a Today tab, pinned tab and favorite SHALL offer Split with Tab ›, listing the Space's Today tabs other than that tab and those in a split, in the sidebar's order, each with its favicon, then New Tab. Choosing one SHALL make a split of the menu's tab, leading, and the chosen tab, trailing and focused.

#### Scenario: From a tab's menu
- **WHEN** the user right-clicks the Today tab "News" and chooses Split with Tab › "Docs"
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused

#### Scenario: From the menu bar while split
- **WHEN** the page is split and the user opens the Tabs menu
- **THEN** Split with Tab is disabled

### Requirement: No Split with Tab for a tab already in a split
A Today tab's Split with Tab › SHALL be disabled, New Tab included, while that tab is already in a split. A pinned tab's or favorite's SHALL stay enabled whatever splits hold copies of its page.

#### Scenario: A Today tab in a split
- **WHEN** the Today tab "News" is in a split with "Docs" and the user opens the Tabs menu with the split shown
- **THEN** Split with Tab is disabled

#### Scenario: A favorite in a Today split
- **WHEN** a Today split holds a copy of the favorite "Mail" and the user right-clicks "Mail"'s tile
- **THEN** Split with Tab is enabled

### Requirement: Closing a pane
Each pane's × in its header, Close This Tab in its split menu, Cmd+W and View › Close Split Pane (⌃⇧−) on the focused pane SHALL close that pane's tab only, with its leave-page confirmation. The other tab SHALL then show alone, active, in the split's place in the sidebar. A pane of a pinned or favorited split SHALL close as "Closing a pane of a pinned split" says, except by Cmd+W, which SHALL close both its pages and keep the item, as its − does, as in Arc.

#### Scenario: × on a pane
- **WHEN** a split shows "News" and "Docs" and the user clicks × in the "Docs" pane's header
- **THEN** "Docs" closes, and "News" shows alone, active, in the split's place in the list

#### Scenario: A page that asks before it's left
- **WHEN** the pane's page asks before it's left and the user chooses to stay
- **THEN** the split stays as it was

#### Scenario: Cmd+W in a pinned split
- **WHEN** a pinned split of "Mail" and "Calendar" shows, "Calendar" focused, and the user presses Cmd+W
- **THEN** both pages close, and the pinned split stays in its place with both its pins

### Requirement: Separating a split
Separate Tabs, in a pane's split menu, the split row's menu and View, SHALL end the split and keep both tabs with their pages, as two rows in the split's place, in pane order. The window SHALL show the tab of the focused pane alone.

#### Scenario: Separate Tabs
- **WHEN** a split shows "News" leading and "Docs" trailing and focused, and the user chooses Separate Tabs
- **THEN** the sidebar lists "News" and then "Docs" where the split's row was, and the window shows "Docs" alone

### Requirement: The split row
In the sidebar, a split SHALL show as one row with a chip per tab, in pane order, each with the tab's favicon and title (or custom name), truncated to share the row, as in Arc. The chips SHALL be 4 points apart. While the split isn't selected, a thin divider SHALL separate them, in that gap. While it's selected, the row SHALL be highlighted and each chip SHALL show as its own grey pill, in the same place as before, as in Arc.

#### Scenario: A split in Today
- **WHEN** a Space has the Today tabs "Mail" and a split of "News" and "Docs"
- **THEN** the sidebar lists "Mail" and one row holding a "News" chip and a "Docs" chip

#### Scenario: Selecting it
- **WHEN** the user selects that split
- **THEN** the row is highlighted, each chip is a grey pill, and neither chip moves

#### Scenario: The selected split
- **WHEN** the window shows the split
- **THEN** its row is highlighted, and each chip is a grey pill on it

### Requirement: Selecting the split row
Clicking anywhere on a split's row, named or not, SHALL show the split with the pane focused last focused, after a relaunch too. A pinned or favorited split SHALL keep that pane once its pages have closed, and through Move Left and Move Right. A split with no pane focused last SHALL show with its leading pane focused. A chip SHALL NOT be selected on its own. A favorited split's tile and a split's row in a folder's popover (`tab-folders`) SHALL do the same.

#### Scenario: Clicking a chip
- **WHEN** a split of "News" and "Docs" was last focused on "Docs", another tab is shown, and the user clicks the "News" chip
- **THEN** the window shows the split with "Docs" focused

#### Scenario: A pinned split that isn't open
- **WHEN** the pinned split of "News" and "Docs" was focused on "Docs" as its pages closed, and the user clicks the "News" chip, after a relaunch or not
- **THEN** both pages open, with "Docs" focused

#### Scenario: A pinned split never opened
- **WHEN** an imported pinned split of "News" and "Docs" hasn't been opened, and the user clicks the "Docs" chip
- **THEN** both pages open, with "News" focused

#### Scenario: Its panes swapped
- **WHEN** a pinned split of "News" and "Docs" is focused on "Docs", the user chooses Move Left on "Docs", closes both pages with Cmd+W and clicks the split's row
- **THEN** both pages open, with "Docs", now leading, focused

#### Scenario: After a relaunch
- **WHEN** the split was last focused on "Docs", and the user quits, relaunches and clicks its row
- **THEN** the window shows the split with "Docs" focused

### Requirement: Closing a page from its row
Hovering a Today split's row while the split is selected SHALL show a close button at the trailing end of each chip, with the tooltip "Close tab", and ⌘W on the focused pane's chip, as in Arc. Each SHALL close its chip's tab only, as the pane's × does (see "Closing a pane"). Hovering one that isn't selected SHALL show one × at the row's trailing end instead, "Close Split View", which closes both its tabs, and its chips SHALL keep their divider and show no × of their own.

#### Scenario: Closing one chip
- **WHEN** a Today split shows "News" and "Docs" and the user hovers its row and clicks the "Docs" chip's ×
- **THEN** "Docs" closes, and "News" shows alone, in the split's place in the list

#### Scenario: Hovering the row
- **WHEN** the window shows the split and the user hovers either chip of its row
- **THEN** both the "News" chip and the "Docs" chip show a ×, and the row's end shows none

#### Scenario: Hovering a split that isn't selected
- **WHEN** the window shows another tab and the user hovers the split's row
- **THEN** the row shows one × at its trailing end and none on its chips, and clicking it closes "News" and "Docs"

### Requirement: The split row's menu
Right-clicking a split's row SHALL open one menu for the whole split, as in Arc, the same wherever the row is clicked. A Today split's SHALL offer, with a divider between each group: Separate Tabs, Pin Tab and Rename…, which names the split ("Naming a split"); the heading "Tabs" and a submenu per page; Duplicate and Move to › (`spaces`); Close Split View and Close Tabs Below. Items a tab's menu leaves out in incognito, guest and blank windows (`sidebar`, "Today tab menu") SHALL be left out too.

#### Scenario: Copy Link
- **WHEN** the user chooses "Docs" › Copy Link from that menu
- **THEN** the URL of "Docs" is copied

#### Scenario: Rename…
- **WHEN** the user chooses Rename… from that menu
- **THEN** the split's row turns into a field naming the split, and "Docs" keeps its title

#### Scenario: The same menu on either chip
- **WHEN** the user right-clicks the "News" chip instead
- **THEN** the menu is the same

#### Scenario: A Today split's menu
- **WHEN** the user right-clicks the "Docs" chip of a Today split of "News" and "Docs"
- **THEN** the menu offers Separate Tabs, Pin Tab, Rename…, a divider, the heading "Tabs", "News" ›, "Docs" ›, a divider, Duplicate, Move to, a divider, Close Split View and Close Tabs Below

#### Scenario: In an incognito window
- **WHEN** the user right-clicks a split's row in an incognito window
- **THEN** the menu offers Separate Tabs, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, a divider, Close Split View and Close Tabs Below

### Requirement: Dragging a split row
Dragging a split row SHALL move the whole split: within Today, into the pinned section, into, within and out of a folder (`tab-folders`), into the favorites, onto the Space header, and to another Space or window, as dragging a tab row does. A split row SHALL make no drop zone over the page. Chips SHALL NOT be dragged out of the row on their own.

#### Scenario: Reordering
- **WHEN** the user drags a split row above the first Today tab
- **THEN** the split is first in Today

#### Scenario: Into a folder
- **WHEN** the user drops a Today split row on the folder "Work"
- **THEN** the split is pinned as the first item of "Work", as one row

### Requirement: Tab commands treat a split as one row
The tab commands of `spaces` (Next Tab, Previous Tab, Cmd+1 to Cmd+9, Close Tabs Below, and Ctrl+Shift+PageDown and PageUp) SHALL count a split as one row, and the switcher (`tab-switcher`) SHALL count it as one tab. Selecting it SHALL show the split as clicking its row does.

#### Scenario: Next Tab
- **WHEN** Today lists "Mail", a split, and "Docs", "Mail" is shown, and the user presses Opt+Cmd+Down twice
- **THEN** the window shows the split and then "Docs"

#### Scenario: Ctrl+Tab
- **WHEN** the window showed a split and then "Docs", and the user presses Ctrl+Tab
- **THEN** the window shows the split, with the pane focused last focused

### Requirement: A split moves as one
Moving a split to another Space, showing it in another window, closing its window and Clear Today SHALL treat both tabs as one: they SHALL stay a split, with their order and ratio, and never show in two windows at once.

#### Scenario: Move to a Space
- **WHEN** the user chooses Move to › "Work" on a split row
- **THEN** both tabs move to the top of "Work"'s Today tabs as one split

#### Scenario: Another window
- **WHEN** two windows show the same Space and the user clicks a split row in the second
- **THEN** the split moves to the second window, both panes, and the first window shows another tab

### Requirement: Splits after a relaunch
Splits SHALL come back after a relaunch, when the last window is reopened after it closed (`spaces`, "Closing a window keeps its tabs") and after a crash, as splits of the same tabs, in the same order and place, with their ratio and focused pane. When the last window closed, only Today splits SHALL come back open: a pinned or favorite split SHALL come back not open. A Today split saved with a pinned tab's or favorite's own page, as earlier versions made, SHALL come back separated.

#### Scenario: Relaunch
- **WHEN** the user quits with a split of "News" and "Docs" at a 2:1 ratio and relaunches
- **THEN** the sidebar shows the split's row in its place, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: Reopening the last window
- **WHEN** the last window closes with a Today split of "News" and "Docs" at a 2:1 ratio, and the user reopens it
- **THEN** the sidebar shows the split's row in its place, once, and selecting it shows "News" and "Docs" at a 2:1 ratio

#### Scenario: A split with a favorite
- **WHEN** an earlier version quit with a Today split of "News" and the favorite "Mail"'s own page, and this version launches
- **THEN** "News" is a Today row in the split's place, not a split, and "Mail"'s page is open with its tile

#### Scenario: A pinned split
- **WHEN** the last window closes with a pinned split open, and the user reopens it
- **THEN** the pinned split's row is listed, not open, and selecting it opens both its pages

### Requirement: Peeks in a split
Shift+clicking a link in either pane SHALL open a Peek of that pane's tab, centred over the whole page area, with only that pane shrinking and washing out behind it, as `peek` describes, and its focus ring fading out, as in Arc. Closing it SHALL show the split as it was. Showing another tab and then the split again SHALL show the Peek again.

#### Scenario: A Peek from the trailing pane
- **WHEN** a split shows "News" and "Docs" and the user Shift+clicks a link in "Docs"
- **THEN** a Peek opens centred on the page area, "Docs"'s pane shrinks and washes out behind it without its ring, and "News"'s pane doesn't change

#### Scenario: Coming back to it
- **WHEN** a Peek is open on either pane, and the user selects another tab and then clicks either chip of the split's row
- **THEN** the split shows with the Peek over the same pane

#### Scenario: Closing it
- **WHEN** the user presses Esc
- **THEN** the Peek closes and the split shows as before

### Requirement: Open in Split View from a Peek
A Peek's Open in Split View button SHALL turn the Peek into a normal tab in a split with its parent, trailing and focused, keeping its page and history. While the parent is a pinned tab's or favorite's page, the leading pane SHALL be a copy of it ("A split with a pinned tab or favorite"), and the parent SHALL stay with its pinned tab or favorite, without the Peek. While the parent is already in a split, the button SHALL NOT show, since a split holds two tabs.

#### Scenario: From a single page
- **WHEN** a Peek is open on "News", which isn't split, and the user clicks Open in Split View
- **THEN** a split shows "News" leading and the Peek's page trailing and focused

#### Scenario: From a favorite's Peek
- **WHEN** a Peek is open on the favorite "Mail" and the user clicks Open in Split View
- **THEN** a Today split shows a copy of "Mail" leading and the Peek's page trailing and focused, and "Mail" keeps its page, with no Peek

#### Scenario: From a split
- **WHEN** a Peek is open on the leading pane "News" of a split with "Docs"
- **THEN** the Peek shows Close and Expand only

### Requirement: A split with a pinned tab or favorite
A pinned tab's or favorite's page SHALL never be a pane of a Today split, as in Arc. Whatever makes a split with a pinned tab or favorite, except a drop on a pinned tab's row ("Dropping a tab on a pinned tab's row"), SHALL put a copy of its page there instead: a new Today tab, made as Duplicate makes one (`pinned-tabs`), or opened at the pinned URL of a page that isn't open, which SHALL stay so. A pinned or favorited split ("Pinning a split") SHALL keep its two pages as its own.

#### Scenario: Dragging a favorite onto the page
- **WHEN** the window shows the Today tab "News" and the user drops the favorite "Mail", whose page is open, on the page's trailing half
- **THEN** a split row of "News" and a copy of "Mail" shows in "News"'s place in Today, and "Mail"'s tile stays in the grid with its page open, not selected

#### Scenario: Option+clicking a link in a pinned tab
- **WHEN** the window shows the pinned tab "Mail" and the user Option+clicks a link in it
- **THEN** the window shows a split of a copy of "Mail" and the link's page, as the first row of Today, highlighted, and "Mail"'s row in the pinned section isn't highlighted

#### Scenario: Separating
- **WHEN** the user chooses Separate Tabs on a split of "News" and a copy of the favorite "Mail"
- **THEN** "News" and the copy are two Today rows, and "Mail"'s tile keeps its page

#### Scenario: A pinned tab whose page isn't open
- **WHEN** the user drops the pinned tab "Docs", whose page isn't open, on the page's trailing half
- **THEN** the trailing pane shows a new Today tab at "Docs"'s pinned URL, and "Docs" stays not open

### Requirement: Pinning a split
Pin Tab (Cmd+D) on a split, Pin Tab in its row's menu, and dragging its row into the pinned section SHALL pin the split as one item, keeping its pages, ratio and selection. Move to › Favorites, in its row's menu and in the Tabs menu, and dragging it onto the favorites SHALL make it one favorite. Tabs › Unpin Tab (Cmd+D) and dragging it below the divider SHALL make it a Today split again.

#### Scenario: Dragging a split over the favorites
- **WHEN** the user drags a split's row over the favorites
- **THEN** the drag shows the tile it would become, a segment per page with its icon, as "The favorite split tile" describes

#### Scenario: Cmd+D on a split
- **WHEN** the window shows a Today split of "News" and "Docs" and the user presses Cmd+D
- **THEN** the split is the last item of the pinned section, as one row, and stays shown

#### Scenario: Unpinning
- **WHEN** the window shows a pinned split and the user presses Cmd+D
- **THEN** it becomes the first Today row, still a split

### Requirement: The pinned split row
A pinned split SHALL show in the pinned section as a split row, with the titles each page had when last open. Hovering the selected pinned split SHALL show a − button, "Close and Keep Pinned", that closes both pages and keeps the row. Hovering one that isn't selected, its pages open or not, SHALL show ×, "Remove Pin", which removes it and closes its open pages, and Restore Last Closed Tab SHALL bring it back.

#### Scenario: Close and Keep Pinned
- **WHEN** the window shows a pinned split and the user clicks its −
- **THEN** both pages close, the row stays in place, and the next tab shows as `spaces` defines

#### Scenario: Selecting it again
- **WHEN** the user then clicks the row
- **THEN** both pinned URLs load, as a split with its ratio

#### Scenario: Closing one that isn't selected
- **WHEN** the pages of a pinned split are open, the window shows another tab, and the user clicks the split's ×
- **THEN** both pages close, the split leaves the pinned section, and the window keeps its tab

### Requirement: The pinned split's row as its pages close
As the − on a pinned split's row is clicked, the row, named or not, SHALL jump to 90 % of its size about its centre and spring back without a bounce in about a quarter of a second, which shows that it stays. With Reduce Motion on, it SHALL keep its size.

#### Scenario: Clicking −
- **WHEN** the window shows a pinned split and the user clicks its −
- **THEN** the row jumps smaller and springs back, in its place

#### Scenario: Clicking ×
- **WHEN** the user clicks × on a pinned split that isn't selected
- **THEN** the row goes without a jump

### Requirement: Pages of a pinned split
A pinned or favorited split SHALL keep a pinned URL for each page. Selecting it SHALL open each page that isn't open, as a split. Its row or tile SHALL show no "/" and offer no Back to Pinned URL; a double-click on a favorited split's tile goes back to it ("Clicking the favorite split tile").

#### Scenario: Navigated away
- **WHEN** the "Mail" pane of a pinned split follows a link to another page of its site
- **THEN** the row shows the new page's icon and title in its chip, with no "/", and Tabs › Back to Pinned URL is disabled

### Requirement: Closing a pane of a pinned split
Closing one pane of a pinned or favorited split SHALL take that page out of the item, as in Arc: the item SHALL become a pinned tab, or a favorite, of the other page, in the split's place, showing that page alone. Restore Last Closed Tab SHALL bring the closed page back into the item as a split, with its pinned URL and the ratio.

#### Scenario: Closing one pane
- **WHEN** a pinned split of "Mail" and "Calendar" shows and the user closes the "Calendar" pane
- **THEN** "Mail" shows alone, as a pinned tab in the split's place, and the pinned section has no "Calendar"

#### Scenario: Restoring the closed pane
- **WHEN** the user then chooses Restore Last Closed Tab
- **THEN** the pinned split of "Mail" and "Calendar" is back in its place, shown with its ratio

### Requirement: The favorite split tile
A favorited split SHALL take one tile in the favorites grid, divided into a segment per page by a thin line, each segment with its page's icon centred, as in Arc. While the window shows it, the tile SHALL turn white in Light Mode, or light grey in Dark Mode, with a 2-point ring that blends from the colour of the leading page's own ring to the trailing page's (`favorites`, "The shown favorite's ring and shadow").

#### Scenario: Not shown
- **WHEN** a profile's favorites are a split of "Verge" and "Ars" and the single favorite "Wikipedia"
- **THEN** the grid shows two tiles, the first divided into a "Verge" and an "Ars" segment

#### Scenario: Shown
- **WHEN** the window shows the favorited split
- **THEN** its tile is white with a ring blending from "Verge"'s colour to "Ars"'s

### Requirement: Separating a pinned or favorited split
Separate Tabs on a pinned split SHALL leave two pinned tabs in its place, in pane order. On a favorited split, it SHALL leave two favorites in its place. Each SHALL keep its pinned URL, name and page.

#### Scenario: A pinned split
- **WHEN** the pinned section lists "Mail", a pinned split of "News" and "Docs", and "Plan", and the user chooses Separate Tabs on the split
- **THEN** the pinned section lists "Mail", "News", "Docs" and "Plan"

#### Scenario: A favorited split
- **WHEN** the user chooses Separate Tabs on a favorited split of "Verge" and "Ars"
- **THEN** "Verge" and "Ars" are two favorites in its place in the grid

### Requirement: Pinned splits after a relaunch
Pinned and favorited splits SHALL come back after every relaunch, in their place, with each page's pinned URL, name and ratio. A page open when Clair quit SHALL come back open.

#### Scenario: Relaunch
- **WHEN** the user quits with a pinned split whose pages were closed, and relaunches
- **THEN** the pinned section lists the split row in its place, and selecting it opens both pinned URLs as a split

### Requirement: Splits in private windows
Incognito, guest and blank windows SHALL support splits as other windows do, without the pin and favorite items.

#### Scenario: Incognito
- **WHEN** the user Option+clicks a link in an incognito window
- **THEN** the link opens as the trailing pane of a split in that window

### Requirement: Dropping a tab on a tab's row
A Today tab, pinned tab or favorite dropped on the middle of another Today tab's row, once the drag has rested there ("Resting on a tab's row"), SHALL make a split of the two, shown in the window with the dropped tab focused. The dropped tab SHALL be the leading pane when the pointer is in the leading half of the sidebar, and the trailing pane otherwise. The split's row SHALL take the place of the row the tab was dropped on. A drop near the row's top or bottom edge SHALL reorder as before.

#### Scenario: On the trailing half
- **WHEN** the user drops the Today tab "Docs" on the middle of the row of the Today tab "News", in the trailing half of the sidebar
- **THEN** the window shows a split of "News" leading and "Docs" trailing and focused, and Today lists one split row for both, where "News" was

#### Scenario: On the leading half
- **WHEN** the user drops "Docs" on the middle of the row of "News", in the leading half of the sidebar
- **THEN** the window shows a split of "Docs" leading and focused and "News" trailing

#### Scenario: From above or below
- **WHEN** Today lists "Docs", "Blog" and "News", and the user drops "Docs" on the middle of the row of "News"
- **THEN** Today lists "Blog" and then the split, whichever of its tabs was opened first

#### Scenario: The row's edge
- **WHEN** the user drops "Docs" on the top edge of the row of "News"
- **THEN** "Docs" is listed just above "News", and no split is made

### Requirement: Dropping a tab on a pinned tab's row
A Today tab dropped on the middle of a pinned tab's row, once the drag has rested there, SHALL make a pinned split of the two ("The pinned split row") in the pinned tab's place, in the section or in a folder, with the dropped tab focused, on the pointer's side. The pinned tab SHALL keep its pinned URL, its name and its page, which opens if it's closed. When the dropped tab can't be pinned, the drop SHALL make a Today split with a copy of the pinned tab's page, which stays as it was.

#### Scenario: A closed pinned tab
- **WHEN** the pinned section lists "News", "Mail", whose page is closed, and "Wiki", and the user drops the Today tab "Docs" on the middle of the row of "Mail", in the trailing half of the sidebar
- **THEN** the section lists "News", a pinned split of "Mail" and "Docs", and "Wiki", the window shows the split with "Docs" trailing and focused, and Today no longer lists "Docs"

#### Scenario: In a folder
- **WHEN** the user drops "Docs" on the middle of the row of "Spec", second in the open folder "Work"
- **THEN** the pinned split of the two is second in "Work"

#### Scenario: Away from its pinned URL
- **WHEN** the page of "Mail" is away from its pinned URL, and the user drops "Docs" on the middle of its row
- **THEN** the split shows that page, and Close and Keep Pinned and a click on its row load the pinned URL again

#### Scenario: A page that can't be pinned
- **WHEN** the user drops a tab at `about:blank` on the middle of the row of "Mail"
- **THEN** a Today split of the tab and a copy of "Mail" shows, and "Mail" keeps its row

### Requirement: Resting on a tab's row
A drag SHALL make a split, and show it, only once it has rested on the middle of one row for 0.2 seconds. Until then, and again after it leaves the middle, the middle SHALL be the nearer place between rows, with the insertion line.

#### Scenario: Passing over rows
- **WHEN** the user drags a tab down the list without stopping and drops it on the lower half of the row of "News"
- **THEN** no row showed a split, and the tab is just below "News"

#### Scenario: Resting
- **WHEN** the user holds the drag on the middle of the row of "News" for 0.2 seconds
- **THEN** the insertion line goes and the row shows the split

### Requirement: The split preview while dragging
While a drag would make a split, the row SHALL show the split it would become: on the pointer's side a slot in the text's colour at 35 %, and on the other the row's tab, faint, 4 pt apart. The slot SHALL fade in and the row's tab slide from the leading half to its own, in 0.15 seconds. Moving the pointer across the sidebar's middle SHALL slide the two into each other's places, as fast. With Reduce Motion on, both SHALL change at once. No insertion line or band SHALL show.

#### Scenario: Over the leading half
- **WHEN** the user drags the Today tab "Docs" over the middle of the row of "News", in the leading half of the sidebar
- **THEN** once it has rested there, the row shows a slot leading and a faint "News" chip trailing

#### Scenario: Moving across
- **WHEN** the user then moves the pointer to the trailing half of the sidebar
- **THEN** the slot slides to the trailing half and the "News" chip to the leading one

#### Scenario: Leaving the middle
- **WHEN** the user moves the pointer to the row's top edge
- **THEN** the row is as it was, and the insertion line shows above it

### Requirement: Rows that take no split drop
A drop on the middle of a tab's or a split's row SHALL make no split, and SHALL go to the nearer place between rows instead, when the row is a split's, when either tab is already in a split, when the dragged row is a split's or a folder, when a pinned tab or favorite is dropped on a pinned tab's row, and when a tab is dropped on its own row. A folder's row never makes a split: `tab-folders` says where a drop on it goes.

#### Scenario: Onto a split's row
- **WHEN** the user drags the Today tab "Docs" over the middle of a split's row
- **THEN** no preview shows, and the insertion line shows above or below the row

#### Scenario: A folder
- **WHEN** the user drags the folder "Trip" over the middle of a pinned tab's row
- **THEN** no preview shows, and dropping it reorders the folder

#### Scenario: A pinned tab on a pinned tab
- **WHEN** the user drops the pinned tab "Mail" on the middle of the row of the pinned tab "Docs"
- **THEN** "Mail" is reordered beside "Docs", and no split is made

### Requirement: Pane headers in a narrow pane
A pane too narrow for its header SHALL leave out more than `page-toolbar` does. Once its host has been cut short, with an ellipsis, down to no room, the host SHALL be hidden, and then its buttons SHALL go too, from the host outwards, × last, each whole or not shown, never cut or overlapping. Each SHALL return as the pane widens. The panes SHALL share the width meanwhile as "Panes in a narrow window" says.

#### Scenario: A small pane in a small window
- **WHEN** the user drags a split's divider in a wide window until the trailing pane is at its narrowest, and then drags the window down to its smallest size
- **THEN** the panes become equal, each header shows only the buttons that fit whole, × the last of them to go, and no button of either header is cut or overlaps another

#### Scenario: Widening again
- **WHEN** the user then widens the window
- **THEN** each header gets its buttons back as they fit, × first and the one nearest the host last; only once all of them are back does its host return, cut short until it has room; and last come the controls `page-toolbar` leaves out

### Requirement: Naming a split
Rename… in a split row's menu SHALL name the split as a whole, as in Arc, whichever chip was right-clicked, and SHALL NOT rename its tabs. The row SHALL turn into the named split's row, its title a field as "Renaming a row in place" (`tab-names`) describes, holding the split's name, or "2 Tabs" while it has none, selected, with the placeholder "Title". Keeping "2 Tabs" unchanged SHALL leave the split without a name. Double-clicking a split's row SHALL NOT rename it, as in Arc.

#### Scenario: Naming a split
- **WHEN** the user right-clicks the "Docs" chip of a Today split of "News" and "Docs", chooses Rename…, types "Reading" and presses Return
- **THEN** the split's row reads "Reading", with no chips, and the tabs are still "News" and "Docs"

#### Scenario: Keeping the suggested name
- **WHEN** the user chooses Rename… on an unnamed split and presses Return without typing
- **THEN** the row shows its chips again, and the split has no name

### Requirement: Clearing a split's name
Keeping an empty name SHALL remove the split's name, and its row SHALL show its chips again.

#### Scenario: Clearing the name
- **WHEN** the user chooses Rename… on the split named "Reading", deletes the whole name and presses Return
- **THEN** the row shows a "News" chip and a "Docs" chip again

### Requirement: The named split's row
A named split SHALL show, in Today and in the pinned section, as one row in place of its chips: a badge with the number of its tabs where a tab's favicon is, and its name, as in Arc. Hovering a named Today split SHALL show one ×, "Close Split View", which closes both its tabs, selected or not; a pinned one SHALL show the − or × of "The pinned split row". Its menu SHALL be the split's ("The split row's menu").

#### Scenario: A named split
- **WHEN** a Space's Today tabs are "Mail" and a split of "News" and "Docs" named "Reading"
- **THEN** the sidebar lists "Mail" and one row with a badge reading "2" and "Reading"

#### Scenario: Closing it
- **WHEN** the user hovers that row and clicks its ×
- **THEN** "News" and "Docs" both close

### Requirement: A split's name lasts
A split's name SHALL last through pinning, unpinning, Move to ›, showing it in another window and relaunches that restore the split. Separate Tabs SHALL drop it.

#### Scenario: Pinning a named split
- **WHEN** the user drags the split named "Reading" into the pinned section
- **THEN** the pinned section shows one row reading "Reading" with its badge

#### Scenario: Relaunch
- **WHEN** the user quits with a Today split named "Reading" and relaunches with tabs restored
- **THEN** the split's row reads "Reading"

#### Scenario: Separating
- **WHEN** the user chooses Separate Tabs on the split named "Reading" and makes a split of the same two tabs again
- **THEN** the new split has no name

### Requirement: Recording dot on a split
A split's row SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) in the chip of each page that uses the camera or the microphone, as in Arc: at the chip's leading end, with its favicon and title 6 points after the dot, placed at once without sliding. The chip of a page that's shared SHALL show the ring of "Ring on a shared tab's row" (`sidebar`). A favorited split's tile SHALL show no dot or ring, as in Arc, and neither SHALL a named split's row.

#### Scenario: One pane in a call
- **WHEN** the trailing page of a split in Today uses the camera and the leading page doesn't
- **THEN** the row's trailing chip shows the dot left of its favicon, and the leading chip shows none

#### Scenario: One pane shared
- **WHEN** a call shares the leading page of a split
- **THEN** the row's leading chip has the yellow ring and no dot, and the trailing chip has neither

#### Scenario: A favorited split
- **WHEN** the leading page of a favorited split uses the microphone
- **THEN** its tile shows no dot

#### Scenario: A named split
- **WHEN** a page of the split named "Reading" uses the camera and the microphone
- **THEN** its row shows its badge and "Reading", and no dot

### Requirement: Room for the pinned split row's button
The − or × of a pinned split's row SHALL take its room from the trailing chip alone, as in Arc: the leading chip SHALL keep its place and its width, and the trailing chip its leading edge.

#### Scenario: The button's room
- **WHEN** the pointer comes over a pinned split's row
- **THEN** the leading chip doesn't move or narrow, and the trailing chip ends before the button

#### Scenario: The button's room in a narrow sidebar
- **WHEN** the pointer comes over a pinned split's row in a sidebar 180 points wide while the trailing page uses the camera
- **THEN** the trailing chip shows its recording dot and favicon without a title, and the leading chip shows its title as before

### Requirement: A chip without room for its title
A split's chip with no room after its favicon for an ellipsis SHALL show no title, as in Arc, rather than a cut one. Its recording dot and its favicon SHALL keep their places.

#### Scenario: Only the dot and the favicon fit
- **WHEN** a chip is only as wide as its recording dot, its favicon and its padding
- **THEN** it shows the dot and the favicon, and neither a title nor an ellipsis

#### Scenario: Room again
- **WHEN** the chip then widens enough for a letter and an ellipsis
- **THEN** it shows its title, cut short

### Requirement: Ways of splitting a pinned tab or favorite
Each of these SHALL make a split with a copy of a pinned tab's or favorite's page ("A split with a pinned tab or favorite") outside a split: Option+click or Open Link in Split View in its page, Split with Tab › and Add Split View, dragging it onto the page or a pane, a drop of it on a Today tab's row, Option+click on a favorite's tile, and its Peek's Open in Split View. The split's row SHALL take the place of the Today tab it was made with, or else be Today's first.

#### Scenario: Open Link in Split View
- **WHEN** the window shows the favorite "Mail" and the user chooses Open Link in Split View on a link in it
- **THEN** a split of a copy of "Mail" and the link's page is the first row of Today

#### Scenario: Onto a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the pinned tab "Mail" on the trailing pane
- **THEN** the split shows "News" and a copy of "Mail", "Docs" is its own row below, and "Mail" stays pinned with its page

### Requirement: The pinned tab or favorite after a split
After a split is made with a copy of its page, the pinned tab's row or favorite's tile SHALL stay in its place with its own page, not selected, and selecting it SHALL show that page alone. Closing a pane of the split, closing the split or separating it SHALL leave the pinned tab or favorite as it was.

#### Scenario: Selecting the pinned tab again
- **WHEN** a split shows a copy of the pinned tab "Mail" and a link's page, and the user clicks "Mail"'s row in the pinned section
- **THEN** the window shows "Mail"'s page alone, its row is highlighted, and the split's row isn't

#### Scenario: Closing the split
- **WHEN** the user closes both tabs of a split made with a copy of the favorite "Mail"
- **THEN** "Mail"'s page stays open with its tile

### Requirement: The menu of a pinned or favorited split
A pinned split's row SHALL have the split's menu ("The split row's menu") with no Pin Tab, and with Remove Pin alone in its last group. A favorited split's tile SHALL have it with Remove Favorite there, and no Move to ›. The items SHALL be the same whether or not the pages are open. Remove Pin and Remove Favorite SHALL remove the split and close its pages, as the × of "The pinned split row" does.

#### Scenario: A pinned split
- **WHEN** the user right-clicks a pinned split whose pages are open
- **THEN** the menu offers Separate Tabs, Rename…, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, Move to, a divider and Remove Pin

#### Scenario: A pinned split whose pages are closed
- **WHEN** the user right-clicks a pinned split whose pages aren't open
- **THEN** the menu offers the same items

#### Scenario: A favorited split
- **WHEN** the user right-clicks either segment of a favorited split's tile
- **THEN** the menu offers Separate Tabs, Rename…, a divider, the heading "Tabs", a submenu per page, a divider, Duplicate, a divider and Remove Favorite

#### Scenario: Remove Pin
- **WHEN** the user chooses Remove Pin on a pinned split of "News" and "Docs" whose pages are open
- **THEN** both pages close, and neither is in the pinned section or in Today

#### Scenario: Bringing it back
- **WHEN** the user then chooses Restore Last Closed Tab
- **THEN** the split is pinned again in its place

### Requirement: How a split's menu shows its pages
The page submenus of a split's menu SHALL be under a heading, "Tabs", which can't be chosen, as Dia heads a list of tabs in a menu. Each SHALL show the page's icon beside its title. A title of more than 25 characters SHALL be cut to its first 25, with an ellipsis.

#### Scenario: A long title
- **WHEN** the user opens the menu of a split whose first page is titled "Test Page With Really Long Title"
- **THEN** the first submenu under "Tabs" reads "Test Page With Really Lon…", beside the page's icon

#### Scenario: A title of 25 characters
- **WHEN** a page's title has exactly 25 characters
- **THEN** its submenu shows the whole title, with no ellipsis

### Requirement: A page's submenu in the split's menu
The split's menu SHALL hold one submenu per page, in pane order, titled with the page's title or custom name, as its chip shows it. Each SHALL offer Copy Link, Duplicate, and Mute or Unmute, acting on that page as the same items of its tab's menu do. For a page of a pinned or favorited split that isn't open, Copy Link SHALL copy its pinned URL.

#### Scenario: Muting one page
- **WHEN** the user chooses "Docs" › Mute in the menu of a split of "News" and "Docs"
- **THEN** "Docs" is muted, and "News" isn't

#### Scenario: Duplicating one page
- **WHEN** the user chooses "Docs" › Duplicate
- **THEN** a copy of "Docs" opens as a Today tab of its own, and the split keeps its two pages

### Requirement: Duplicating a split
Duplicate in the split's menu SHALL open a copy of each page as a new Today split, in the same pane order and with the same ratio, with the split's name and each page's custom name and icon, and show it. It SHALL be the row directly below a Today split, and the first row of Today for a pinned or favorited split, which SHALL stay as it was.

#### Scenario: A Today split
- **WHEN** the user chooses Duplicate on a Today split of "News" and "Docs" at a 2:1 ratio
- **THEN** a second split of "News" and "Docs" at a 2:1 ratio is the row below it, and the window shows it

#### Scenario: A pinned split
- **WHEN** the user chooses Duplicate on a pinned split of "Mail" and "Calendar"
- **THEN** a Today split of copies of "Mail" and "Calendar" is the first row of Today, and the pinned split stays pinned

#### Scenario: A named split
- **WHEN** the user chooses Duplicate on a split named "Morning" whose first page has the icon 🗞️
- **THEN** the new split is named "Morning" too, and its first page has the icon 🗞️

#### Scenario: Renaming the copy
- **WHEN** the user then renames the new split "Evening"
- **THEN** the first split is still named "Morning"

### Requirement: Closing a split from its menu or with a middle-click
Close Split View in a Today split's menu, and a middle-click anywhere on a split's row, selected or not, SHALL close both its tabs, each with its leave-page confirmation. A pinned or favorited split SHALL keep its place and both its pins, as its − does. Close Tabs Below SHALL close the Today tabs below the split's row.

#### Scenario: Close Split View
- **WHEN** the user chooses Close Split View on a Today split of "News" and "Docs"
- **THEN** "News" and "Docs" both close, and the row goes

#### Scenario: A middle-click on a chip
- **WHEN** the window shows a Today split of "News" and "Docs" and the user middle-clicks its "Docs" chip
- **THEN** "News" and "Docs" both close

#### Scenario: A pinned split
- **WHEN** the user middle-clicks the row of a pinned split whose pages are open
- **THEN** both pages close, and its row stays in the pinned section

### Requirement: A new pane goes with its command bar
The page chosen in the command bar of a split's new pane ("Splitting with a new tab") SHALL load in the new tab in place of its new tab page, so Back from that page has nowhere to go. Closing the command bar without choosing a page, as with Esc, SHALL close the new pane and its tab, as in Arc, leaving the target tab alone.

#### Scenario: Back after choosing a page
- **WHEN** the user presses ⌃⇧=, chooses `example.com` in the command bar, and it has loaded
- **THEN** the pane's back button is disabled, and Cmd+[ keeps the page

#### Scenario: A click outside the command bar
- **WHEN** the user presses ⌃⇧= and clicks beside the command bar
- **THEN** the command bar and the new pane close, and the target tab shows alone

#### Scenario: Selecting another tab instead
- **WHEN** the user presses ⌃⇧= and clicks "Mail" in the sidebar
- **THEN** "Mail" shows, "News" isn't in a split, and no new tab is listed

### Requirement: Clicking the favorite split tile
A click on either half of a favorited split's tile SHALL show the split as a click on a split's row does ("Selecting the split row"). A double-click SHALL also take the page of the half clicked back to its pinned URL when it's away from it, and leave the other page as it is.

#### Scenario: Either half
- **WHEN** a favorited split of "Verge" and "Ars" was last focused on "Ars", another tab is shown, and the user clicks the leading half of its tile, "Verge"'s
- **THEN** the split shows with "Ars" focused

#### Scenario: A favorited split that isn't open
- **WHEN** it was focused on "Ars" as its pages closed, and the user clicks the leading half
- **THEN** both pages open, with "Ars" focused

#### Scenario: Double-clicking a half
- **WHEN** both pages have followed a link to another page of their site and the user double-clicks the leading half
- **THEN** "Verge" loads its pinned URL, "Ars" keeps its page, and the focus is where it was last

### Requirement: The name and icon of a copy in a split
The copy of a pinned tab's or favorite's page that a split takes ("A split with a pinned tab or favorite") SHALL have its custom name and icon (`tab-names`, `tab-icons`), whether or not that page is open.

#### Scenario: A favorite with a name and an icon
- **WHEN** the window shows "News" and the user drops the favorite named "Mail", with the icon 📬, on the page's trailing half
- **THEN** the split row's trailing chip shows 📬 and "Mail", and the favorite keeps its own

#### Scenario: A pinned tab whose page isn't open
- **WHEN** the user drops the pinned tab named "Docs", whose page isn't open, on the page's trailing half
- **THEN** the trailing chip reads "Docs", and the pinned tab stays not open
