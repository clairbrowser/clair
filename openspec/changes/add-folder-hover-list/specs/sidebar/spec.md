# Spec Delta

## MODIFIED Requirements

### Requirement: A revealed sidebar waits for its popovers
While the Site Control Center, the downloads list or a folder's list (`tab-folders`) is open from a revealed sidebar, the sidebar SHALL stay revealed, wherever the pointer is. Once the popover closes, the sidebar SHALL conceal as usual if the pointer is outside it.

#### Scenario: Site Control Center open
- **WHEN** the Site Control Center is open from a revealed sidebar and the pointer moves over the page
- **THEN** the sidebar stays revealed

#### Scenario: Downloads list open
- **WHEN** the downloads list is open from a revealed sidebar and the pointer moves over the page
- **THEN** the sidebar stays revealed

#### Scenario: A folder's list open
- **WHEN** a folder's list shows beside a revealed sidebar and the pointer moves into the list
- **THEN** the sidebar stays revealed

#### Scenario: The popover closes
- **WHEN** a popover open from a revealed sidebar closes and the pointer is over the page
- **THEN** the sidebar conceals

#### Scenario: A folder's list goes
- **WHEN** the pointer leaves a folder's list for the page, and the list goes
- **THEN** the sidebar conceals
