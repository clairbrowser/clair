# Spec Delta

## ADDED Requirements

### Requirement: Today tabs imported with no window open
When an import runs while no browser window is open, as in onboarding (`onboarding`), its Today tabs SHALL be kept, and SHALL be added to their Spaces, as "Today tabs from an import" says, when the first browser window opens. The summary SHALL count them as imported. Kept tabs SHALL survive Clair quitting before a window opens, and importing again meanwhile SHALL NOT keep a second copy of one.

#### Scenario: An import in onboarding
- **WHEN** an import in onboarding brings a Space with 20 Today tabs, and the user then clicks Get Started
- **THEN** the summary counted the 20 tabs, and the first browser window shows them in that Space's Today section, unloaded

#### Scenario: Quitting before a window opens
- **WHEN** an import in onboarding brings 20 Today tabs, the user quits, and on the next launch skips the import and clicks Get Started
- **THEN** the first browser window shows the 20 tabs

#### Scenario: Importing twice before a window opens
- **WHEN** the user imports the same Arc profile in onboarding, quits, imports it again on the next launch and clicks Get Started
- **THEN** each Today tab shows once
