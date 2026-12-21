# Spec Delta

## ADDED Requirements

### Requirement: Space switcher tooltip shows the chosen keys
The keys in a switcher item's tooltip SHALL be those the "Shortcut for Spaces" preference gives Spaces (`settings-window`): ⌃ and the Space's number unless the user chose ⌘. They SHALL follow a change of the preference in every open window without a relaunch.

#### Scenario: The default
- **WHEN** no value is stored for the preference and the pointer rests on the second Space's item
- **THEN** the tooltip shows the keys ⌃ and 2

#### Scenario: Cmd chosen for Spaces
- **WHEN** the user chooses "⌘1, ⌘2, ⌘3…" in Settings while a window is open, and then rests the pointer on the second Space's item
- **THEN** the tooltip shows the keys ⌘ and 2

#### Scenario: Tenth Space
- **WHEN** the preference is Cmd, there are ten Spaces, and the pointer rests on the tenth's item
- **THEN** the tooltip shows no keys
