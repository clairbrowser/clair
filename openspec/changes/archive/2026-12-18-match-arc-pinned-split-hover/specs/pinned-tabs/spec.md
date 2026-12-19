# Spec Delta

## ADDED Requirements

### Requirement: The look of a row away from its pinned URL
While a pinned tab away from its pinned URL isn't selected, hovering its row SHALL fill the row only after its icon and hide the "/", and hovering its icon SHALL fill only the button, as in Arc. The button SHALL be the leading end of the row's pill, as wide as the pill is high; on the selected row it SHALL tint the pill up to a straight edge after the icon. Under the pointer, the button SHALL hide the row's − or ×.

#### Scenario: Hovering a row that isn't selected
- **WHEN** the pointer comes over the title of a pinned tab that is away from its pinned URL and isn't selected
- **THEN** a fill shows from after its icon to the row's end, with the row's button, and the "/" doesn't show

#### Scenario: Hovering its icon
- **WHEN** the pointer then moves over the icon
- **THEN** a rounded square at the row's leading end shows behind the icon, "Back to Pinned URL" shows under the title, and the fill after the icon and the row's button go

#### Scenario: Hovering the selected row
- **WHEN** the pointer comes over the title of the selected pinned tab, away from its pinned URL
- **THEN** the row keeps its pill and its "/", and shows its −

#### Scenario: Hovering the selected row's icon
- **WHEN** the pointer then moves over the icon
- **THEN** the leading end of the pill is tinted up to a straight edge after the icon, and the − goes
