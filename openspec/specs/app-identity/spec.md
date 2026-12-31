# app-identity Specification

## Purpose

Defines Clair's product identity on macOS: its name, bundle and data identifiers, version scheme, and supported platform. These identifiers are fixed with the first shipped build and must stay stable for every later release.

## Requirements

### Requirement: Product name
The application SHALL present itself as "Clair". This applies to the app bundle name (`Clair.app`), the application menu title, the Dock, the About screen, and the window titles that Chromium would otherwise brand as "Chromium".

#### Scenario: App bundle and menu use the Clair name
- **WHEN** a user installs and launches the app
- **THEN** the installed bundle is `Clair.app`, the first menu bar item is titled "Clair", and its items read "About Clair", "Hide Clair" and "Quit Clair"

#### Scenario: No Chromium branding in user-facing chrome
- **WHEN** a user opens the About screen, the application menu, or a new window
- **THEN** none of them shows "Chromium" as the product name. The About screen may still label the Chromium version as the engine version and credit the Chromium open source project

### Requirement: Stable bundle identifier
The application SHALL use the bundle identifier `com.clairbrowser.clair`. Every helper app inside the bundle SHALL use an identifier prefixed with `com.clairbrowser.clair.`. These identifiers MUST NOT change in later releases.

#### Scenario: Main bundle identifier
- **WHEN** the `CFBundleIdentifier` of the shipped `Clair.app` is read
- **THEN** it is exactly `com.clairbrowser.clair`

#### Scenario: Helper bundle identifiers
- **WHEN** the bundle identifiers of all helper apps inside `Clair.app` are listed
- **THEN** each one starts with `com.clairbrowser.clair.`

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

### Requirement: Clair-specific keychain item
The application SHALL store its OS-encrypted storage key in the login keychain under the service name "Clair Safe Storage". It MUST NOT read or create the keychain items of other Chromium-based browsers, except that an import the user starts from a browser whose data is encrypted, such as Dia (`browser-import`), MAY read that browser's storage key, after macOS asks the user, only to read its data on this Mac. It MUST NOT create, change or keep a copy of that item.

#### Scenario: Keychain item on first launch
- **WHEN** Clair first needs to encrypt local data, such as cookies
- **THEN** a "Clair Safe Storage" item is created in the login keychain, and no "Chromium Safe Storage" item is created or read

#### Scenario: Importing from Dia
- **WHEN** the user imports from Dia and allows the keychain request
- **THEN** Clair reads "Dia Safe Storage" once for that import, leaves the item unchanged, and keeps no copy of it

### Requirement: Clair version scheme
The application SHALL report a Clair version in `MAJOR.MINOR.PATCH` form as its `CFBundleShortVersionString`. The version SHALL start at `0.1.0` and stay below `1.0.0` until the MVP release.

#### Scenario: First release version
- **WHEN** the first public release is published
- **THEN** its `CFBundleShortVersionString` is `0.1.0`

#### Scenario: Pre-MVP releases stay below 1.0.0
- **WHEN** any release before the MVP is published
- **THEN** its version is `0.y.z`

### Requirement: Monotonic build number
The application SHALL report an integer build number as its `CFBundleVersion`. Each release's build number SHALL be strictly greater than that of every earlier release.

#### Scenario: Later release has a larger build number
- **WHEN** two releases are published one after the other
- **THEN** the later release's `CFBundleVersion` is a larger integer than the earlier one's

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

### Requirement: About window shows both versions
"About Clair" in the application menu SHALL open Clair's own native About window, in the style of Arc's, rather than a browser tab. The window SHALL show the app icon, the name "Clair", the Clair version with its build number, and separately, labelled as the engine, the Chromium version Clair is built from. Chromium's About settings page, `chrome://settings/help`, SHALL keep showing both the Chromium version and the ungoogled-chromium revision.

#### Scenario: Opening About Clair
- **WHEN** a user chooses "About Clair" from the application menu
- **THEN** a native About window opens without opening a browser tab, and shows "Clair", the Clair version and build number, for example "Version 0.1.0 (123)", and separately the engine, for example "Chromium Engine Version 156.0.8078.47", followed by the copyright notice and the credits

#### Scenario: Opening About Clair again
- **WHEN** the About window is already open and the user chooses "About Clair" again
- **THEN** the same window comes to the front, and no second About window opens

#### Scenario: About Clair with no browser window open
- **WHEN** no browser window is open and the user chooses "About Clair"
- **THEN** the About window opens, and no browser window opens

#### Scenario: About settings page
- **WHEN** a user opens `chrome://settings/help`
- **THEN** it shows the Clair version and build type, for example "Version 0.1.0 (123) (Official Build) (arm64)", and separately the engine, for example "Engine: Chromium 156.0.8078.47 (ungoogled-chromium 156.0.8078.47-1)"

### Requirement: About window shows legal notices
The About window SHALL show Clair's copyright notice, and SHALL credit Chromium and the other open source software Clair is built from with links to their notices.

#### Scenario: Notices in the About window
- **WHEN** the About window is open
- **THEN** it shows the copyright notice and the credits for Chromium and the other open source software, each credit with its link

#### Scenario: Following a credits link
- **WHEN** the user clicks the link to Chromium's open source software in the About window
- **THEN** `chrome://credits` opens in a Clair browser tab

### Requirement: Supported platform
The application SHALL be built for Apple Silicon (arm64) only and SHALL declare a minimum macOS version of 15.6 (Sequoia).

#### Scenario: Architecture of shipped binaries
- **WHEN** the architectures of the shipped main executable and helper executables are inspected
- **THEN** each contains only an `arm64` slice

#### Scenario: Minimum macOS version declared
- **WHEN** the `LSMinimumSystemVersion` of the shipped `Clair.app` is read
- **THEN** it is `15.6`

### Requirement: Default browser registration as Clair
The application SHALL register as a web browser under its own bundle identifier, so that macOS lists it as "Clair" in the default web browser setting.

#### Scenario: Setting Clair as default browser
- **WHEN** a user picks "Clair" as the default web browser in System Settings
- **THEN** opening an `http` or `https` link from another app opens it in Clair
