## MODIFIED Requirements

### Requirement: The Peek's own toolbar
While the toolbar preference is on, a Peek SHALL have its own toolbar across the top of its card. It SHALL hold back, forward and reload at the same places relative to the Peek's leading edge as the tab's toolbar, and the link icon and host centred on the Peek, all acting on the Peek's page. It SHALL have no sidebar toggle, indicators or split button.

#### Scenario: Peek with the toolbar on
- **WHEN** the toolbar is shown and the user Shift+clicks a link to `iana.org`
- **THEN** the Peek's card starts with a toolbar showing back, forward, reload, `iana.org` centred on the Peek and the site-controls button, and the Peek's page is below it

#### Scenario: Going back in a Peek
- **WHEN** the user follows a link inside a Peek and clicks the Peek toolbar's back button
- **THEN** the Peek's page goes back, and the tab's page stays as it was

#### Scenario: Peek with the toolbar off
- **WHEN** the toolbar preference is off and a Peek opens
- **THEN** the Peek has no toolbar, and the sidebar's controls act on the Peek's page

## ADDED Requirements

### Requirement: Extensions and site controls in the Peek's toolbar
At its trailing end, the Peek's toolbar SHALL hold the site-controls button, as far from the Peek's edge as back is from the leading edge, then to its left the pinned extensions, as the tab's toolbar shows them. They SHALL act on the Peek's page. When a control would come too close to the host, the Peek's toolbar SHALL leave controls out as the tab's toolbar does ("Toolbar in a narrow window").

#### Scenario: Pinned extensions in a Peek
- **WHEN** two extensions are pinned, the toolbar is shown and a Peek opens
- **THEN** from the trailing end, the Peek's toolbar shows the site-controls button, then the second and first pinned extensions

#### Scenario: Running an extension on a Peek's page
- **WHEN** the user clicks a pinned extension's tile in the Peek's toolbar
- **THEN** its action runs on the Peek's page, not the parent's, and the Peek stays open

#### Scenario: Site controls in a Peek
- **WHEN** the user clicks the site-controls button in the Peek's toolbar
- **THEN** the Site Control Center opens below that button, for the Peek's page
