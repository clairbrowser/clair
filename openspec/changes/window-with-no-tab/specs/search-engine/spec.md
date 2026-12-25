# Spec Delta

## MODIFIED Requirements

### Requirement: Google is the default search engine
A new profile's default search engine SHALL be Google, in every country, and Clair SHALL NOT show Chromium's search engine choice screen. A search SHALL open `https://www.google.com/search` with the query in its `q` parameter, without Chromium's tracking, experiment or client parameters. The New Tab page, and a window with no tab (`spaces`, "A window with no tab"), SHALL show Clair's own logo and shortcuts (`new-tab-page`), whatever the default search engine, with no Google logo, search box, Lens or voice search.

#### Scenario: Searching from the command bar
- **WHEN** a new profile's user types `clair browser` in the command bar and presses Return
- **THEN** the tab opens `https://www.google.com/search?q=clair+browser`, and the address has no `rlz`, `aqs`, `sourceid`, `client` or `gs_lcrp` parameter

#### Scenario: A country with a choice screen
- **WHEN** Clair starts with a new profile in a country where Chromium shows its search engine choice screen, such as Germany
- **THEN** no choice screen appears and Google is the default search engine

#### Scenario: Site search keyword
- **WHEN** the user types `google.com`, presses Tab, types `Arc` and presses Return
- **THEN** Google's results page for "Arc" opens

#### Scenario: New Tab page
- **WHEN** a new profile's window shows no tab, or a tab opened on `chrome://newtab`
- **THEN** it shows Clair's logo and shortcuts, with no Google logo or search box

#### Scenario: New Tab page with another search engine
- **WHEN** the user makes DuckDuckGo the default search engine and opens a new window
- **THEN** it shows the same logo and shortcuts as with Google
