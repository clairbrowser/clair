# Spec Delta

## MODIFIED Requirements

### Requirement: Recording dot on a split
A split's row SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) in the chip of each page that uses the camera or the microphone, as in Arc: at the chip's leading end, with its favicon and title 6 points after the dot, placed at once without sliding. A favorited split's tile SHALL show no dot, as in Arc, and neither SHALL a named split's row.

#### Scenario: One pane in a call
- **WHEN** the trailing page of a split in Today uses the camera and the leading page doesn't
- **THEN** the row's trailing chip shows the dot left of its favicon, and the leading chip shows none

#### Scenario: A favorited split
- **WHEN** the leading page of a favorited split uses the microphone
- **THEN** its tile shows no dot

#### Scenario: A named split
- **WHEN** a page of the split named "Reading" uses the camera and the microphone
- **THEN** its row shows its badge and "Reading", and no dot

## ADDED Requirements

### Requirement: Room for the pinned split row's button
The − or × of a pinned split's row SHALL take its room from the trailing chip alone, as in Arc: the leading chip SHALL keep its place and its width, and the trailing chip its leading edge.

#### Scenario: The button's room
- **WHEN** the pointer comes over a pinned split's row
- **THEN** the leading chip doesn't move or narrow, and the trailing chip ends before the button

#### Scenario: The button's room in a narrow sidebar
- **WHEN** the pointer comes over a pinned split's row in a sidebar 180 points wide while the trailing page uses the camera
- **THEN** the trailing chip shows its recording dot and favicon without a title, and the leading chip shows its title as before

### Requirement: A chip without room for its title
A split's chip with no room after its favicon for an ellipsis SHALL show no title, as in Arc, rather than a cut one. Its recording dot and its favicon SHALL keep their places.

#### Scenario: Only the dot and the favicon fit
- **WHEN** a chip is only as wide as its recording dot, its favicon and its padding
- **THEN** it shows the dot and the favicon, and neither a title nor an ellipsis

#### Scenario: Room again
- **WHEN** the chip then widens enough for a letter and an ellipsis
- **THEN** it shows its title, cut short
