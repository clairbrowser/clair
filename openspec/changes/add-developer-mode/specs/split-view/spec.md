# Spec Delta

## MODIFIED Requirements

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
