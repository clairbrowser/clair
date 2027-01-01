# Spec Delta

## ADDED Requirements

### Requirement: A reset leaves iCloud's sidebar
A reset SHALL turn sync off on this Mac (`icloud-sync`) before it deletes anything, and SHALL change nothing in iCloud or on another Mac. While sync is on, the reset's dialog SHALL also say that the sidebar in iCloud and on other Macs stays.

#### Scenario: Another Mac syncs
- **WHEN** sync is on on two Macs and the user resets Clair on one
- **THEN** the other Mac's Spaces, tabs and favorites stay, and so does iCloud's copy

#### Scenario: After the reset
- **WHEN** the user launches Clair after the reset
- **THEN** sync is off, and turning it on asks which sidebar to use

#### Scenario: Sync is off
- **WHEN** sync is off and the user opens the reset's dialog
- **THEN** it says nothing about iCloud
