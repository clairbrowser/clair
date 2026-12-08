# Spec Delta

## MODIFIED Requirements

### Requirement: Isolated user data location
The application SHALL store profile data under `~/Library/Application Support/Clair` and caches under `~/Library/Caches/Clair`. It MUST NOT read from or write to the data directories of Chromium, Google Chrome, or other Chromium-based browsers, except through an explicit user-initiated import.

#### Scenario: First launch creates the Clair data directory
- **WHEN** Clair is launched for the first time on a Mac with no previous Clair data
- **THEN** a default profile is created under `~/Library/Application Support/Clair`

#### Scenario: A first launch stays out of other browsers' folders
- **WHEN** Clair launches for the first time on a Mac where other Chromium-based browsers have data or configuration
- **THEN** it reads and writes none of it. System-wide configuration that Chromium would read from `/Library/Application Support/Chromium`, `/Library/Application Support/Google/Chrome` or `/Library/Google` (initial preferences, external extensions, native messaging hosts, brand code and cloud management enrollment) comes only from `/Library/Application Support/Clair`

#### Scenario: Web app shortcuts
- **WHEN** a user installs a web app
- **THEN** its shortcut goes in `~/Applications/Clair Apps.localized`

#### Scenario: The first run page
- **WHEN** Clair runs for the first time, or the user opens `chrome://ungoogled-first-run`
- **THEN** no first run page shows: a first run opens no tab at `chrome://ungoogled-first-run`, the URL doesn't load, and `chrome://chrome-urls` doesn't list it, so ungoogled-chromium's page, which names Chromium's dictionaries folder, isn't in Clair

#### Scenario: Side by side with another Chromium build
- **WHEN** Clair and an ungoogled-chromium or Chromium build are installed and running at the same time
- **THEN** both run as separate instances with separate profiles, and neither opens the other's profile or blocks its launch through the other's single-instance lock
