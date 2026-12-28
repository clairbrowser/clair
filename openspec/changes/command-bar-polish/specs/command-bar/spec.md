## ADDED Requirements

### Requirement: The icon before the field
The icon before the field SHALL say what Return opens: the icon of the row the arrow keys are on, or else of the first row, being the page's favicon, a globe for an address without one, and a magnifier for a search. Until the user types or presses an arrow key, a command bar opened with Cmd+L on a page SHALL show the page's favicon, or a globe without one. A command bar for a new tab, and a site search, SHALL show the magnifier.

#### Scenario: Cmd+L
- **WHEN** the user presses Cmd+L on a page with a favicon
- **THEN** the page's favicon is before its address

#### Scenario: Following the rows
- **WHEN** the user types a query whose first row is a search and whose second is a visited page with a favicon, and presses Down
- **THEN** the magnifier before the field becomes the page's favicon

#### Scenario: In a site search
- **WHEN** the user types `wikipedia.org`, whose icon the profile has, and presses Tab
- **THEN** the magnifier is before the site's name

### Requirement: What a row shows
Each row SHALL show an icon, a title and, when it says more than the title, the page's address with its path, without its scheme or a leading `www.`, cut at 70 characters. A row that switches to an open tab SHALL show no address.

#### Scenario: A page's address
- **WHEN** the user has visited `https://www.example.com/docs/start`, titled "Start", and types `start`
- **THEN** its row reads "Start — example.com/docs/start"

#### Scenario: An open tab
- **WHEN** a tab that isn't active shows that page, and the user types `start`
- **THEN** its row reads "Start", with "Switch to Tab" and an arrow at its end

### Requirement: Rows hold still under the arrow keys
Once Up or Down moved the selection, the list SHALL stay as it is until the user changes the text: results that arrive later SHALL NOT change it. Only a row that's gone SHALL leave, being a suggestion deleted or an empty query's tab that closed. The selected row SHALL stay selected, or, if it's the one gone, the row that takes its place.

#### Scenario: A late result
- **WHEN** the user types `weather`, presses Down before the search engine's suggestions arrive, and they arrive
- **THEN** the rows and the selection don't change, and Return opens the selected row

#### Scenario: A tab closes
- **WHEN** the user presses Cmd+T and Down, and the tab of the first row closes itself
- **THEN** its row leaves the list, no other comes in, and the row that was selected still is

### Requirement: Selecting with the pointer
The pointer SHALL select the row it moves over, and clicking a row SHALL choose it. A row that comes under a pointer that hasn't moved since the list changed SHALL NOT be selected. The gap between two rows SHALL take no hover and no click. The field SHALL keep its text and icon as the pointer selects.

#### Scenario: Moving over a row
- **WHEN** the user types a query and moves the pointer over the third row
- **THEN** the third row alone is selected, the field still shows the query, Return opens the third row's result, and Down selects the fourth

#### Scenario: A pointer at rest
- **WHEN** the pointer rests where the second row will be, and the user presses Cmd+T and types a query
- **THEN** the first row is selected until the pointer moves

### Requirement: Opening a row in another tab
Shift+Return SHALL open the selected row in a new tab in front, also from a command bar opened with Cmd+L. Command+Return SHALL open it in a new tab behind the page, and leave the command bar open as it is; a row for an open tab SHALL open its page again.

#### Scenario: Several in the background
- **WHEN** the user presses Cmd+L, types a query, presses Command+Return, then Down and Command+Return
- **THEN** the first two rows' pages open in two background tabs, and the command bar is still open over the page

#### Scenario: Shift+Return
- **WHEN** the user presses Cmd+L, types `example.org` and presses Shift+Return
- **THEN** a new tab opens `https://example.org/` in front, and the tab that showed keeps its page

### Requirement: Opening a row in a split
Option+Return SHALL open the selected row as the trailing pane of a split with the tab the window shows; a row for an open tab SHALL bring that tab into the split. With no page to split, being no tab or a new tab page, or for an open tab of another Space or split, it SHALL do what Return does. With the page already split, it SHALL close the command bar, open nothing and show "Cannot Add New Pane".

#### Scenario: Beside the page
- **WHEN** the window shows "News" and the user presses Cmd+T, types `example.org` and presses Option+Return
- **THEN** a split shows "News" and `https://example.org/`, which is trailing and focused

#### Scenario: An open tab beside the page
- **WHEN** the window shows "News" and the user presses Cmd+T and Option+Return on the "Switch to Tab" row of "Docs"
- **THEN** a split shows "News" and "Docs", and no tab is created

#### Scenario: Already split
- **WHEN** the window shows a split and the user presses Cmd+T, types `example.org` and presses Option+Return
- **THEN** the command bar closes, "Cannot Add New Pane" shows, and no page opens

### Requirement: The colour of a site search
In a site search, the engine's name SHALL be white on a pill of the site's colour. The colour SHALL be Clair's own for a well-known site, whichever keyword its engine has; for any other, the main colour of the engine's icon; and the accent colour without an icon, or with one that's black, white or grey.

#### Scenario: A well-known site
- **WHEN** a new profile's user types `you` and presses Tab
- **THEN** "YouTube" shows on a red pill

#### Scenario: An engine the user added
- **WHEN** the user added an engine for a site they visited, whose favicon is green, types its keyword and presses Tab
- **THEN** the engine's name shows on a pill of that green

### Requirement: Entering and leaving a site search
As a site search is entered, its colour SHALL glow out from round the command bar and wash through it, fading within about a second. As it's entered or left, the command bar SHALL dip by about 1% and come back within 0.2 seconds. With Reduce Motion on, none of this SHALL happen.

#### Scenario: Entering
- **WHEN** a new profile's user types `you` and presses Tab
- **THEN** the command bar dips and comes back, and red glows round it and fades

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on, and the user types `you` and presses Tab
- **THEN** the red pill shows at once, and nothing glows or moves

## MODIFIED Requirements

### Requirement: Command bar appearance
The command bar SHALL float over the window, horizontally centered on the whole window and about a third of the way down, above the sidebar and the page, without dimming the page; over a split's pane, `split-view` says where. It SHALL have an icon ("The icon before the field"), the placeholder "Search or Enter URL…" (or "Search…" while searching a site by its keyword), and the results below the field.

#### Scenario: Position
- **WHEN** the command bar opens in a window that is wider than the command bar
- **THEN** it is centered on the window, not on the card, and the page behind it isn't dimmed

#### Scenario: Results appearing
- **WHEN** the user presses Cmd+L and starts typing
- **THEN** the field stays where it opened, and the results grow the panel downwards

#### Scenario: Window too narrow
- **WHEN** the command bar opens in a window narrower than its usual width
- **THEN** it shrinks to leave 40 points to the window's edge at each side

### Requirement: Suggestions from Chromium's autocomplete
As the user types, the command bar SHALL list suggestions from Chromium's autocomplete for the window's profile, from the sources the omnibox uses: what-you-typed, history, bookmarks, open tabs and the default search engine. A bookmark SHALL be suggested by its title or URL even if the user has never visited it, and a page that's both visited and bookmarked SHALL be listed once. The first row SHALL be selected.

#### Scenario: History match
- **WHEN** the user has visited `https://en.wikipedia.org/wiki/Arc` and types `wiki arc`
- **THEN** a row for that page is listed with its title and `en.wikipedia.org/wiki/Arc`

#### Scenario: Bookmark match
- **WHEN** the profile has a bookmark titled "Clair Reading List" for a page the user has never visited, and the user types `reading list`
- **THEN** a row for that bookmark is listed with its title and its address, and choosing it opens the page

#### Scenario: Search
- **WHEN** the user types `clair browser` and presses Return
- **THEN** the default search engine's results page for "clair browser" opens

#### Scenario: Search engine suggestions
- **WHEN** search suggestions are on and the user types `weather`
- **THEN** the rows include searches that the default search engine suggested, each with the search icon and the suggested query as its title, and choosing one opens the engine's results page for that query

#### Scenario: Incognito
- **WHEN** the command bar is used in an incognito window
- **THEN** it suggests from the incognito profile's autocomplete, which includes the regular profile's bookmarks, and what is typed isn't added to the regular profile's history

### Requirement: Switching to an open tab
A suggestion for a page that is already open in a tab of the same profile SHALL show "Switch to Tab" and an arrow at its end, and choosing it SHALL activate that tab, in its window, instead of opening the page again. Its icon SHALL be the page's favicon, or, for a page without one, a globe, as in Arc, not an icon for open tabs.

#### Scenario: Switching
- **WHEN** a tab has `https://example.com/` open and the user presses Cmd+T, types `example.com` and chooses the "Switch to Tab" row
- **THEN** that existing tab becomes active, and no tab is created

#### Scenario: Open tab without a favicon
- **WHEN** a tab that isn't active shows a page without a favicon, and the user presses Cmd+T
- **THEN** that tab's "Switch to Tab" row shows the globe

### Requirement: Keyboard control
Return SHALL choose the selected row, and Esc SHALL close the command bar, but in a site search ("Site search keywords"). Up and Down SHALL move the selection, from the last row to the first and back. With a modifier key, Up and Down SHALL move the caret or select text in the field, and leave the selection. While the arrow keys are on another row than the first, the field SHALL show that row's address, or its query for a search, and on the first row what the user typed.

#### Scenario: Choosing the second row
- **WHEN** the user types a query, presses Down and then Return
- **THEN** the second row's result opens

#### Scenario: Past the first row
- **WHEN** the user types a query that lists five rows and presses Up
- **THEN** the fifth row is selected and the field shows its address or query, and Down selects the first row and puts back the query

#### Scenario: With a modifier key
- **WHEN** the user types a query and presses Shift+Up
- **THEN** the field's text is selected, and the first row stays selected

### Requirement: Site search keywords
When the query starts with a search engine's keyword, the command bar SHALL offer "Search <engine>" with Tab, unless the arrow keys are on another row than the first. After Tab, the engine's name SHALL show before the field, and the rest of the query SHALL search that engine. Delete in the empty field SHALL leave keyword mode and put back what was typed for the keyword. Esc SHALL leave it too, back to how the command bar opened, and the next Esc SHALL close the command bar.

#### Scenario: Searching a site
- **WHEN** a search engine with keyword `wiki` is configured, and the user types `wiki`, presses Tab, types `Arc` and presses Return
- **THEN** that engine's results page for "Arc" opens

#### Scenario: Leaving keyword mode
- **WHEN** the user types `wiki`, presses Tab and then Delete
- **THEN** the engine's name leaves the field, the field reads `wiki`, and its placeholder is "Search or Enter URL…" again

#### Scenario: Esc in a site search
- **WHEN** the user presses Cmd+L on a page, types `wiki`, presses Tab, types `Arc` and presses Esc
- **THEN** the command bar stays open with the page's address selected in it, and Esc again closes it

#### Scenario: On another row
- **WHEN** the user types `wiki`, which offers "Search Wikipedia", and presses Down
- **THEN** the offer hides and Tab does nothing, and Up shows it again

### Requirement: Deleting a suggestion with the pointer
As in Arc, a suggestion that Chromium's autocomplete can delete, such as a page from history or an earlier search, SHALL show an × at its trailing end while the pointer is over its row and has selected it, with the tooltip "Delete Suggestion ⌥⌘⌫". Clicking the × SHALL delete the suggestion without confirmation and without choosing the row. Other rows, and every row listed with an empty query, SHALL show no ×.

#### Scenario: Deleting a page from history
- **WHEN** the user has visited `https://example.com/?probe`, types `probe`, rests the pointer on that page's row and clicks its ×
- **THEN** the row leaves the list, the command bar stays open, and typing `probe` again no longer suggests that page

#### Scenario: A page upgraded to HTTPS in this session
- **WHEN** the user has just opened `example.com/?probe` by typing it, so history holds both its `http://` and `https://` addresses, and deletes its row with the ×
- **THEN** typing `probe` again doesn't suggest the page under either address

#### Scenario: Deleting one after another
- **WHEN** the user moves the pointer over the third row and clicks its ×
- **THEN** the third row leaves the list, and the row that takes its place is selected and shows its × if it can be deleted

#### Scenario: A row that can't be deleted
- **WHEN** the pointer rests on the row searching the default engine for what was typed
- **THEN** the row shows no ×

#### Scenario: Empty query
- **WHEN** the user presses Cmd+T and rests the pointer on a tab's row or a most visited site's row
- **THEN** the row shows no ×
