## MODIFIED Requirements

### Requirement: Where profiles go
Each ticked source profile SHALL import into the Clair profile of the same name (for Dia, the name of its first Dia profile), which the import SHALL create when Clair has none (in onboarding, see `onboarding`), so a repeat import reaches the profile an earlier one created. Safari's export SHALL import into Clair's profile when Clair has only one, and otherwise into the profile named "Safari". A profile the import creates and leaves with no Space SHALL get one Space named after it.

#### Scenario: New profile
- **WHEN** Clair has no profile "Work" and the user imports Arc's "Work"
- **THEN** a profile "Work" is created and holds the imported Spaces

#### Scenario: Profile of the same name
- **WHEN** Clair has a profile "Work" and the user imports Arc's "Work"
- **THEN** no new profile is created, and "Work" receives the import

#### Scenario: Safari with one profile
- **WHEN** Clair has only the profile "Personal" and the user imports Safari's export
- **THEN** "Personal" receives the bookmarks and history

#### Scenario: Safari with several profiles
- **WHEN** Clair has the profiles "Personal" and "Work" and the user imports Safari's export
- **THEN** a profile "Safari" is created, with one Space "Safari", and receives the bookmarks and history

#### Scenario: No Spaces
- **WHEN** a source profile with bookmarks and history but no Spaces is imported into a profile the import creates
- **THEN** the new profile has one Space named after it, and the bookmarks and history
