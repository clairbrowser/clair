## ADDED Requirements

### Requirement: Space switcher follows the sidebar's width
As in Arc, the footer's Space switcher SHALL follow the sidebar's width. Its items SHALL narrow evenly when the room between the buttons runs out. Once they are 24 points wide or narrower, every Space's item but the current one's SHALL be a small dot, icons too, while the current one's SHALL keep 24 points and show its icon or its dot.

#### Scenario: Switcher in a narrow sidebar
- **WHEN** there are nine Spaces, the second with an icon, the window shows the first, and the user narrows the sidebar from 400 to 228 points
- **THEN** the switcher's items narrow, and at 228 points the second Space's item and the seven without an icon are small dots, and the first's is a larger, darker dot

#### Scenario: Switcher in a wide sidebar
- **WHEN** there are three Spaces, or nine in a sidebar of 300 points or wider
- **THEN** each item shows its Space's icon, or a dot for a Space without one
