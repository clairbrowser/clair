## ADDED Requirements

### Requirement: An import in onboarding replaces the first run's profile and Space
The first profile an import in onboarding would create SHALL be the first run's profile, renamed after the source's, and the first Space the import brings into that profile SHALL be the first run's Space, renamed and with the source's icon, so that after Get Started only the imported profiles and Spaces exist. Once an import uses the first run's profile, or onboarding is finished, later imports SHALL add to what Clair has.

#### Scenario: Importing from Arc
- **WHEN** a new user imports Arc's "Your Arc", with "Space 1" and "Space 2", and "Work", with "Space 3", in onboarding and clicks Get Started
- **THEN** Clair's profiles are "Your Arc" and "Work", its Spaces "Space 1", "Space 2" and "Space 3", and no other profile or Space exists

#### Scenario: Skipping the import
- **WHEN** a new user clicks Skip in onboarding and then Get Started
- **THEN** the browser window shows Clair's first Space in its default profile

#### Scenario: Safari's export
- **WHEN** a new user imports Safari's export in onboarding and clicks Get Started
- **THEN** the default profile holds Safari's bookmarks and history, and the browser window shows Clair's first Space

#### Scenario: A quit after the import
- **WHEN** a new user imports from Arc in onboarding, quits before Get Started, and imports from Chrome on the next launch
- **THEN** Arc's profiles stay as they came over, and Chrome's "Person 1" comes over as a new profile beside them
