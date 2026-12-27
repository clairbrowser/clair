## ADDED Requirements

### Requirement: Full URL toggle
The Advanced page SHALL have, right below the window dragging toggle, a toggle labelled "Show full URL when Toolbar is enabled", as Arc's has, that shows and changes whether the toolbar shows the page's full URL (`page-toolbar`, "Full URL in the toolbar"). It SHALL be off when no value is stored, and a change SHALL apply to open windows at once.

#### Scenario: Default
- **WHEN** Clair has no stored value for the preference and the user opens the Advanced page
- **THEN** the toggle is off, right below "Allow window dragging from the top of webpages"

#### Scenario: Turning it on
- **WHEN** the toolbar is shown in two open windows and the user turns the toggle on
- **THEN** both windows' toolbars show their page's full URL
