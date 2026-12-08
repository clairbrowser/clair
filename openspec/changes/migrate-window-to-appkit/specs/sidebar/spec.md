# Spec Delta

## ADDED Requirements

### Requirement: The keyboard after a rename
When a name field in the sidebar ends its edit, the keyboard SHALL go to the active tab's page: a tab's or a folder's name, ended by Return, by Esc or by a click outside the field, and a Space's name, ended by Return, by "Done" or by Esc. It SHALL NOT when something else has taken the keyboard, such as another field or the command bar. What ends each field's edit, and what it keeps, SHALL stay as it is: a click outside a Space's name field leaves it open.

#### Scenario: Renaming a tab
- **WHEN** the user double-clicks a tab's row, types a name and presses Return
- **THEN** the row shows the name, and the next key pressed goes to the page

#### Scenario: Cancelling a Space's rename
- **WHEN** the user chooses Rename Space… and presses Esc
- **THEN** the Space keeps its name, and the next key pressed goes to the page

#### Scenario: Another field takes the keyboard
- **WHEN** a tab's name is being edited and the user clicks the URL field, which opens the command bar
- **THEN** the rename ends and the keyboard is in the command bar

### Requirement: The keyboard after the Space's other edits
The keyboard SHALL go to the active tab's page when Tab leaves a Space's name field with no control to go on to, which leaves the field open, when the Space's icon picker closes, and when the New Space form is cancelled, unless something else has taken it.

#### Scenario: Cancelling the New Space form
- **WHEN** the user chooses New Space… and presses Esc
- **THEN** the form closes, and the next key pressed goes to the page

#### Scenario: Tab from a Space's name
- **WHEN** the user chooses Rename Space… and presses Tab
- **THEN** the field stays open, and the next key pressed goes to the page
