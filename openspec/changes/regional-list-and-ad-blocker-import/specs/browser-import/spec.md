# Spec Delta

## ADDED Requirements

### Requirement: Ad blocking extensions
The extensions step SHALL show a small warning triangle beside each extension known to block ads, by its Chrome Web Store ID, with the tooltip and VoiceOver label "Clair has built-in ad blocking", and SHALL leave it unticked at first. An ad blocker Clair doesn't know SHALL be listed as any other extension.

#### Scenario: An ad blocker among the extensions
- **WHEN** Arc's "Work" has Dark Reader and uBlock Origin Lite, and the user reaches the extensions step and clicks Import
- **THEN** uBlock Origin Lite showed a triangle and no tick, and only Dark Reader is installed

### Requirement: Asking before an ad blocker comes over
Ticking a marked extension SHALL leave it unticked and show a dialog titled "Clair already has built-in ad blocking", with the message "Adding another ad blocker can slow down or break pages.", the default button "Don't Import", and "Import Anyway" at the bottom leading corner. Return and Esc SHALL both choose "Don't Import". Unticking SHALL never ask.

#### Scenario: Don't Import
- **WHEN** the user ticks uBlock Origin Lite and presses Return, or Esc
- **THEN** the extensions step shows with uBlock Origin Lite unticked, and ticking it again shows the dialog again

### Requirement: After the ad blocker question
"Don't Import" SHALL leave the extension unticked, and ticking a marked extension again SHALL show the dialog again. "Import Anyway" SHALL tick the extension and let the user tick any marked extension without the dialog for the rest of that import.

#### Scenario: Import Anyway
- **WHEN** the user ticks uBlock Origin Lite, clicks "Import Anyway", and then ticks AdGuard
- **THEN** both are ticked, and no dialog showed for AdGuard

#### Scenario: A later import
- **WHEN** the user clicked "Import Anyway" in one import, and ticks an ad blocker in another
- **THEN** the dialog shows

#### Scenario: The old browser quits meanwhile
- **WHEN** the dialog shows in the import from the menu and the old browser quits
- **THEN** the dialog stays, and once it's answered the extensions step's button reads Import

## MODIFIED Requirements

### Requirement: Choosing extensions
When the ticked profiles have Chrome Web Store extensions ("Extensions from an import"), a step titled "Import your extensions" SHALL follow the second step, with the message "Pick the extensions to install. You can add more later from the Chrome Web Store.", listing each such extension once, by name, ticked unless it blocks ads ("Ad blocking extensions"). Its buttons SHALL be Cancel, Back and Import. Only ticked extensions SHALL be installed, in each ticked profile that had them. Without such extensions, the step SHALL NOT show.

#### Scenario: Ticked by default
- **WHEN** Arc's "Work" has Dark Reader and Bitwarden, and the user reaches the extensions step and clicks Import
- **THEN** both are installed

#### Scenario: Picking an extension
- **WHEN** Arc's "Work" has Dark Reader and Bitwarden, and the user unticks Bitwarden and clicks Import
- **THEN** Dark Reader is installed and Bitwarden isn't

#### Scenario: None ticked
- **WHEN** the user unticks every extension and clicks Import
- **THEN** everything else is imported, and no extension is installed

#### Scenario: Back
- **WHEN** the user unticks an extension, clicks Back on the extensions step, then Continue
- **THEN** Back shows the second step, with the profiles as they were ticked, and Continue shows the extensions step with that extension still unticked

#### Scenario: No store extensions
- **WHEN** the ticked profiles have no store extension
- **THEN** the second step's default button reads Import, and no extensions step shows
