# Spec Delta

## MODIFIED Requirements

### Requirement: Only Get Started finishes onboarding
Onboarding SHALL stay unfinished until the user clicks Get Started on its last screen, except as "A ClairUI that can't show onboarding" says. Leaving Clair before that, however far the user went, SHALL leave it unfinished, and the next launch SHALL show onboarding again from the welcome screen. What the user did in it before leaving, an import, a content blocking choice or a location bar choice, SHALL stay done.

#### Scenario: Quitting on the import screen
- **WHEN** the user quits Clair while onboarding shows its import screen, and launches Clair again
- **THEN** onboarding shows its welcome screen, and no browser window opens

#### Scenario: Quitting after an import
- **WHEN** the user imports from Arc in onboarding, quits before Get Started, and launches Clair again
- **THEN** onboarding shows again, and what the import brought is still in Clair

#### Scenario: Quitting after the privacy screen
- **WHEN** the user turns "Block cookie banners" on in onboarding, quits before Get Started, and launches Clair again
- **THEN** onboarding shows again, and its privacy screen shows "Block cookie banners" on

#### Scenario: Finished
- **WHEN** the user clicks Get Started, quits Clair and launches it again
- **THEN** browser windows open as usual and onboarding doesn't show

### Requirement: Skipping the import
Each step of the import screen before the import runs SHALL have Skip at the bottom leading corner, which Esc chooses. Skip SHALL import nothing and show the privacy screen. The progress and the summary SHALL have no Skip.

#### Scenario: Skip
- **WHEN** the user clicks Skip on the step that lists Arc's profiles
- **THEN** nothing is imported and the privacy screen shows

#### Scenario: No Skip on the summary
- **WHEN** an import finishes in onboarding
- **THEN** the summary shows Continue and no Skip

### Requirement: The end of an import in onboarding
While an import runs, the import screen SHALL show its progress with no buttons. Its summary SHALL be the import dialog's, "Import Complete" or "Import Failed", with one button, Continue, in place of the dialog's Done and with no Skip, which Return and Esc choose and which shows the privacy screen.

#### Scenario: An import completes
- **WHEN** an import from Arc finishes in onboarding
- **THEN** the screen reads "Import Complete" with its counts and one button, Continue

#### Scenario: A failed import
- **WHEN** an import in onboarding brings nothing over because it couldn't run
- **THEN** the screen reads "Import Failed" with Continue, and Continue shows the privacy screen

### Requirement: The location bar screen's button
The location bar screen SHALL have one button, Get Started, at the bottom trailing corner, which Return chooses. It SHALL have no Back. Esc SHALL do nothing on this screen.

#### Scenario: Return
- **WHEN** the location bar screen shows and the user presses Return
- **THEN** onboarding finishes as "Get Started" says

#### Scenario: No way back
- **WHEN** the location bar screen shows
- **THEN** its only button is Get Started, and no key returns to the privacy screen

## ADDED Requirements

### Requirement: The privacy screen
The third screen, after the import and before the location bar, SHALL be titled "Block ads and trackers?", with the message "You can change this later in Settings.". It SHALL show the card of Settings › Privacy (`settings-window`): "Block ads", "Block trackers" and "Block cookie banners" with their icons and switches, and the info icon on "Block cookie banners" with the same text on hover. The switches SHALL show and change the same categories as Settings, at once.

#### Scenario: The defaults
- **WHEN** a new user reaches the privacy screen
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: Turning ads off
- **WHEN** the user turns "Block ads" off on the privacy screen and finishes onboarding
- **THEN** Settings › Privacy shows "Block ads" off, and pages load their ads

#### Scenario: The warning
- **WHEN** the pointer rests on the info icon beside "Block cookie banners"
- **THEN** a tooltip reads "Blocking cookie banners may cause pages to load incorrectly"

### Requirement: The privacy screen's buttons
The privacy screen SHALL have "Customize…" at the bottom leading corner and Continue at the bottom trailing corner, which Return chooses and which shows the location bar screen. It SHALL have no Back and no Skip. Esc SHALL do nothing on this screen.

#### Scenario: Continue
- **WHEN** the privacy screen shows and the user presses Return
- **THEN** the location bar screen shows

#### Scenario: Changing nothing
- **WHEN** a new user clicks Continue without touching a switch
- **THEN** ads and trackers are blocked and cookie banners aren't, as for a user who never saw onboarding

### Requirement: The lists dialog in onboarding
"Customize…" on the privacy screen SHALL open the lists dialog of `settings-window` as a sheet on the onboarding window, with the same sections, rows and Done. Its rows SHALL have no info button there, since no page can open while onboarding shows.

#### Scenario: Customizing in onboarding
- **WHEN** the user clicks "Customize…", checks "EasyList - Cookie Notices" and clicks Done
- **THEN** the privacy screen shows "Block cookie banners" on

#### Scenario: No info buttons
- **WHEN** the lists dialog shows on the onboarding window
- **THEN** no row has an info button, and no browser window opens
