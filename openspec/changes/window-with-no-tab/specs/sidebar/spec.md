# Spec Delta

## MODIFIED Requirements

### Requirement: URL field
Below the top row, the sidebar SHALL show the active tab's host without a leading `www.`, or its full URL for pages without a host such as `chrome://` pages and files, with a search icon and "Search or Enter URL…" for a new tab page and in a window with no tab (`spaces`, "A window with no tab"). Clicking the field SHALL open the command bar on the current URL, or empty in a window with no tab (`command-bar`), and its context menu SHALL offer Copy URL while there is a URL to copy. While the pointer is over the field, its background SHALL darken. While the toolbar shows, the field SHALL be its host instead.

#### Scenario: Web page
- **WHEN** the active tab shows `https://news.ycombinator.com/item?id=1`
- **THEN** the URL field reads `news.ycombinator.com`

#### Scenario: Host with www
- **WHEN** the active tab shows `https://www.apple.com/mac/`
- **THEN** the URL field reads `apple.com`

#### Scenario: Clicking the field
- **WHEN** the user clicks the URL field
- **THEN** the command bar opens with the tab's full URL selected

#### Scenario: Copying the URL
- **WHEN** the toolbar is off, the pointer is over the URL field and the user clicks its copy button
- **THEN** the tab's full URL is on the pasteboard, and Arc's "Copied Current URL" popup shows in the card's top-trailing corner

#### Scenario: No tab
- **WHEN** a window shows no tab
- **THEN** the URL field shows the search icon and "Search or Enter URL…", and clicking it opens the command bar empty

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown
- **THEN** the sidebar shows no URL field, and the toolbar shows the host

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split with "Docs" focused
- **THEN** the sidebar's URL field shows "Docs"'s host where it was, and each pane's header shows its own host

### Requirement: URL field buttons
While the toolbar is off and the pointer is anywhere over the key window's sidebar, the URL field's trailing end SHALL show a copy button and the site-controls button, fading in and out. While the toolbar shows, its buttons SHALL always show (`page-toolbar`). In a window with no tab, the URL field SHALL show neither button.

#### Scenario: Pointer over the tab list
- **WHEN** the toolbar is off and the pointer moves over the tab list of the key window
- **THEN** the URL field shows its copy and site-controls buttons

#### Scenario: No tab
- **WHEN** the toolbar is off, the window shows no tab, and the pointer moves over the sidebar
- **THEN** the URL field shows no copy button and no site-controls button

### Requirement: Navigation controls
The sidebar's top row SHALL hold, after the window controls, a button that hides the sidebar, then back, forward and reload. Back and forward SHALL be dimmed and inert when the active tab can't go that way. In a window with no tab (`spaces`, "A window with no tab"), back, forward and reload SHALL all be dimmed and inert. Reload SHALL become stop while the active tab loads. In a sidebar too narrow for it, as in Arc, the row SHALL hold back, forward and a menu offering reload (or stop) and Hide Sidebar. The toolbar SHALL take all but the window controls, and a split's pane headers back, forward and reload.

#### Scenario: Going back
- **WHEN** the user has followed a link in the active tab and clicks back
- **THEN** the tab returns to the previous page, and forward becomes available

#### Scenario: Loading
- **WHEN** the active tab starts loading a page
- **THEN** reload shows as stop until loading ends, and clicking it stops the load

#### Scenario: No tab
- **WHEN** a window shows no tab
- **THEN** back, forward and reload are dimmed, and clicking them does nothing

#### Scenario: Narrow sidebar
- **WHEN** the toolbar is off and the user narrows the sidebar until the hide-sidebar button, back, forward and reload no longer fit after the window controls
- **THEN** the top row shows back, forward and a "More" menu with Reload and Hide Sidebar

#### Scenario: Toolbar shown
- **WHEN** the toolbar is shown
- **THEN** the sidebar's top row shows only the window controls, and the hide-sidebar button, back, forward and reload are in the toolbar

#### Scenario: A split with the toolbar off
- **WHEN** the toolbar is off and the window shows a split
- **THEN** the sidebar's top row shows the window controls and the hide-sidebar button where they were, and back, forward and reload are in the pane headers
