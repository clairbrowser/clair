# developer-mode Specification

## Purpose

Defines developer mode, which follows Arc's: the websites it's on for, the developer bar shown over their pages with the full URL and the developer tools, where the window's navigation buttons go meanwhile, and how the tabs of those pages look in the sidebar.

## Requirements

### Requirement: Local pages are in developer mode
Developer mode SHALL be on by default for `http` and `https` pages that Chromium counts as local: `localhost`, its subdomains and the loopback addresses, on any port. It SHALL be off by default for every other website, and SHALL never be on for a page that isn't `http` or `https`.

#### Scenario: A local server
- **WHEN** a tab opens `http://localhost:3000/`, `http://app.localhost:8080/` or `http://127.0.0.1:5173/`
- **THEN** the page shows with the developer bar

#### Scenario: A server that isn't running
- **WHEN** a tab opens `http://localhost:3000/` and nothing answers there
- **THEN** Chromium's error page shows with the developer bar

#### Scenario: Another computer on the network
- **WHEN** a tab opens `http://192.168.1.20:3000/`
- **THEN** the page shows without the developer bar

#### Scenario: Pages that aren't websites
- **WHEN** a tab shows the new tab page, a `chrome:` page or a file
- **THEN** it shows without the developer bar

### Requirement: Developer mode is kept by site
Turning developer mode on or off SHALL apply to the page's site, as the Site Control Center's other settings do, on every port and in every profile and window, incognito windows included. It SHALL be kept across launches, and SHALL change every open page of the site at once, without reloading it.

#### Scenario: Another page of the site
- **WHEN** developer mode is turned on at `https://example.com/` while another window shows `https://docs.example.com/`
- **THEN** both pages show with the developer bar, and neither reloads

#### Scenario: Turned off for localhost
- **WHEN** developer mode is turned off at `http://localhost:3000/`, Clair is relaunched, and a tab opens `http://localhost:8080/`
- **THEN** the page shows without the developer bar, and `http://127.0.0.1:8080/` still shows with it

#### Scenario: Leaving the site
- **WHEN** a link in a developer mode page takes the tab to a site that isn't in developer mode
- **THEN** the developer bar goes, and the window shows its toolbar or not as the toolbar preference says

### Requirement: Developer mode in the View menu
View › Developer SHALL end with "Turn On Developer Mode for This Site", reading "Turn Off Developer Mode for This Site" while it's on for the page the window acts on, with Ctrl+D, as in Arc. It SHALL be disabled when that page isn't `http` or `https`, and in a window with no tab.

#### Scenario: Turning it on
- **WHEN** the active tab shows `https://example.com/` and the user chooses "Turn On Developer Mode for This Site"
- **THEN** the page shows with the developer bar, and the item reads "Turn Off Developer Mode for This Site"

#### Scenario: The shortcut
- **WHEN** the active tab shows `http://localhost:3000/` and the user presses Ctrl+D
- **THEN** developer mode turns off for `localhost`, and pressing it again turns it back on

#### Scenario: New tab page
- **WHEN** the active tab shows the new tab page and the user opens View › Developer
- **THEN** the item is disabled

### Requirement: The developer bar
Over a developer mode page, the developer bar SHALL show in place of the toolbar, whether or not the toolbar preference is on. It SHALL sit across the card's top, 40 points tall, with the page below it, and SHALL be hidden while a page is in full screen. What `page-toolbar` says of the toolbar SHALL hold for it, except where this capability says otherwise.

#### Scenario: Toolbar off
- **WHEN** the toolbar is off and the user goes from a tab at `https://example.org/` to one at `http://localhost:3000/`
- **THEN** the developer bar shows above the page, and the page starts at the bar's bottom edge

#### Scenario: Toolbar on
- **WHEN** the toolbar is on and the active tab shows `http://localhost:3000/`
- **THEN** the developer bar shows and the toolbar doesn't

#### Scenario: Find in page
- **WHEN** the active tab shows a developer mode page and the user presses Cmd+F
- **THEN** the find field opens below the developer bar

#### Scenario: Dragging the bar
- **WHEN** the user drags from blank space in the developer bar
- **THEN** the window moves with the pointer

### Requirement: The URL in the developer bar
The developer bar SHALL show the page's full URL, from its scheme to its fragment with its port, without a user name or password, whatever the full URL preference. It SHALL be left-aligned after the button before it, monospaced and in one colour. Clicking it, Cmd+L and File > Open Location Bar SHALL edit it in the bar ("Editing the URL in the developer bar"), and SHALL NOT open the command bar.

#### Scenario: Full URL
- **WHEN** the full URL preference is off and the active tab shows `http://localhost:3000/docs?page=2`
- **THEN** the bar shows `http://localhost:3000/docs?page=2`

#### Scenario: User name and password
- **WHEN** the active tab shows `http://user:secret@localhost:3000/`
- **THEN** the bar shows `http://localhost:3000/`

#### Scenario: Clicking the URL
- **WHEN** the user clicks the URL in the bar
- **THEN** the URL turns into a field in its place, with the full URL, all selected, and the command bar doesn't open

#### Scenario: Cmd+L
- **WHEN** the active tab shows a developer mode page and the user presses Cmd+L, and then Cmd+L again
- **THEN** the URL is edited in the bar, and then the edit ends

#### Scenario: Cmd+L beside a developer mode pane
- **WHEN** a split's focused pane shows `https://example.org/` and the other a developer mode page, and the user presses Cmd+L
- **THEN** the command bar opens for the focused pane

### Requirement: Editing the URL in the developer bar
While the developer bar's URL is edited, Chromium's suggestions for what the field holds SHALL show in a panel over the bar ("The address panel's look"). They SHALL be Chromium's alone: none switches to an open tab or offers a site search, and an empty field lists only the most visited sites. Keys, the pointer and a row's × SHALL otherwise work as in the command bar, the page loading in the bar's tab.

#### Scenario: Typing another address
- **WHEN** the user clicks the URL, types `localhost:4000` and presses Return
- **THEN** suggestions show under the URL as they type, and the tab goes to `http://localhost:4000/`

#### Scenario: A page open in another tab
- **WHEN** the user types part of an address that another tab shows, and chooses its row
- **THEN** the row has no "Switch to Tab", and the page loads in the bar's tab

#### Scenario: Choosing a suggestion
- **WHEN** the panel lists a page from the history and the user clicks its row
- **THEN** the page loads in the tab, the panel goes, and the bar shows its URL

#### Scenario: In a split
- **WHEN** a developer mode pane isn't focused and the user clicks the URL in its bar
- **THEN** that pane is focused, and its URL is edited in its bar

### Requirement: The address panel's look
While the URL is edited, a panel SHALL cover the developer bar, as wide as the page's card, and drop across the page, as in Arc. Its first row SHALL be the bar's height, with "i" and the URL where the bar has them and none of the bar's other controls. Under a hairline as wide as the panel SHALL be the suggestions, in the command bar's rows. With none, the panel SHALL be its first row alone.

#### Scenario: Five suggestions
- **WHEN** the panel lists five suggestions
- **THEN** it's 303.5 points tall, its rows 46 points tall and 4 points apart, and the page under it doesn't move

#### Scenario: A page from the history
- **WHEN** the panel lists `http://localhost:4000/users`, titled "Users", and its row is selected
- **THEN** the row has its title, its address and its fill as in the command bar

#### Scenario: In a split
- **WHEN** the URL of a split's pane is edited
- **THEN** the panel is as wide as that pane, and the other pane's bar stays as it was

### Requirement: Ending the edit of the URL
Esc, a click elsewhere and anything else that takes the keyboard SHALL end the edit of the developer bar's URL and show the page's again. So SHALL the bar going, another tab becoming active and the command bar opening. Pressing Cmd+L again SHALL end it too.

#### Scenario: Esc
- **WHEN** the user has typed in the field and presses Esc
- **THEN** the panel goes, the bar shows the page's URL again, and the page has the keyboard

#### Scenario: Clicking the page
- **WHEN** the URL is being edited and the user clicks the page
- **THEN** the edit ends, and the page has the keyboard

### Requirement: The site info button
Before the URL, the developer bar SHALL have a button that opens Chromium's page info for the page, attached below the button, as the Site Control Center's pill does. It SHALL show "i" on every page, whatever its connection, with the tooltip and VoiceOver label "Site Info". The bar SHALL show no lock and no not-secure icon.

#### Scenario: A local page
- **WHEN** the active tab shows `http://localhost:3000/` and the user clicks "i"
- **THEN** page info opens below the button

#### Scenario: Other connections
- **WHEN** developer mode is on for a site and the active tab shows a page of it over HTTPS, over plain HTTP or past a certificate warning
- **THEN** the button shows "i", with no lock beside it, and page info says how secure the connection is

### Requirement: Controls at the developer bar's trailing end
From the URL to its trailing edge, the developer bar SHALL hold copy link; Capture Full Page; Console, Network and Inspect Element; then the indicators, the pinned extensions, the site-controls button and the split button. A thin line SHALL separate these four groups. Each button SHALL have a tooltip and a VoiceOver label.

#### Scenario: Two pinned extensions
- **WHEN** two extensions are pinned and the active tab shows a developer mode page
- **THEN** the bar ends with copy link, a line, Capture Full Page, a line, Console, Network, Inspect Element, a line, the two extensions, the site-controls button and the split button

#### Scenario: Copying the URL
- **WHEN** the user clicks copy link
- **THEN** the page's URL is on the pasteboard, and the "Copied Current URL" popup shows below the bar

#### Scenario: Turning developer mode off
- **WHEN** the user clicks the site-controls button in the developer bar and turns "Developer Mode" off
- **THEN** the bar goes, and the Site Control Center closes with the button it opened from

### Requirement: Capture button in the developer bar
The developer bar's capture button SHALL capture its page (`page-capture`), with the tooltip and VoiceOver label "Capture Full Page". In a split, it SHALL focus its pane and capture that pane's page. It SHALL be disabled while a capture is running, and for a page that can't be captured.

#### Scenario: Capturing a local page
- **WHEN** the active tab shows `http://localhost:3000/` and the user clicks the capture button in the developer bar
- **THEN** the picture of the whole page opens in Preview

#### Scenario: The other pane
- **WHEN** a split shows a developer mode page in the pane that isn't focused, and the user clicks the capture button in its bar
- **THEN** that pane is focused, and the picture is of its page alone

### Requirement: DevTools buttons
Console, Network and Inspect Element SHALL open the page's DevTools, on the Console panel, on the Network panel and picking an element. While DevTools is docked in the card, Console and Network SHALL close it, as Chromium's Console command does, and Inspect Element SHALL start picking an element in it. While DevTools is in its own window, each SHALL bring that window forward.

#### Scenario: Network
- **WHEN** DevTools is closed and the user clicks Network
- **THEN** DevTools opens in the card with its Network panel showing

#### Scenario: Network with DevTools docked
- **WHEN** DevTools is docked in the card and the user clicks Network
- **THEN** DevTools closes

#### Scenario: Inspect Element with DevTools docked
- **WHEN** DevTools is docked in the card, on any panel, and the user clicks Inspect Element
- **THEN** DevTools stays open, and a click on the page selects the element under the pointer in it

### Requirement: Navigation with the sidebar shown
While the sidebar is shown beside a developer mode page outside a split, its top row SHALL hold the sidebar toggle, back, forward and reload, with the toolbar on or off, and the developer bar SHALL hold none of them. The sidebar's URL field, pinned extensions and their places SHALL stay as the toolbar preference has them.

#### Scenario: Toolbar on
- **WHEN** the toolbar is on, the sidebar is shown and the active tab shows a developer mode page
- **THEN** the sidebar's top row shows the toggle, back, forward and reload, the sidebar shows no URL field, and the bar starts with the site info button

#### Scenario: Toolbar off
- **WHEN** the toolbar is off, the sidebar is shown and the active tab shows a developer mode page
- **THEN** the sidebar shows its top row's buttons and its URL field as on any page, and the bar starts with the site info button

#### Scenario: Between tabs
- **WHEN** the toolbar is on and the user goes from a regular page to a developer mode page
- **THEN** the buttons show in the sidebar's top row, and nothing below that row moves

### Requirement: Navigation with the sidebar hidden
While the sidebar is hidden and a developer mode page shows outside a split, the developer bar SHALL lead with the sidebar toggle, back, forward and reload, before the site info button, with the toolbar on or off. Revealing the sidebar SHALL NOT change what the bar holds.

#### Scenario: Hiding the sidebar
- **WHEN** the active tab shows a developer mode page and the user presses Cmd+S
- **THEN** the sidebar hides, and the bar starts with the sidebar toggle, back, forward, reload and the site info button

#### Scenario: Revealing the sidebar
- **WHEN** the user then rests the pointer on the window's leading edge
- **THEN** the sidebar slides in over the bar's leading end, and the bar under it stays as it was

### Requirement: The revealed sidebar beside developer mode pages
A hidden sidebar revealed over a developer mode page SHALL have the top row it has over any page: only the window controls with the toolbar on, and the sidebar toggle, back, forward and reload too with it off.

#### Scenario: Toolbar on
- **WHEN** the toolbar is on, the sidebar is hidden, and it's revealed over a developer mode page
- **THEN** its top row shows only the window controls

#### Scenario: Going between tabs in it
- **WHEN** the sidebar is revealed and the user clicks a regular page's tab and then a developer mode page's
- **THEN** its top row doesn't change, with the toolbar on or off

### Requirement: Developer bars in a split
In a split, the header of a pane that shows a developer mode page SHALL be a developer bar that leads with back, forward and reload and ends with ×. It SHALL hold all its controls whether or not the pane is focused, and a click on one SHALL focus the pane and act on its tab. The sidebar's top row and the sidebar toggle's place SHALL be as in any split.

#### Scenario: A regular page beside a developer mode page
- **WHEN** the window shows a split of `https://example.org/`, focused, and `http://localhost:3000/`
- **THEN** the first pane has a regular header, and the second a developer bar with back, forward, reload, the site info button, the URL, its trailing controls and ×

#### Scenario: Moving between the panes
- **WHEN** the user clicks one pane's page and then the other's
- **THEN** the sidebar's top row stays as it was

#### Scenario: Clicking Console in the other pane
- **WHEN** the developer mode pane isn't focused and the user clicks Console in its bar
- **THEN** that pane is focused, and DevTools opens on its page

### Requirement: Peeks have no developer bar
A Peek SHALL show as any Peek does when its page is in developer mode, with its own toolbar while the toolbar preference is on. The developer bar of the page under it SHALL shrink and wash out with that page.

#### Scenario: A Peek of a local page
- **WHEN** the toolbar is on and the user Shift+clicks a link to `http://localhost:3000/`
- **THEN** the Peek shows its regular toolbar with the host, and no developer bar

#### Scenario: Expanding it
- **WHEN** the user then expands the Peek into a tab
- **THEN** its page shows with the developer bar

### Requirement: The developer bar's look
The developer bar SHALL be striped at 45°, faintly, in near white in Light Mode and dark grey in Dark Mode, and its symbols and text SHALL follow the window's appearance. It SHALL NOT take its page's colour.

#### Scenario: A page with a black top
- **WHEN** the Mac is in Light Mode and a developer mode page has a black top
- **THEN** the bar is near white with faint stripes, and dark symbols and text

#### Scenario: Dark Mode
- **WHEN** the Mac goes to Dark Mode
- **THEN** the bar turns dark grey with faint stripes, and light symbols and text

### Requirement: The developer bar in little room
A URL too long for its room SHALL be cut at its end with an ellipsis. Once its host would be cut, the bar SHALL leave controls out: the pinned extensions, starting with the one farthest from the site-controls button, then copy link, then Capture Full Page, then the DevTools buttons together. Left-out controls SHALL return as there is room. With even less room, "Pane headers in a narrow pane" (`split-view`) SHALL apply.

#### Scenario: A long URL
- **WHEN** a developer mode page's URL is longer than the bar in a wide window
- **THEN** the bar shows every control, and the URL with its end cut

#### Scenario: Narrowing the window
- **WHEN** two extensions are pinned and the window is narrowed until the bar has no room for them beside the URL's host
- **THEN** the extensions go first, and the site-controls button and the DevTools buttons stay

#### Scenario: Narrower still
- **WHEN** the window is narrowed further, with the extensions already gone
- **THEN** copy link goes next, then Capture Full Page, and the DevTools buttons after it

### Requirement: The developer bar's menu
Right-clicking the developer bar, on its URL or a blank area, SHALL open a menu with Copy URL and "Turn Off Developer Mode for This Site". It SHALL NOT offer the toolbar's own items, which change nothing in the bar.

#### Scenario: Right-clicking the URL
- **WHEN** the user right-clicks the URL in the developer bar
- **THEN** the menu offers Copy URL and "Turn Off Developer Mode for This Site"

### Requirement: Popups attach to the developer bar
Popups opened from the developer bar's controls SHALL attach below them, as the toolbar's do. With the toolbar off, where the sidebar has a site-controls button and pinned extensions too, a popup SHALL open from the ones the user last used, as in a split with the toolbar off.

#### Scenario: Site Control Center
- **WHEN** the user clicks the site-controls button in the developer bar
- **THEN** the Site Control Center opens below it, with its arrow pointing up at it

#### Scenario: From the sidebar
- **WHEN** the toolbar is off and the user clicks the site-controls button in the sidebar's URL field beside a developer mode page
- **THEN** the Site Control Center opens from the sidebar's button

### Requirement: Host and port on a developer mode tab's row
The row of each tab whose page is in developer mode, in Today, pinned or in a folder, SHALL show the page's host, with its port if the URL has one, in small secondary text under the title, as in Arc. The row SHALL keep its height. A pinned tab that isn't open SHALL go by its pinned URL. A split's chips and a favorite's tile SHALL show none.

#### Scenario: Two local servers
- **WHEN** the tabs "Shop" at `http://localhost:3000/` and "Admin" at `http://localhost:4000/` are open
- **THEN** their rows show `localhost:3000` and `localhost:4000` under their titles, whichever is selected

#### Scenario: Back to Pinned URL
- **WHEN** a pinned developer mode tab is away from its pinned URL and the pointer rests on its icon
- **THEN** "Back to Pinned URL" shows under the title in place of the host

#### Scenario: VoiceOver
- **WHEN** VoiceOver reads the row of "Shop"
- **THEN** it reads the title and then `localhost:3000`

### Requirement: Outline of the open developer mode tab
The active tab's row SHALL have a dashed outline, 2 points wide and yellow and near black in turn, along the edge of its fill, while its page is in developer mode, as in Arc, the same in Light and Dark Mode. Other rows, a split's row and a favorite's tile SHALL have none. While the tab is shared, the shared tab's ring SHALL show instead.

#### Scenario: Selecting another tab
- **WHEN** the active tab "Shop" is in developer mode and the user selects "Mail", which isn't
- **THEN** the outline goes from the row of "Shop", which keeps its host and port

#### Scenario: A shared tab
- **WHEN** another page shares the active developer mode tab
- **THEN** its row has the solid yellow ring until the sharing stops, and then the dashed outline again
