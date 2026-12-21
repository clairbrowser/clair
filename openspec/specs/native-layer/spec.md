# native-layer Specification

## Purpose

Defines Clair's native layer: a Swift framework that Chromium loads at start-up, and the contract it uses to reach Chromium.

## Requirements

### Requirement: Native framework loaded at start-up
Clair SHALL load its native framework, `ClairUI.framework`, from `Clair.app/Contents/Frameworks` during start-up, after Chromium has created its main menu and before it opens the first browser window. When the framework is absent, as in a bare engine build, Chromium SHALL start normally without it, open its own browser windows, and log that it is missing. When the framework is present but fails to load, Clair SHALL log why, show an alert, and quit without opening a browser window.

#### Scenario: Packaged app
- **WHEN** a packaged `Clair.app` is launched
- **THEN** `ClairUI.framework` is loaded, its update items appear in the Clair application menu, and the first browser window is the native window

#### Scenario: Bare engine
- **WHEN** an engine build without `ClairUI.framework` is launched for its smoke test
- **THEN** it starts and renders a page in Chromium's own window with Chromium's stock menus, and logs that the native layer is missing

#### Scenario: Framework fails to load
- **WHEN** `Clair.app` contains a `ClairUI.framework` that can't be loaded, for example because its binary is damaged
- **THEN** Clair logs the loader's error, shows an alert that it couldn't start its interface, and quits without opening a browser window

### Requirement: One contract between Chromium and the native layer
The native layer SHALL reach Chromium only through the Objective-C protocols declared in `native/ClairHost.h`, and Chromium SHALL reach the native layer only through the entry point that header declares and the objects it returns. The contract SHALL cover at least what the updater needs, opening a URL in a browser tab, and everything the native window needs.

#### Scenario: Contract contents
- **WHEN** `native/ClairHost.h` is read
- **THEN** it covers the graceful relaunch that restores the session, whether a silent relaunch is safe (no download in progress, no incognito window, no audible or capturing tab), the Chromium and ungoogled-chromium versions, opening a URL in a browser tab, and, for the native window: creating and closing windows, each window's tabs and their state, the active page's view and its docked DevTools, navigation, find, autocomplete, downloads, extension actions, extension install and remove confirmations, extension context menus, infobars, toasts, where Chromium's bubbles attach, and each tab's media playback: whether it plays or has paused media the browser can control, which track actions its page offers, and playing, pausing and changing track

#### Scenario: Relaunch from the native layer
- **WHEN** the native layer asks the host to relaunch
- **THEN** Chromium runs its own graceful relaunch, including its quit confirmations, and restores the previous session

#### Scenario: Opening a URL from the native layer
- **WHEN** the native layer asks the host to open a URL, including a `chrome://` URL
- **THEN** Chromium opens it in a new foreground tab of the most recently active browser window, or in a new browser window if none is open

#### Scenario: Window created by Chromium
- **WHEN** Chromium creates a normal browser window, for a new window, session restore, an extension's `chrome.windows.create` or a link opened in a new window
- **THEN** it asks the native layer for that window through the contract, and the native layer creates and shows it

#### Scenario: Contract change
- **WHEN** `native/ClairHost.h` changes
- **THEN** the engine key changes, so a new engine is built for the new contract

#### Scenario: Extension confirmation answered
- **WHEN** Chromium asks the native layer to confirm an extension install or removal and the user answers
- **THEN** the native layer reports the answer through the contract exactly once, and Chromium installs, removes or cancels accordingly; a window that closes first reports a cancel

#### Scenario: Media playback reported
- **WHEN** a background tab's page starts, pauses or stops media the browser can control, or changes which track actions it offers
- **THEN** the native layer learns of it through the contract without asking, as it does of the tab's other state

### Requirement: Native layer builds without Chromium
The native layer and its unit tests SHALL build and run with Xcode against `native/ClairHost.h` alone, with no Chromium source or engine present.

#### Scenario: Building on the development machine
- **WHEN** the native layer is built and tested on a Mac with Xcode and no Chromium checkout
- **THEN** the build and its unit tests succeed

### Requirement: Native layer embedded at packaging
Packaging SHALL embed `ClairUI.framework` and its dependencies into the engine's app bundle and sign them with the rest of the bundle. A change to the native layer alone SHALL produce a new app without a new engine build.

#### Scenario: Native-only change reaches the app
- **WHEN** only the native layer changes and the quality checks package the app
- **THEN** the packaged app contains the new `ClairUI.framework` and uses the same `chromium-engine-<key>` as the previous commit

### Requirement: Native window logic tested without Chromium
The native window's logic, namely the tab list's order and insertion, the URL field's display rules, the command bar's keyboard handling and modes, and where Chromium's bubbles attach, SHALL be unit-tested against a fake implementation of the contract, with no Chromium engine present.

#### Scenario: Merge gate for a sidebar change
- **WHEN** a pull request changes only the sidebar's Swift code
- **THEN** the merge gate builds and runs the native layer's unit tests for the sidebar against the fake host, without a Chromium build

### Requirement: Window layout checked by machine
The browser window's layout SHALL be checked without a person looking at it. The merge gate's unit tests SHALL fail when a view of the browser window, laid out at the sizes it can take, has an ambiguous layout or constraints that can't all hold. A run of the runtime suite SHALL fail when the packaged app reports either while the suite drives it.

#### Scenario: A view with an ambiguous layout
- **WHEN** a pull request adds a view to the browser window whose width nothing decides
- **THEN** the native layer's unit tests fail in the merge gate, naming the view

#### Scenario: Constraints that conflict at a small size
- **WHEN** a pull request gives a row of the sidebar two controls whose required widths don't fit the narrowest sidebar
- **THEN** the native layer's unit tests fail in the merge gate at that width

#### Scenario: A conflict only the packaged app meets
- **WHEN** the runtime suite drives a packaged Clair whose window reports constraints that can't all hold
- **THEN** the run fails, and its log has the report

### Requirement: The window follows its state on every supported macOS
What the browser window shows SHALL follow the state it shows, within the same turn of the event loop or the next, with no relaunch and no action by the user, on every macOS version Clair supports. Clair SHALL check at launch that the system keeps its views up to date this way, and SHALL log an error naming the macOS version when it doesn't.

#### Scenario: A tab's title changes
- **WHEN** the active tab's page changes its title while its row shows in the sidebar
- **THEN** the row shows the new title without the user doing anything

#### Scenario: A state shown in two places
- **WHEN** the active tab starts loading while the toolbar and the sidebar both show
- **THEN** reload shows as stop in the toolbar, and the tab's row shows its spinner, at the same time

#### Scenario: The system doesn't keep views up to date
- **WHEN** Clair launches on a macOS where the system's tracking of what views show isn't working
- **THEN** Clair's log has an error saying so, with the macOS version
