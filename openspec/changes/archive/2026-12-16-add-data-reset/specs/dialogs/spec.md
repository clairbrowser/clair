# Spec Delta

## ADDED Requirements

### Requirement: Destructive buttons that need a click
A dialog for an action too costly to choose by accident MAY have a destructive button in place of a default one. That button SHALL be filled with the system's red, sit last in the row and show no key, and Return SHALL NOT choose it. The dialog SHALL open with keyboard focus on its cancelling button. Tab and Space SHALL still reach and press the destructive button.

#### Scenario: Return
- **WHEN** such a dialog opens and the user presses Return
- **THEN** the destructive button isn't chosen

#### Scenario: How it looks
- **WHEN** such a dialog shows
- **THEN** the destructive button is red, last in the row, with no key beside its title, and Cancel shows ESC

#### Scenario: From the keyboard
- **WHEN** the user presses Tab to move focus to the destructive button and then Space
- **THEN** the button is chosen

#### Scenario: VoiceOver
- **WHEN** such a dialog opens with VoiceOver on
- **THEN** VoiceOver announces the dialog's title and then its focused button, Cancel
