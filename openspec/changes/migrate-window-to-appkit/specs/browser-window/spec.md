# Spec Delta

## MODIFIED Requirements

### Requirement: Find in page
Cmd+F SHALL open a floating find field at the top-trailing corner of the card. It SHALL highlight matches as the user types, show the active match's position and the total, step through matches with Return, Shift+Return, Cmd+G and Shift+Cmd+G, and close with Esc. Pressing Cmd+F while the field is open SHALL put the keyboard in the field and select its text, wherever the keyboard was.

#### Scenario: Finding text
- **WHEN** the user presses Cmd+F on a page containing "clair" three times and types "clair"
- **THEN** the field shows "1 of 3", the first match is selected, and Cmd+G moves to "2 of 3"

#### Scenario: Closing find
- **WHEN** the user presses Esc in the find field
- **THEN** the field closes, the highlights are cleared, and focus returns to the page

#### Scenario: Cmd+F with the field open
- **WHEN** the find field is open holding "clair", the user clicks in the page and presses Cmd+F
- **THEN** the keyboard is in the find field with "clair" selected, and typing replaces it
