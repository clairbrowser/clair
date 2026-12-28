## ADDED Requirements

### Requirement: The New Space form and the icon picker with the sidebar hidden
The New Space form, and the emoji picker that Change Space Icon… opens, SHALL reveal a hidden sidebar over the page rather than dock it, and it SHALL stay out wherever the pointer goes while they're up. It SHALL then go in if the pointer is outside it.

#### Scenario: The form
- **WHEN** the sidebar is hidden and the user chooses Spaces › New Space…, moves the pointer over the page, then presses Esc
- **THEN** the sidebar slides in over the page with the form in it and the keyboard in its name field, stays while the form is up, and slides out again once it's cancelled

#### Scenario: The icon picker
- **WHEN** the hidden sidebar is revealed, the user chooses Change Space Icon… in the Space header's menu and moves the pointer over the page
- **THEN** the sidebar stays revealed until the picker closes

#### Scenario: New windows
- **WHEN** the user has made a Space with the sidebar hidden and opens a new window
- **THEN** the new window's sidebar is hidden too
