# Spec Delta

## ADDED Requirements

### Requirement: The data reset hook
Clair's hooks MAY also tell Clair's code that the browser has finished shutting down, so a reset the user confirmed can delete the data (`data-reset`), and that a quit was called off, so the reset is dropped. That hook SHALL only make those calls, as "What Clair's Chromium hooks may do" requires of every hook.

#### Scenario: Reviewing the data reset hook
- **WHEN** a hunk of the patch for the data reset is read
- **THEN** it calls Clair's overlay files once the browser has shut down or when a quit is called off, or compiles them, and decides nothing itself

#### Scenario: A quit without a reset
- **WHEN** Clair quits and the user hasn't confirmed a reset
- **THEN** the hook deletes nothing, and Chromium quits as it does without it
