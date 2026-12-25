# Spec Delta

## MODIFIED Requirements

### Requirement: Choosing a profile for a new Space
The New Space form SHALL have a profile popup listing every profile, with the profile of the Space shown before selected, and "New Profile…". The Manage Spaces dialog SHALL show the same popup for the selected Space.

#### Scenario: Creating a Space on another profile
- **WHEN** the user opens the form, types "Work", chooses the profile "Work" and clicks "Create Space"
- **THEN** a Space "Work" using that profile is last in the switcher, and the window shows it with no tab and the command bar open

#### Scenario: New profile from the form
- **WHEN** the user chooses "New Profile…" in the form's profile popup and creates the profile "Client"
- **THEN** the form's popup shows "Client" selected

### Requirement: Windows follow a Space whose profile changes
When a Space's tabs reopen in a new profile, no page SHALL ask before leaving, since the user has confirmed, and a tab's Peek SHALL close. A window showing one of the Space's tabs SHALL show the tab reopened in its place, and a window showing a still of one SHALL show no tab, as when a still's tab closes (`spaces`, "A window that loses its tab shows no tab"). The Manage Spaces dialog SHALL stay open when the profile changed is that of the Space its window shows.

#### Scenario: A page that asks before leaving
- **WHEN** one of the Space's tabs has a page that asks whether to leave, and the user sets the Space's profile to "Work" and confirms
- **THEN** the tab reopens in "Work" without the page asking

#### Scenario: The shown Space, from Manage Spaces
- **WHEN** a window shows "Home" on the tab "Docs", and the user sets the profile of "Home" to "Work" in Manage Spaces and confirms
- **THEN** the dialog stays open, showing "Work" in the popup, and the window shows "Docs" loaded in "Work"

#### Scenario: A window showing a still
- **WHEN** window A shows a still of "Docs", which window B shows, and the user sets the profile of their Space to "Work" and confirms
- **THEN** B shows "Docs" loaded in "Work", and A shows no tab
