# Spec Delta

## ADDED Requirements

### Requirement: Settings imported in onboarding
When an import in onboarding brings settings from a Clair export (`browser-import`, "Settings from a Clair export"), the privacy and location bar screens SHALL still show, with the imported choices. Its Settings checkbox SHALL have no note about replacing settings.

#### Scenario: The later screens
- **WHEN** a new user imports an export with "Block trackers" off and the location bar in the sidebar, Settings ticked
- **THEN** the privacy screen shows "Block trackers" off, and the location bar screen shows Sidebar chosen

#### Scenario: Regional lists
- **WHEN** the exporting user chose which lists are on, with no regional list, and a new user on a Mac in German imports the export with Settings ticked
- **THEN** the lists dialog shows EasyList Germany unchecked

## MODIFIED Requirements

### Requirement: The import screen
The second screen SHALL show the import's steps as the import dialog shows them (`browser-import`). Each step before the import runs SHALL have the dialog's title, message, content and default button, with Skip in place of Cancel ("Skipping the import"). The progress and the summary SHALL follow "The end of an import in onboarding".

#### Scenario: The first step
- **WHEN** the import screen shows on a Mac with Arc installed
- **THEN** it reads "Import from your old browser" with a card for Safari, one for Arc and one for Clair, Skip at the bottom leading corner, and Continue alone at the bottom trailing corner

#### Scenario: A protected source
- **WHEN** the user chooses Chrome and clicks Continue
- **THEN** the open panel asking to allow access shows as a sheet on the onboarding window

### Requirement: No browser window while onboarding shows
While onboarding shows, Clair SHALL open no browser window, whatever asks for one. Menu commands that open a browser window or a page, Settings…, "Import from Another Browser…", "Export Clair Data…" and View › Hide Toolbar, whose choice onboarding's last screen makes, SHALL be disabled. Clicking Clair's Dock icon SHALL bring the onboarding window forward. Quit Clair, Hide Clair and About Clair SHALL work as usual.

#### Scenario: New Window
- **WHEN** onboarding shows and the user opens the File menu
- **THEN** New Window is disabled, and Cmd+N opens nothing

#### Scenario: Hide Toolbar
- **WHEN** onboarding shows and the user opens the View menu
- **THEN** Hide Toolbar is disabled, and Shift+Cmd+D changes nothing

#### Scenario: The Dock icon
- **WHEN** onboarding shows behind another app's windows and the user clicks Clair's Dock icon
- **THEN** the onboarding window comes forward and no browser window opens

#### Scenario: Quit
- **WHEN** onboarding shows and the user presses Cmd+Q
- **THEN** Clair quits, and onboarding stays unfinished
