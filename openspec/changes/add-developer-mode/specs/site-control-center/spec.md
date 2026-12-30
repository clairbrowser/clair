# Spec Delta

## ADDED Requirements

### Requirement: Settings for the page's site
After the grid of extensions and above the footer, the Site Control Center SHALL show a section headed "Settings", which holds the settings Clair keeps for the site of the active tab's page. The section SHALL be hidden while it has no row to show.

#### Scenario: A page with no site settings
- **WHEN** the Site Control Center opens on the new tab page, which has no row to show
- **THEN** it shows no "Settings" heading, and the footer follows the grid

#### Scenario: A page with two
- **WHEN** the Site Control Center opens on `https://example.com/`
- **THEN** the "Settings" heading shows under the grid, with "Developer Mode" below it, then "Block Ads & Trackers"

#### Scenario: A page with three
- **WHEN** the Site Control Center opens on `https://www.netflix.com/`
- **THEN** "Developer Mode" shows under the heading, then "Block Ads & Trackers", then "Suggest Opening in Safari"

### Requirement: Developer Mode switch
The "Settings" section SHALL show, first, as in Arc, a row labelled "Developer Mode" with a standard macOS switch at its trailing edge, on while the page's site is in developer mode (`developer-mode`). The row SHALL be hidden for pages that aren't `http` or `https`. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A local page
- **WHEN** the Site Control Center opens on `http://localhost:3000/`, where the user changed nothing
- **THEN** the row shows first under the "Settings" heading, with its switch on

#### Scenario: Another site
- **WHEN** the Site Control Center opens on `https://example.com/`, where the user changed nothing
- **THEN** the row shows with its switch off

#### Scenario: The new tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** it shows no "Developer Mode" row

### Requirement: Changing the Developer Mode switch
Turning the switch SHALL turn developer mode on or off for the page's site at once, without reloading the page. The Site Control Center SHALL stay open while the site-controls button it opened from still shows, and SHALL close with that button otherwise.

#### Scenario: From the sidebar
- **WHEN** the toolbar is off, the sidebar is shown, and the user opens the Site Control Center from the URL field on `https://example.com/` and turns the switch on
- **THEN** the developer bar shows over the page, and the Site Control Center stays open beside the sidebar's button

#### Scenario: From the toolbar
- **WHEN** the toolbar is on, and the user opens the Site Control Center from it on `https://example.com/` and turns the switch on
- **THEN** the developer bar takes the toolbar's place, and the Site Control Center closes

## MODIFIED Requirements

### Requirement: Block Ads & Trackers switch
The "Settings" section SHALL show, second, a row labelled "Block Ads & Trackers" with a standard macOS switch at its trailing edge. While at least one category of content blocking is on (`content-blocking`), the switch SHALL be on when the site of the active tab's page isn't excluded and off when it is; "The switch while nothing is blocked" covers the rest. The row SHALL be hidden for pages that aren't `http` or `https`. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A site that isn't excluded
- **WHEN** "Block ads" is on and the Site Control Center opens on `https://example.com/`
- **THEN** the row shows under the "Settings" heading with its switch on

#### Scenario: The new tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** it shows no "Block Ads & Trackers" row

## REMOVED Requirements

### Requirement: Settings section
**Reason**: Every website now has at least two settings, so its scenario of a page with one no longer exists.
**Migration**: "Settings for the page's site" says the same of the section, with "Developer Mode" first.
