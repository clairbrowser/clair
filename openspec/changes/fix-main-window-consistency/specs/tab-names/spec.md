## RENAMED Requirements

- FROM: `### Requirement: Tooltips show the name`
- TO: `### Requirement: Titles in tooltips`

## ADDED Requirements

### Requirement: What a click does, in a title's tooltip
Where a double-click renames, on a tab's, a pinned tab's and a folder's row, the tooltip SHALL say "Double-click to rename" on a second line. On a pinned tab navigated away from its pinned URL, it SHALL say "Back to Pinned URL" there instead while the pointer is on the icon.

#### Scenario: A tab
- **WHEN** the pointer rests on the row of the tab "Example Domain" for 2 seconds
- **THEN** the tooltip reads "Example Domain" and, below it, "Double-click to rename"

## MODIFIED Requirements

### Requirement: Titles in tooltips
Resting the pointer for about 2 seconds on the row of a tab, pinned tab, split or folder, or on a favorite's tile, SHALL show its title in full in a tooltip: the name the row shows, or else its page's title, cut off in the row or not. Each chip of a split without a name, and each half of a favorited split's tile, SHALL show its own page's.

#### Scenario: A renamed tab
- **WHEN** the pointer rests on the row of the tab named "Fruit Co" for 2 seconds
- **THEN** the tooltip's first line reads "Fruit Co", without the page's title

#### Scenario: A split
- **WHEN** the pointer rests on the "Docs" chip of the split of "News" and "Docs"
- **THEN** the tooltip reads "Docs"

#### Scenario: A closed folder with its popover
- **WHEN** the pointer rests on the row of a closed folder whose popover shows (`tab-folders`)
- **THEN** no tooltip shows over the popover

#### Scenario: A favorite
- **WHEN** the pointer rests on the tile of the favorite "Mail"
- **THEN** the tooltip reads "Mail"
