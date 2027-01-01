# Spec Delta

## MODIFIED Requirements

### Requirement: Adding a profile
Add, and "New Profile…" wherever profiles are listed, SHALL ask for the new profile's name in a dialog, as in Arc, with "Create Profile" disabled until a name is typed. The dialog SHALL say nothing about syncing, where Arc's says that profiles aren't synced. Creating SHALL add a profile with that name and no Spaces, and select it where it was asked for.

#### Scenario: Adding from Settings
- **WHEN** the user clicks Add, types "Client" and presses Return
- **THEN** "Client" is in the list, selected, with no Space count

#### Scenario: Cancelling
- **WHEN** the user clicks Add and presses Esc
- **THEN** no profile is created

#### Scenario: Under the name field
- **WHEN** the dialog shows, whether sync is on or off
- **THEN** no note shows under the name field
