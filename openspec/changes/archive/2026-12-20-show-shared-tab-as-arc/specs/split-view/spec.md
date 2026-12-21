# Spec Delta

## MODIFIED Requirements

### Requirement: Recording dot on a split
A split's row SHALL show the recording dot (`sidebar`, `Recording dot on a tab's row`) in the chip of each page that uses the camera or the microphone or is shared, as in Arc: at the chip's leading end, with its favicon and title 6 points after the dot, placed at once without sliding. A favorited split's tile SHALL show no dot, as in Arc, and neither SHALL a named split's row.

#### Scenario: One pane in a call
- **WHEN** the trailing page of a split in Today uses the camera and the leading page doesn't
- **THEN** the row's trailing chip shows the dot left of its favicon, and the leading chip shows none

#### Scenario: A favorited split
- **WHEN** the leading page of a favorited split uses the microphone
- **THEN** its tile shows no dot

#### Scenario: A named split
- **WHEN** a page of the split named "Reading" uses the camera and the microphone
- **THEN** its row shows its badge and "Reading", and no dot
