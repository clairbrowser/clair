# Spec Delta

## ADDED Requirements

### Requirement: The Site Control Center's motion
As it opens, the Site Control Center SHALL fade in while it grows from a little smaller, from its arrow's tip, and as it closes, it SHALL fade out while it shrinks back there, each over about 0.05 seconds, as Arc's popovers and the plus menu (`sidebar`) do. With Reduce Motion on, it SHALL show and go at once.

#### Scenario: Opening
- **WHEN** the user clicks the site-controls button
- **THEN** the Site Control Center fades in, growing from its arrow's tip

#### Scenario: Closing
- **WHEN** the Site Control Center is open and the user presses Esc or clicks the page
- **THEN** it fades out, shrinking towards its arrow's tip, and the click acts on the page without waiting for it

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user opens the Site Control Center and closes it
- **THEN** it shows at once and goes at once, without a fade or a change of size

### Requirement: Settings section
After the grid of extensions and above the footer, the Site Control Center SHALL show a section headed "Settings", which holds the settings Clair keeps for the site of the active tab's page. The section SHALL be hidden while it has no row to show.

#### Scenario: A page with no site settings
- **WHEN** the Site Control Center opens on `https://example.com/`, which has no row to show
- **THEN** it shows no "Settings" heading, and the footer follows the grid

#### Scenario: A page with one
- **WHEN** the Site Control Center opens on `https://www.netflix.com/`
- **THEN** the "Settings" heading shows under the grid, with its row below it

### Requirement: Suggest Opening in Safari switch
The "Settings" section SHALL show a row labelled "Suggest Opening in Safari" with a standard macOS switch at its trailing edge, on while the protected media message may show on the page's site (`protected-media`) and off while it may not. The row SHALL show when the page matches a known service, when the message has shown for the page, or when the site's setting is off, and SHALL be hidden otherwise.

#### Scenario: A known service
- **WHEN** the Site Control Center opens on `https://open.spotify.com/`
- **THEN** the row shows with its switch on

#### Scenario: A page where the message showed
- **WHEN** the message showed on an unlisted page because it tried to play protected media, and the Site Control Center opens there
- **THEN** the row shows with its switch on

#### Scenario: A site turned off earlier
- **WHEN** the setting for an unlisted site is off and the Site Control Center opens on one of its pages
- **THEN** the row shows with its switch off

#### Scenario: An ordinary page
- **WHEN** the Site Control Center opens on `https://example.com/`, where no message has shown
- **THEN** the row doesn't show

### Requirement: Changing the Suggest Opening in Safari switch
Turning the switch off SHALL turn the message off for the page's site, and turning it on SHALL allow it again. Either SHALL leave the Site Control Center open and the page as it is. Turning it on SHALL NOT show the message at once: it shows the next time `protected-media` calls for it.

#### Scenario: Turning it off
- **WHEN** the user turns the switch off on `https://www.netflix.com/browse`
- **THEN** the Site Control Center stays open, the page doesn't reload, and Netflix's pages show no message from then on

#### Scenario: A subdomain later
- **WHEN** the switch was turned off on `https://www.netflix.com/` and the Site Control Center opens on `https://help.netflix.com/`
- **THEN** the row shows with its switch off

#### Scenario: Turning it back on
- **WHEN** the user turns the switch on again on a Netflix page
- **THEN** no message shows then, and one shows the next time a tab arrives at Netflix
