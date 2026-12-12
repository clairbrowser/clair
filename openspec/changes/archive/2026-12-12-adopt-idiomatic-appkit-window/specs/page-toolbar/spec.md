# Spec Delta

## MODIFIED Requirements

### Requirement: Toolbar placement
The toolbar SHALL sit inside the card, across its top, as tall as its controls need at the system's regular control size, with a line of about 5% black at its bottom edge, over the page's top row. The page SHALL fill the card below the toolbar. The card's own frame SHALL be the same with the toolbar shown or not. The toolbar's background SHALL be a fixed light grey, Arc's on most pages, not a colour taken from the page. It SHALL show in window full screen and hide while a page is in full screen.

#### Scenario: Toolbar shown
- **WHEN** a window shows the toolbar with the sidebar shown
- **THEN** the card has the frame it has without the toolbar, the toolbar spans its top edge to edge, and the page's viewport starts at the toolbar's bottom edge, its top row under the toolbar's line

#### Scenario: Page with a coloured header
- **WHEN** the active page starts with an orange header
- **THEN** the toolbar keeps its grey, and the line below it darkens the page's top row slightly

#### Scenario: Page full screen
- **WHEN** a video on the page enters full screen
- **THEN** the toolbar is hidden and the video fills the screen, and the toolbar returns when full screen ends

### Requirement: Toolbar controls
The toolbar SHALL hold, from its leading edge, the sidebar toggle, back, forward and reload, and the host in the middle. At its trailing end it SHALL hold the split button (`split-view`) nearest the card's edge, as in Arc, then to its left the site-controls button, the pinned extensions and the permission indicators. Both groups SHALL be evenly spaced, alike, with the same margin from the card's edges, and every control SHALL be vertically centred in the toolbar.

#### Scenario: Leading controls
- **WHEN** a window shows the toolbar, with the sidebar shown or hidden
- **THEN** the sidebar toggle, back, forward and reload sit at the toolbar's leading end in that order, evenly spaced, in the same place relative to the card's leading edge

#### Scenario: Trailing controls
- **WHEN** the active tab uses the camera and two extensions are pinned
- **THEN** from the trailing end, the toolbar shows the split button, the site-controls button, the second and first pinned extensions and the camera indicator, in that order, evenly spaced, with the split button as far from the card's trailing edge as the sidebar toggle is from its leading edge

### Requirement: Toolbar in a narrow window
When a control would come too close to the host centred on the card, the toolbar SHALL leave controls out on that side, as Arc does: at its trailing end the pinned extensions, starting with the one farthest from the site-controls button; at its leading end reload together with the link icon. The host SHALL stay centred, and SHALL be truncated only once the side that's too close has nothing left to leave out. Left-out extensions SHALL stay reachable from the Site Control Center.

#### Scenario: Leading side first
- **WHEN** two extensions are pinned, the sidebar is shown, and the window is narrowed until the leading group would touch the host while the trailing group still has room
- **THEN** the toolbar leaves out reload and the link icon, keeps both extensions, and shows the host whole, centred on the card

#### Scenario: One extension too many
- **WHEN** two extensions are pinned, the sidebar is shown, and the window is narrowed further, until the trailing group would touch the host
- **THEN** the toolbar leaves out the extension farther from the site-controls button and keeps the other, with the host still centred on the card

#### Scenario: Sidebar hidden
- **WHEN** two extensions are pinned and the user hides the sidebar of a window whose toolbar had left controls out, so that the card is wide enough for all of them again
- **THEN** the toolbar shows every control, with the host whole and centred on the card

#### Scenario: Left-out extension
- **WHEN** the toolbar has left out a pinned extension and the user opens the Site Control Center
- **THEN** the extension's tile is in its grid and runs its action
