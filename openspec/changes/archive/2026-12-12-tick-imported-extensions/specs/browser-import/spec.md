## MODIFIED Requirements

### Requirement: Choosing extensions
When the ticked profiles have Chrome Web Store extensions ("Extensions from an import"), a step titled "Import your extensions" SHALL follow the second step, with the message "Pick the extensions to install. You can add more later from the Chrome Web Store.", listing each such extension once, by name, ticked. Its buttons SHALL be Cancel, Back and Import. Only ticked extensions SHALL be installed, in each ticked profile that had them. Without such extensions, the step SHALL NOT show.

#### Scenario: Ticked by default
- **WHEN** Arc's "Work" has Dark Reader and uBlock Origin Lite, and the user reaches the extensions step and clicks Import
- **THEN** both are installed

#### Scenario: Picking an extension
- **WHEN** Arc's "Work" has Dark Reader and uBlock Origin Lite, and the user unticks uBlock Origin Lite and clicks Import
- **THEN** Dark Reader is installed and uBlock Origin Lite isn't

#### Scenario: None ticked
- **WHEN** the user unticks every extension and clicks Import
- **THEN** everything else is imported, and no extension is installed

#### Scenario: Back
- **WHEN** the user unticks an extension, clicks Back on the extensions step, then Continue
- **THEN** Back shows the second step, with the profiles as they were ticked, and Continue shows the extensions step with that extension still unticked

#### Scenario: No store extensions
- **WHEN** the ticked profiles have no store extension
- **THEN** the second step's default button reads Import, and no extensions step shows
