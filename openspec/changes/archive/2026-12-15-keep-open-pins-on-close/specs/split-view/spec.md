## MODIFIED Requirements

### Requirement: The pinned split row
A pinned split SHALL show in the pinned section as a split row, with the titles each page had when last open. Hovering a pinned split whose pages are open, selected or not, SHALL show a − button, "Close and Keep Pinned", that closes both pages and keeps the row. Hovering one whose pages aren't open SHALL show ×, "Remove Pin", which removes it, and Restore Last Closed Tab SHALL bring it back.

#### Scenario: Close and Keep Pinned
- **WHEN** the window shows a pinned split and the user clicks its −
- **THEN** both pages close, the row stays in place, and the next tab shows as `spaces` defines

#### Scenario: Selecting it again
- **WHEN** the user then clicks the row
- **THEN** both pinned URLs load, as a split with its ratio

#### Scenario: Closing one that isn't selected
- **WHEN** the pages of a pinned split are open, the window shows another tab, and the user clicks the split's −
- **THEN** both pages close, the row stays in place, and the window keeps its tab
