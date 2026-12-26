# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
