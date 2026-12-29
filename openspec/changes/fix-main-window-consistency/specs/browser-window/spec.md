## MODIFIED Requirements

### Requirement: A long address in the link status
The link status SHALL be at most 528 points wide, with a longer address cut in its middle, until the pointer has been on the link for a second. It SHALL then grow at once to show the whole address, up to 8 points from the page's trailing edge, as far as it starts from the leading one. Another link SHALL start over.

#### Scenario: Resting on a long link
- **WHEN** the pointer rests on a link whose address is wider than 528 points, in a wide window
- **THEN** the capsule shows it cut in its middle, and a second after the pointer came to the link shows it whole

#### Scenario: Another long link
- **WHEN** a link's address shows whole and the pointer moves to another long link
- **THEN** the other address shows cut in its middle for a second
