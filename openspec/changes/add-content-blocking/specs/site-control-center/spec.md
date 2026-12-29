# Spec Delta

## MODIFIED Requirements

### Requirement: Settings section
After the grid of extensions and above the footer, the Site Control Center SHALL show a section headed "Settings", which holds the settings Clair keeps for the site of the active tab's page. The section SHALL be hidden while it has no row to show.

#### Scenario: A page with no site settings
- **WHEN** the Site Control Center opens on the new tab page, which has no row to show
- **THEN** it shows no "Settings" heading, and the footer follows the grid

#### Scenario: A page with one
- **WHEN** the Site Control Center opens on `https://example.com/`
- **THEN** the "Settings" heading shows under the grid, with "Block Ads & Trackers" below it

#### Scenario: A page with two
- **WHEN** the Site Control Center opens on `https://www.netflix.com/`
- **THEN** "Block Ads & Trackers" shows under the heading, and "Suggest Opening in Safari" below it

## ADDED Requirements

### Requirement: Block Ads & Trackers switch
The "Settings" section SHALL show, first, a row labelled "Block Ads & Trackers" with a standard macOS switch at its trailing edge. While at least one category of content blocking is on (`content-blocking`), the switch SHALL be on when the site of the active tab's page isn't excluded and off when it is; "The switch while nothing is blocked" covers the rest. The row SHALL be hidden for pages that aren't `http` or `https`. A click on the label SHALL turn the switch, as one on the switch does.

#### Scenario: A site that isn't excluded
- **WHEN** "Block ads" is on and the Site Control Center opens on `https://example.com/`
- **THEN** the row shows under the "Settings" heading with its switch on

#### Scenario: The new tab page
- **WHEN** the active tab is the new tab page and the Site Control Center opens
- **THEN** it shows no "Block Ads & Trackers" row

### Requirement: Switching blocking off for a site
Turning the switch off SHALL exclude the page's site from every category of content blocking, cookie banners and pop-ups included; turning it on SHALL stop excluding it. Either SHALL reload the active tab, so the page shows the change, and leave the Site Control Center open. Other open tabs of the site SHALL change when they next load.

#### Scenario: Turning it off
- **WHEN** the user turns the switch off on `https://news.example.com/article`
- **THEN** `example.com` is excluded, the tab reloads with nothing blocked, and the Site Control Center stays open

#### Scenario: Turning it back on
- **WHEN** the user then turns the switch on
- **THEN** `example.com` is no longer excluded, and the tab reloads with blocking applied

#### Scenario: A page on localhost
- **WHEN** the user turns the switch off on `http://localhost:3000/`
- **THEN** `localhost` is excluded, and the tab reloads with nothing blocked

#### Scenario: Opening it on a subdomain later
- **WHEN** `example.com` is excluded and the Site Control Center opens on `https://shop.example.com/`
- **THEN** the switch is off

### Requirement: The switch while nothing is blocked
While every category of content blocking is off, the switch SHALL show off and SHALL be disabled, and the site's exclusion SHALL stay as it was.

#### Scenario: All categories off
- **WHEN** the user turned "Block ads", "Block trackers" and "Block cookie banners" off and opens the Site Control Center on `https://example.com/`
- **THEN** the row's switch is off, and a click on it or on its label changes nothing

#### Scenario: A category turned back on
- **WHEN** `example.com` was excluded, every category was turned off, and "Block ads" is turned on again
- **THEN** the switch on `example.com` is off and can be changed, and the site is still excluded
