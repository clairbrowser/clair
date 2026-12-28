# protected-media

## ADDED Requirements

### Requirement: The corner notice waits for an answer
The corner notice SHALL stay until the user presses its button or its close button, or sends it away, or another notice takes its place (`browser-window`). It SHALL go, as the balloon does, when the tab's page goes to another site, another tab becomes the active one, or the site's setting is turned off.

#### Scenario: Waiting for an answer
- **WHEN** the corner notice shows and the user does nothing for a minute
- **THEN** it still shows, with a close button that closes it

#### Scenario: Another tab
- **WHEN** the corner notice shows and the user selects another tab
- **THEN** the notice leaves

## MODIFIED Requirements

### Requirement: The message without a site-controls button
When the tab's page has no site-controls button that can show, as with the toolbar and the sidebar both hidden or the page in full screen, the message SHALL show as Clair's notice in the page's corner instead: "Can't play protected media" with a button "Open in Safari".

#### Scenario: Toolbar and sidebar hidden
- **WHEN** the toolbar and the sidebar are hidden and the user opens `https://www.netflix.com/`
- **THEN** the corner notice shows "Can't play protected media" with "Open in Safari", and no balloon shows
