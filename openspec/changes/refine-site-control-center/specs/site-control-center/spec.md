## ADDED Requirements

### Requirement: Every row of the grid shows
The Site Control Center SHALL show every row of the grid at once: the popover SHALL grow with the rows, and nothing in it SHALL scroll.

#### Scenario: Many extensions
- **WHEN** the Site Control Center opens with 40 extensions
- **THEN** all 11 rows show, the plus tile among them, and nothing in the popover scrolls

### Requirement: Badges and missing icons in the grid
A tile SHALL show the badge text the extension sets for its action, over the icon as the sidebar's and the toolbar's tiles do, and that text SHALL be its VoiceOver value. The tile of an extension without an icon SHALL show a filled puzzle piece.

#### Scenario: An extension with a badge
- **WHEN** an extension sets its action's badge text to "3" and the Site Control Center opens
- **THEN** its tile shows "3" on its icon, beside the pin badge

#### Scenario: An extension without an icon
- **WHEN** the Site Control Center opens with an extension that has no icon
- **THEN** its tile shows the `puzzlepiece.extension.fill` symbol

### Requirement: The connection in the pill
The pill SHALL say whether the page's connection is secure, with a closed lock and "Secure" or an open lock and "Not Secure", and SHALL follow the page as that changes. It SHALL say "Secure" for an `https:` page that Chromium doesn't rate as not secure and for an extension's own page, and "Not Secure" for any other.

#### Scenario: A secure page
- **WHEN** the active tab shows `https://example.com/` and the Site Control Center opens
- **THEN** the pill reads "Secure" beside a closed lock

#### Scenario: A certificate error
- **WHEN** the active tab shows an HTTPS page the user reached past a certificate warning
- **THEN** the pill reads "Not Secure" beside an open lock

#### Scenario: Plain HTTP
- **WHEN** the active tab shows `http://example.com/`, or a page from this Mac such as `http://localhost:3000/`
- **THEN** the pill reads "Not Secure" beside an open lock

## MODIFIED Requirements

### Requirement: Suggest Opening in Safari switch
The "Settings" section SHALL show a row labelled "Suggest Opening in Safari" with a standard macOS switch at its trailing edge, on while the protected media message may show on the page's site (`protected-media`) and off while it may not. The row SHALL show when the page matches a known service, when the message has shown for the page, or when the site's setting is off, and SHALL be hidden otherwise. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A known service
- **WHEN** the Site Control Center opens on `https://open.spotify.com/`
- **THEN** the row shows with its switch on

#### Scenario: A page where the message showed
- **WHEN** the message showed on an unlisted page because it tried to play protected media, and the Site Control Center opens there
- **THEN** the row shows with its switch on

#### Scenario: A site turned off earlier
- **WHEN** the setting for an unlisted site is off and the Site Control Center opens on one of its pages
- **THEN** the row shows with its switch off

#### Scenario: Clicking the label
- **WHEN** the row shows with its switch on and the user clicks "Suggest Opening in Safari"
- **THEN** the switch turns off, and the Site Control Center stays open

#### Scenario: An ordinary page
- **WHEN** the Site Control Center opens on `https://example.com/`, where no message has shown
- **THEN** the row doesn't show

### Requirement: Site Info
The Site Control Center's footer SHALL have a pill for the page's site. Clicking it SHALL close the Site Control Center and open Chromium's page info for the active tab, attached to the site-controls button, showing its connection security and permissions. The pill's VoiceOver hint SHALL be "Site Info". The pill SHALL be hidden for `chrome:`, `devtools:`, `view-source:` and `file:` pages.

#### Scenario: HTTPS page
- **WHEN** the active tab shows an HTTPS page and the user clicks the pill
- **THEN** the Site Control Center closes, and page info opens attached to the site-controls button and shows that the connection is secure

#### Scenario: New tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** its footer shows no pill
