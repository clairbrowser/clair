## ADDED Requirements

### Requirement: The pinned split's row as its pages close
As the − on a pinned split's row is clicked, the row, named or not, SHALL jump to 90 % of its size about its centre and spring back without a bounce in about 0.24 seconds, which shows that it stays. With Reduce Motion on, it SHALL keep its size.

#### Scenario: Clicking −
- **WHEN** the window shows a pinned split and the user clicks its −
- **THEN** the row jumps smaller and springs back, in its place

#### Scenario: Clicking ×
- **WHEN** the user clicks × on a pinned split that isn't selected
- **THEN** the row goes without a jump

## MODIFIED Requirements

### Requirement: The split row
In the sidebar, a split SHALL show as one row with a chip per tab, in pane order, each with the tab's favicon and title (or custom name), truncated to share the row, as in Arc. The chips SHALL be 4 points apart. While the split isn't selected, a thin divider SHALL separate them, in that gap. While it's selected, the row SHALL be highlighted and each chip SHALL show as its own grey pill, in the same place as before, as in Arc.

#### Scenario: A split in Today
- **WHEN** a Space has the Today tabs "Mail" and a split of "News" and "Docs"
- **THEN** the sidebar lists "Mail" and one row holding a "News" chip and a "Docs" chip

#### Scenario: Selecting it
- **WHEN** the user selects that split
- **THEN** the row is highlighted, each chip is a grey pill, and neither chip moves

#### Scenario: The selected split
- **WHEN** the window shows the split
- **THEN** its row is highlighted, and each chip is a grey pill on it
