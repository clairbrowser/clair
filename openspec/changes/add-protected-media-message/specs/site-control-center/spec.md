# Spec Delta

## MODIFIED Requirements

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
