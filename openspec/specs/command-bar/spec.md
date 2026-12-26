# command-bar Specification

## Purpose
Defines the command bar, the floating field where users type URLs and searches, switch to open tabs and open sites, with suggestions from Chromium's autocomplete.

## Requirements

### Requirement: Opening a new tab from the command bar
Cmd+T, File > New Tab and the sidebar's "New Tab" row SHALL open the command bar empty. Choosing a result SHALL open it in a new tab. No tab SHALL be created until a result is chosen, and the "New Tab" row SHALL be highlighted while the command bar is open for it.

#### Scenario: Typing a URL
- **WHEN** the user presses Cmd+T, types `example.com` and presses Return
- **THEN** a new tab opens `https://example.com/` at the top of the tab list, and it is active

#### Scenario: Dismissing
- **WHEN** the user presses Cmd+T and then Esc
- **THEN** the command bar closes and no tab is created

#### Scenario: Pressing Cmd+T again
- **WHEN** the user presses Cmd+T twice
- **THEN** the second press closes the command bar, as in Arc, and no tab is created

### Requirement: Editing the current URL
Cmd+L, File > Open Location Bar and a click on the URL field SHALL open the command bar holding the active tab's full URL, all selected. Choosing a result SHALL navigate the active tab. Cmd+L while that command bar is open SHALL close it. In a window with no tab (`spaces`, "A window with no tab"), they SHALL open the command bar empty, for a new tab, as Cmd+T does. The menu item SHALL read "Open Location Bar" rather than Chromium's "Open Location…".

#### Scenario: Navigating the current tab
- **WHEN** the user presses Cmd+L, types `example.org` and presses Return
- **THEN** the active tab navigates to `https://example.org/`, and no new tab is created

#### Scenario: With no tab
- **WHEN** a window shows no tab, and the user presses Cmd+L, types `example.org` and presses Return
- **THEN** a tab opens `https://example.org/` at the top of the tab list, and it is active

#### Scenario: Pressing Cmd+L again
- **WHEN** the user presses Cmd+L twice
- **THEN** the second press closes the command bar and the active tab is unchanged

### Requirement: Clicking outside the command bar
A click in the sidebar while the command bar is open SHALL close the command bar and SHALL also do what it does with the command bar closed, as in Arc: one click selects a tab or shows a Space. A click on the "New Tab" row while the command bar opened for a new tab, or on the URL field while it holds the current URL, SHALL only close it, as pressing the same shortcut again does. A click on the page beside the command bar SHALL only close it.

#### Scenario: Clicking a tab
- **WHEN** the user presses Cmd+T and clicks a tab in the sidebar
- **THEN** the command bar closes and that tab is active

#### Scenario: Clicking New Tab
- **WHEN** the user presses Cmd+T and clicks the sidebar's "New Tab" row
- **THEN** the command bar closes, and no tab is created

#### Scenario: Clicking the page
- **WHEN** the user presses Cmd+T and clicks the page beside the command bar
- **THEN** the command bar closes, and the page doesn't get the click

### Requirement: Command bar in a new window
A window that opens with no tab (`spaces`, "A window with no tab") SHALL open with the command bar showing, for a new tab, so typing goes straight into it, as in Arc. Esc SHALL close it and leave the window with no tab.

#### Scenario: New window
- **WHEN** the user presses Cmd+N and types `example.org` and Return
- **THEN** a tab opens `https://example.org/` in the new window, at the top of its Space's list

#### Scenario: Esc in a new window
- **WHEN** the user presses Cmd+N and then Esc
- **THEN** the command bar closes, the new window shows no tab, and its Space lists no new tab

### Requirement: Command bar appearance
The command bar SHALL float over the window, horizontally centered on the whole window and about a third of the way down, above the sidebar and the page, without dimming the page. It SHALL have a search icon, the placeholder "Search or Enter URL…" (or "Search…" while searching a site by its keyword), and the results below the field.

#### Scenario: Position
- **WHEN** the command bar opens in a window that is wider than the command bar
- **THEN** it is centered on the window, not on the card, and the page behind it isn't dimmed

#### Scenario: Results appearing
- **WHEN** the user presses Cmd+L and starts typing
- **THEN** the field stays where it opened, and the results grow the panel downwards

#### Scenario: Window too narrow
- **WHEN** the command bar opens in a window narrower than its usual width
- **THEN** it shrinks to fit inside the window

### Requirement: Suggestions from Chromium's autocomplete
As the user types, the command bar SHALL list suggestions from Chromium's autocomplete for the window's profile, from the sources the omnibox uses: what-you-typed, history, bookmarks, open tabs and the default search engine. A bookmark SHALL be suggested by its title or URL even if the user has never visited it, and a page that's both visited and bookmarked SHALL be listed once. Each row SHALL show an icon, a title and, when it differs, the URL's domain. The first row SHALL be selected.

#### Scenario: History match
- **WHEN** the user has visited `https://en.wikipedia.org/wiki/Arc` and types `wiki arc`
- **THEN** a row for that page is listed with its title and `en.wikipedia.org`

#### Scenario: Bookmark match
- **WHEN** the profile has a bookmark titled "Clair Reading List" for a page the user has never visited, and the user types `reading list`
- **THEN** a row for that bookmark is listed with its title and its domain, and choosing it opens the page

#### Scenario: Search
- **WHEN** the user types `clair browser` and presses Return
- **THEN** the default search engine's results page for "clair browser" opens

#### Scenario: Search engine suggestions
- **WHEN** search suggestions are on and the user types `weather`
- **THEN** the rows include searches that the default search engine suggested, each with the search icon and the suggested query as its title, and choosing one opens the engine's results page for that query

#### Scenario: Incognito
- **WHEN** the command bar is used in an incognito window
- **THEN** it suggests from the incognito profile's autocomplete, which includes the regular profile's bookmarks, and what is typed isn't added to the regular profile's history

### Requirement: Row icons
A suggestion's icon SHALL be the page's favicon when the profile's favicon database has one, and otherwise an icon for the suggestion's kind, a globe for an address, as in Arc. Searches SHALL always show the kind's icon. A suggestion for a bookmarked page that isn't a "Switch to Tab" row SHALL show the bookmark icon instead, whether the bookmark or history suggested it, and SHALL NOT need the favicon database. A favicon that arrives after its row is shown SHALL NOT change the selection.

#### Scenario: Favicon
- **WHEN** the user has visited a page that has a favicon and isn't bookmarked, and types part of its address
- **THEN** that page's row shows its favicon instead of the kind's icon

#### Scenario: Late favicon
- **WHEN** the user moves the selection to the second row and that row's favicon arrives afterwards
- **THEN** the second row stays selected

#### Scenario: Never-visited bookmark
- **WHEN** the profile has a bookmark titled "Clair Reading List" for a page never visited, and the user types `reading list`
- **THEN** its row shows the bookmark icon

#### Scenario: Visited and bookmarked
- **WHEN** the user has visited a bookmarked page with a favicon and types part of its address
- **THEN** its one row shows the bookmark icon, not the favicon

#### Scenario: Open tab
- **WHEN** a bookmarked page is open in a tab and the user types part of its address
- **THEN** its "Switch to Tab" row shows the page's favicon, or a globe without one, not the bookmark icon

### Requirement: Switching to an open tab
A suggestion for a page that is already open in a tab of the same profile SHALL show "Switch to Tab", and choosing it SHALL activate that tab, in its window, instead of opening the page again. Its icon SHALL be the page's favicon, or, for a page without one, a globe, as in Arc, not an icon for open tabs.

#### Scenario: Switching
- **WHEN** a tab has `https://example.com/` open and the user presses Cmd+T, types `example.com` and chooses the "Switch to Tab" row
- **THEN** that existing tab becomes active, and no tab is created

#### Scenario: Open tab without a favicon
- **WHEN** a tab that isn't active shows a page without a favicon, and the user presses Cmd+T
- **THEN** that tab's "Switch to Tab" row shows the globe

### Requirement: Results with an empty query
With an empty query, the command bar SHALL list the window's other open tabs (not the active one), most recently used first, followed by the profile's most visited sites. A tab that closes or leaves the window while the command bar is open SHALL leave the list.

#### Scenario: Empty command bar
- **WHEN** the user presses Cmd+T in a window with three tabs
- **THEN** the results list the two tabs not shown with "Switch to Tab", the most recently used first, followed by most visited sites

#### Scenario: The last tab closes
- **WHEN** the user closes a window's only tab, and the command bar opens by itself
- **THEN** no row offers to switch to the tab that closed

### Requirement: Five results at most
As in Arc, the command bar SHALL list at most five results, whatever the query, and the results SHALL NOT scroll.

#### Scenario: Many tabs
- **WHEN** the user presses Cmd+T in a window with eight tabs
- **THEN** the results list five of the seven tabs not shown, the most recently used, and no most visited sites, without scrolling

### Requirement: Keyboard control
Up and Down SHALL move the selection, Return SHALL choose the selected row, and Esc SHALL close the command bar. Shift+Return or Cmd+Return SHALL open the selected row in a new tab even when the command bar was opened with Cmd+L. As in Arc, the pointer SHALL NOT move the selection: the row under it SHALL show a faint grey background rather than the accent colour, and clicking a row SHALL choose it.

#### Scenario: Choosing the second row
- **WHEN** the user types a query, presses Down and then Return
- **THEN** the second row's result opens

#### Scenario: Hovering a row
- **WHEN** the user types a query, rests the pointer on the third row and presses Down
- **THEN** the third row shows a grey background, the second row is selected in the accent colour, and Return opens the second row's result

### Requirement: Site search keywords
When the query starts with a search engine's keyword, the command bar SHALL show that engine's icon and offer "Search <engine>" with Tab. After Tab, the rest of the query SHALL search that engine. Delete in the empty field SHALL leave keyword mode and put back what was typed for the keyword. An engine whose icon the profile doesn't have, as for a site never visited, SHALL keep the magnifier.

#### Scenario: Searching a site
- **WHEN** a search engine with keyword `wiki` is configured, and the user types `wiki`, presses Tab, types `Arc` and presses Return
- **THEN** that engine's results page for "Arc" opens

#### Scenario: Leaving keyword mode
- **WHEN** the user types `wiki`, presses Tab and then Delete
- **THEN** the engine's name leaves the field, the field reads `wiki`, and its placeholder is "Search or Enter URL…" again

#### Scenario: A site never visited
- **WHEN** a new profile's user types `wikipedia.org`
- **THEN** "Search Wikipedia" is offered, and the field keeps the magnifier

### Requirement: Site search from the start of a keyword
As in Arc, typing the start of an active site search's keyword, from its first letter, SHALL offer that search on the first row, unless the row already offers one. Tab SHALL then search that site with an empty field. When several keywords start with the text, the site search added to the profile first SHALL be offered. Chromium's own search engines SHALL be offered only for their whole keyword.

#### Scenario: Part of a keyword
- **WHEN** a new profile's user types `wiki`, presses Tab, types `Arc` and presses Return
- **THEN** "Search Wikipedia" is offered before Tab, the field is empty after it, and Wikipedia opens for "Arc"

#### Scenario: Leaving after part of a keyword
- **WHEN** the user types `you`, presses Tab and then Delete
- **THEN** the field reads `you`, not `youtube.com`

#### Scenario: Several matches
- **WHEN** a new profile's user types `d`, then goes on to `do` and to `dro`
- **THEN** the search offered is Google Drive's, then Google Docs', then Dropbox's

#### Scenario: A whole keyword wins
- **WHEN** the user has added a search engine with the keyword `g`, and types `g`
- **THEN** that engine's search is offered, not GitHub's

#### Scenario: More than a keyword
- **WHEN** the user types `you are here`
- **THEN** no site search is offered

#### Scenario: Return still does what the row says
- **WHEN** the user types `you` and presses Return without Tab
- **THEN** the first row opens, as it would with no site search offered

#### Scenario: Chromium's own engines
- **WHEN** a new profile's user types `duck`
- **THEN** no site search is offered, and typing `duckduckgo.com` offers "Search DuckDuckGo"

### Requirement: Deleting a suggestion with the pointer
As in Arc, a suggestion that Chromium's autocomplete can delete, such as a page from history or an earlier search, SHALL show an × at its trailing end while the pointer is over its row, with the tooltip "Delete Suggestion ⌥⌘⌫". Clicking the × SHALL delete the suggestion without confirmation and without choosing the row. Other rows, and every row listed with an empty query, SHALL show no ×.

#### Scenario: Deleting a page from history
- **WHEN** the user has visited `https://example.com/?probe`, types `probe`, rests the pointer on that page's row and clicks its ×
- **THEN** the row leaves the list, the command bar stays open, and typing `probe` again no longer suggests that page

#### Scenario: A page upgraded to HTTPS in this session
- **WHEN** the user has just opened `example.com/?probe` by typing it, so history holds both its `http://` and `https://` addresses, and deletes its row with the ×
- **THEN** typing `probe` again doesn't suggest the page under either address

#### Scenario: Deleting a row that isn't selected
- **WHEN** the first row is selected and the user clicks the × on the third row
- **THEN** the third row leaves the list and the first row stays selected

#### Scenario: A row that can't be deleted
- **WHEN** the pointer rests on the row searching the default engine for what was typed
- **THEN** the row shows no ×

#### Scenario: Empty query
- **WHEN** the user presses Cmd+T and rests the pointer on a tab's row or a most visited site's row
- **THEN** the row shows no ×

### Requirement: Deleting a suggestion with the keyboard
Option+Command+Delete SHALL delete the selected suggestion when it can be deleted, as clicking its × does, and SHALL do nothing otherwise; it SHALL never edit the field's text. After any deletion the selected row SHALL stay selected; when it was the row deleted, the row that takes its place SHALL be selected, or the last row when it was last.

#### Scenario: Deleting the selected row
- **WHEN** the selected row is a page from history and the user presses Option+Command+Delete
- **THEN** that page leaves the list and the row that moved into its place is selected

#### Scenario: Selected row can't be deleted
- **WHEN** the selected row searches the default engine and the user presses Option+Command+Delete
- **THEN** the list and the field's text are unchanged
