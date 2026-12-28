## MODIFIED Requirements

### Requirement: Renaming a row in place
Double-clicking a Today or pinned tab's row, or choosing Rename… in its menu, SHALL turn its title into a field in place, in the same font, with no border, on the row's highlight. Either way the whole name SHALL be selected. Return, or clicking elsewhere, SHALL keep the name, as in Arc, and Esc SHALL discard the edit. While the field shows, the row SHALL show no speaker, no close button or other button, and no Peek's badge.

#### Scenario: Rename…
- **WHEN** the user chooses Rename… on the tab "Example Domain", types "Fruit Co" and presses Return
- **THEN** the row reads "Fruit Co"

#### Scenario: Double-click
- **WHEN** the user double-clicks the title of a tab's row
- **THEN** the row's tab is active, and its title is a field with the whole name selected

#### Scenario: A tab that plays sound
- **WHEN** a tab plays sound, and the user double-clicks its title and leaves the pointer on the row
- **THEN** the field takes the room of the speaker and the ×, which come back once the edit ends

#### Scenario: Esc
- **WHEN** the user types in the field and presses Esc
- **THEN** the row shows the name it had before
