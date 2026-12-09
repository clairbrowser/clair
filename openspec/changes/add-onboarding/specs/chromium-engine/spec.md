# Spec Delta

## ADDED Requirements

### Requirement: The onboarding hook
Clair's hooks MAY also hold browser windows back while onboarding is unfinished (`onboarding`). That hook SHALL only ask Clair's code whether a browser window may open and tell it that the startup window was held back, as "What Clair's Chromium hooks may do" requires of every hook.

#### Scenario: Reviewing the onboarding hook
- **WHEN** a hunk of the patch that holds browser windows back for onboarding is read
- **THEN** it asks Clair's overlay files whether a browser window may open, or tells them the startup window was held back, and decides nothing itself

#### Scenario: Onboarding finished
- **WHEN** onboarding is finished and Chromium creates a browser window
- **THEN** the hook lets it open, and Chromium behaves as it does without the hook
