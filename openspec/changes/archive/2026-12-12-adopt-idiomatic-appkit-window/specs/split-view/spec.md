# Spec Delta

## ADDED Requirements

### Requirement: Pane headers in a narrow pane
A pane too narrow for its header SHALL leave out more than `page-toolbar` does. Once its host has been cut short, with an ellipsis, down to no room, the host SHALL be hidden, and then its buttons SHALL go too, from the host outwards, × last, each whole or not shown, never cut or overlapping. Each SHALL return as the pane widens. The panes SHALL keep their ratio meanwhile, as "Resizing the panes" says.

#### Scenario: A small pane in a small window
- **WHEN** the user drags a split's divider in a wide window until the trailing pane is at its narrowest, and then drags the window down to its smallest size
- **THEN** the panes keep their ratio, the trailing pane's header shows only the buttons that fit whole, × the last of them to go, and no button of either header is cut or overlaps another

#### Scenario: Widening again
- **WHEN** the user then widens the window
- **THEN** the trailing pane's header gets its buttons back as they fit, × first and the one nearest the host last; only once all of them are back does its host return, cut short until it has room; and last come the controls `page-toolbar` leaves out

## MODIFIED Requirements

### Requirement: Pane headers
While the page is split, each pane SHALL have a header, whatever the toolbar preference, laid out as the toolbar (`page-toolbar`), holding back, forward, the link icon, the host and ×, with × nearest its trailing edge. With the toolbar on, the leading pane's SHALL also lead with the sidebar toggle. The focused pane's SHALL also show reload and, left of ×, spaced as the toolbar's controls, the split button, site controls, pinned extensions and indicators, as in Arc.

#### Scenario: Headers of a split
- **WHEN** the toolbar preference is on and the window shows a split with the trailing pane focused
- **THEN** the leading pane's header shows the sidebar toggle, back, forward, the link icon, its host and ×, and the trailing pane's shows back, forward, reload, the link icon, its host, the indicators, pinned extensions, site controls, the split button and ×

#### Scenario: Toolbar preference off
- **WHEN** the toolbar preference is off and the user makes a split
- **THEN** both panes show headers without the sidebar toggle, and the sidebar keeps its top row's height and hide-sidebar button, its URL field, showing the focused pane's URL, and its pinned extensions, as in Arc, so nothing in it moves; only back, forward and reload leave its top row until the split ends

#### Scenario: Bubbles with the toolbar off
- **WHEN** the toolbar preference is off, the window shows a split, and the user clicks a pinned extension or the site-controls button in the sidebar
- **THEN** its popup or the Site Control Center opens beside the sidebar's control, as without a split; clicking one in the focused pane's header opens it there instead
