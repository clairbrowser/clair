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

### Requirement: Space switcher items make room during a reorder drag
While a Space's item is dragged along the switcher (`spaces`, "Reordering Spaces"), each item it has passed SHALL slide toward the place it left, so that a gap shows where the Space would land if dropped now. On the drop the dragged item SHALL settle into the gap, and no other item SHALL move. Esc SHALL slide every item back. The slides SHALL take the switcher's usual time, and with Reduce Motion on the items SHALL move at once.

#### Scenario: Dragging past one item
- **WHEN** the Spaces are "Home", "Work" and "Travel", and the user drags "Travel"'s item to the left past the middle of "Work"'s
- **THEN** "Work"'s item slides right into the place "Travel"'s had, leaving a gap between "Home" and "Work", and "Home"'s item stays where it is

#### Scenario: Dragging past two items
- **WHEN** the user goes on dragging "Travel"'s item to the left past the middle of "Home"'s
- **THEN** "Home"'s item slides right too, and the gap is at the strip's start

#### Scenario: Dragging back
- **WHEN** "Work" has made room for "Travel" and the user drags "Travel"'s item back to the right, to where it started
- **THEN** "Work"'s item slides back to its own place, and no gap shows but the one under the dragged item

#### Scenario: Dropping
- **WHEN** "Home" and "Work" have made room for "Travel" at the strip's start and the user lets go
- **THEN** "Travel"'s item settles into the gap, the order is "Travel", "Home", "Work", and neither "Home"'s nor "Work"'s item moves or flickers

#### Scenario: Esc during the drag
- **WHEN** "Work" has made room for "Travel" and the user presses Esc
- **THEN** "Work"'s and "Travel"'s items slide back to their places, and the order doesn't change

#### Scenario: A compact strip
- **WHEN** the strip is compact, the dragged item is the wide one, and it passes a narrow item
- **THEN** the narrow item moves by the wide item's width, so the gap is as wide as the dragged item

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a dragged item passes another
- **THEN** the other item is in its new place at once, without a slide
