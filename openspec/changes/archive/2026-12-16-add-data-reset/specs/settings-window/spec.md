# Spec Delta

## ADDED Requirements

### Requirement: Delete All Data & Reset button
The Advanced page SHALL end with a card of its own holding one row, labelled "Delete everything and start over", with a "Delete All Data & Reset…" button at its trailing edge. The button SHALL open the reset's dialog on the Settings window (`data-reset`).

#### Scenario: The card
- **WHEN** the user opens the Advanced page
- **THEN** its last card, below the one with "More Settings…", shows "Delete everything and start over" with the "Delete All Data & Reset…" button

#### Scenario: Opening the dialog
- **WHEN** the user clicks "Delete All Data & Reset…"
- **THEN** the reset's dialog opens on the Settings window, which dims behind it, and nothing is deleted yet

#### Scenario: While onboarding shows
- **WHEN** onboarding shows
- **THEN** the button can't be reached, since Settings… is disabled
