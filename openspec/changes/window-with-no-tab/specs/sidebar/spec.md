# Spec Delta

## MODIFIED Requirements

### Requirement: URL field
Below the top row, the sidebar SHALL show the active tab's host without a leading `www.`, or its full URL for pages without a host such as `chrome://` pages and files, with a search icon and "Search or Enter URL…" for a new tab page. Clicking the field SHALL open the command bar on the current URL, and its context menu SHALL offer Copy URL while there is a URL to copy. While the pointer is over the field, its background SHALL darken. While the toolbar shows, the field SHALL be its host instead.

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

## ADDED Requirements

### Requirement: The sidebar's controls with no tab
In a window with no tab (`spaces`, "A window with no tab"), the URL field SHALL show the search icon and "Search or Enter URL…", and clicking it SHALL open the command bar empty, for a new tab (`command-bar`). Back, forward and reload SHALL be dimmed and inert.

#### Scenario: The URL field
- **WHEN** a window shows no tab
- **THEN** the URL field shows the search icon and "Search or Enter URL…", and clicking it opens the command bar empty

#### Scenario: The navigation buttons
- **WHEN** a window shows no tab
- **THEN** back, forward and reload are dimmed, and clicking them does nothing
