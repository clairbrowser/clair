# Spec Delta

## MODIFIED Requirements

### Requirement: Isolated user data location
The application SHALL store profile data under `~/Library/Application Support/Clair` and caches under `~/Library/Caches/Clair`. It MUST NOT read from or write to the data directories of Chromium, Google Chrome, or other Chromium-based browsers, except through an explicit user-initiated import, and except for Google Chrome's native messaging folders, as `extensions` specifies.

#### Scenario: First launch creates the Clair data directory
- **WHEN** Clair is launched for the first time on a Mac with no previous Clair data
- **THEN** a default profile is created under `~/Library/Application Support/Clair`

#### Scenario: A first launch stays out of other browsers' folders
- **WHEN** Clair launches for the first time on a Mac where other Chromium-based browsers have data or configuration
- **THEN** it reads and writes none of it, apart from creating Google Chrome's native messaging folder for the user where Chrome's data folder has none. System-wide configuration that Chromium would read from `/Library/Application Support/Chromium`, `/Library/Application Support/Google/Chrome` or `/Library/Google` (initial preferences, external extensions, brand code and cloud management enrollment) comes only from `/Library/Application Support/Clair`, and Google Chrome's native messaging folders are read only once an extension connects to a host

#### Scenario: Web app shortcuts
- **WHEN** a user installs a web app
- **THEN** its shortcut goes in `~/Applications/Clair Apps.localized`

#### Scenario: The first run page
- **WHEN** Clair runs for the first time, or the user opens `chrome://ungoogled-first-run`
- **THEN** no first run page shows: a first run opens no tab at `chrome://ungoogled-first-run`, the URL doesn't load, and `chrome://chrome-urls` doesn't list it, so ungoogled-chromium's page, which names Chromium's dictionaries folder, isn't in Clair

#### Scenario: Side by side with another Chromium build
- **WHEN** Clair and an ungoogled-chromium or Chromium build are installed and running at the same time
- **THEN** both run as separate instances with separate profiles, and neither opens the other's profile or blocks its launch through the other's single-instance lock

### Requirement: Engine version preserved for web and extension compatibility
The Chromium version SHALL remain the version that websites and extensions see. The user agent MUST be the same as in the ungoogled-chromium release Clair is built from. Client hints MUST report that release's Chromium version, and SHALL name the brand "Google Chrome" at that version beside the brands the release reports. Neither SHALL name Clair, and extension `minimum_chrome_version` checks MUST compare against that Chromium version, never against the Clair version.

#### Scenario: User agent reports the Chromium version
- **WHEN** a website reads `navigator.userAgent` in Clair built from ungoogled-chromium `156.0.8078.47-1`
- **THEN** it contains the same `Chrome/156` version token as that ungoogled-chromium build, and it does not contain the Clair version

#### Scenario: Brands a page reads
- **WHEN** a page on a secure origin reads `navigator.userAgentData.brands` in Clair built from Chromium 159
- **THEN** the list has "Google Chrome" and "Chromium", both at version `159`, and no brand names Clair

#### Scenario: Full versions
- **WHEN** a page asks `navigator.userAgentData.getHighEntropyValues` for `fullVersionList`
- **THEN** "Google Chrome" and "Chromium" have the same full version, the engine's Chromium version

#### Scenario: Brands a server receives
- **WHEN** Clair requests a page over HTTPS
- **THEN** the `Sec-CH-UA` header names the same brands and versions as `navigator.userAgentData.brands`

#### Scenario: Extension minimum version check
- **WHEN** a user installs an extension that declares `minimum_chrome_version` of `150`
- **THEN** the installation is allowed, because the Chromium version (156) meets it, even though the Clair version is `0.1.0`
