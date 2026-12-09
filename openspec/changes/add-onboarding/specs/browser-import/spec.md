# Spec Delta

## ADDED Requirements

### Requirement: Today tabs imported with no window open
When an import runs while no browser window is open, as in onboarding (`onboarding`), its Today tabs SHALL be kept, and SHALL be added to their Spaces, as "Today tabs from an import" says, when the first browser window opens. Kept tabs SHALL survive Clair quitting before a window opens, and importing again meanwhile SHALL NOT keep a second copy of one.

#### Scenario: An import in onboarding
- **WHEN** an import in onboarding brings a Space with 20 Today tabs, and the user then clicks Get Started
- **THEN** the first browser window shows them in that Space's Today section, unloaded

#### Scenario: Quitting before a window opens
- **WHEN** an import in onboarding brings 20 Today tabs, the user quits, and on the next launch skips the import and clicks Get Started
- **THEN** the first browser window shows the 20 tabs

#### Scenario: Importing twice before a window opens
- **WHEN** the user imports the same Arc profile in onboarding, quits, imports it again on the next launch and clicks Get Started
- **THEN** each Today tab shows once

### Requirement: Counting Today tabs kept for the first window
A Today tab or split SHALL be kept for the first window only if it passes the checks an import with a window open makes of it. The summary SHALL count each kept one as imported. One that fails a check SHALL NOT be kept or counted, and the summary SHALL NOT list it, as "Importing and its summary" says of what wasn't imported. When a counted tab shows is for "Kept Today tabs that can't be added yet" to say.

#### Scenario: Kept tabs are counted
- **WHEN** an import in onboarding brings a Space with 20 Today tabs Clair can open
- **THEN** the summary counts 20 Today tabs

#### Scenario: A tab Clair can't open
- **WHEN** an import in onboarding brings a Today tab whose URL is `javascript:alert(1)` beside 19 others
- **THEN** the summary counts 19 Today tabs and doesn't mention the other, and the first browser window shows the 19

### Requirement: Kept Today tabs that can't be added yet
A kept Today tab SHALL stay kept until it is added to its Space or found already showing there, and SHALL NOT be added after that. When the first browser window opens and a profile's kept tabs can't be added, as when the profile fails to load, they SHALL stay kept and SHALL be added the next time a window opens for that profile. A kept tab SHALL be dropped only when its profile or its Space no longer exists.

#### Scenario: A profile that fails to load
- **WHEN** an import in onboarding kept 5 Today tabs for the profile "Work", and "Work" fails to load when the first browser window opens
- **THEN** the 5 tabs stay kept, and show in their Space the next time a window opens for "Work"

#### Scenario: A kept tab the user closes later
- **WHEN** a kept Today tab was added to its Space in the first browser window, and the user closes it and relaunches Clair
- **THEN** the tab doesn't come back

#### Scenario: A profile deleted meanwhile
- **WHEN** kept Today tabs belong to a profile that no longer exists when a browser window opens
- **THEN** those tabs are dropped, and the other profiles' kept tabs are added
