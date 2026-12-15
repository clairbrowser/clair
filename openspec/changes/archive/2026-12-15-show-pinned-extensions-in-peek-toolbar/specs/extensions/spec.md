## ADDED Requirements

### Requirement: Extension popups over a Peek
While a Peek shows its own toolbar (`page-toolbar`), an extension's popup SHALL first open over that toolbar, at the same fixed place by the Peek's top-trailing corner as it has by the card's without a Peek ("Extension popups in a window").

#### Scenario: A popup over a Peek
- **WHEN** a Peek shows its toolbar and the user clicks a pinned extension's tile in it
- **THEN** the popup's window opens over the Peek's toolbar, its top-trailing corner at the Peek's top edge and 40 points in from the Peek's trailing edge
