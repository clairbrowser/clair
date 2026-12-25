# Spec Delta

## ADDED Requirements

### Requirement: The toolbar with no tab
In a window with no tab (`spaces`, "A window with no tab"), the toolbar SHALL show "Search or Enter URL…" where the page's host goes, which a click opens the command bar from, empty (`command-bar`), and no button that copies the URL. Its other controls SHALL stay in their places; back, forward, reload, the site-controls button and the split button SHALL be dimmed and inert.

#### Scenario: No tab
- **WHEN** the toolbar is shown and the window shows no tab
- **THEN** the toolbar reads "Search or Enter URL…" with no button that copies the URL, and back, forward, reload, the site-controls button and the split button are dimmed and do nothing

#### Scenario: A tab shows
- **WHEN** the user then selects the tab "Docs"
- **THEN** the toolbar shows its host, and the site-controls button and the split button work again
