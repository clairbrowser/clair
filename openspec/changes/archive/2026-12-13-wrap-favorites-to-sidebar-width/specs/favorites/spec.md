# Spec Delta

## MODIFIED Requirements

### Requirement: Favorites grid
Favorites SHALL show as tiles of equal size between the URL field and the Space header, each with the page's icon centred. A favorited split SHALL take one tile (`split-view`). Tiles SHALL be 47 points tall and share the sidebar's width, less 8 points at the edges and between tiles. A row SHALL hold at most four tiles, and fewer if a tile would be under 47 points wide, as in Arc. The grid SHALL take as few rows as that allows, and as few columns as those rows allow.

#### Scenario: One favorite
- **WHEN** a profile has one favorite
- **THEN** one tile fills the row

#### Scenario: Five favorites
- **WHEN** a profile has five favorites and the sidebar is at its default width
- **THEN** they show in two rows of three columns, the second row holding two tiles at its leading edge

#### Scenario: Eight favorites
- **WHEN** a profile has eight favorites and the sidebar is at its default width
- **THEN** they show in two rows of four square tiles

#### Scenario: A favorited split
- **WHEN** a profile's favorites are a split of two pages and one other favorite
- **THEN** the grid shows two tiles, each half the row

#### Scenario: Four favorites in a wide sidebar
- **WHEN** a profile has four favorites and the sidebar is 500 points wide
- **THEN** they show in one row of four tiles, each 115 points wide

#### Scenario: At most four across in the widest sidebar
- **WHEN** a profile has five favorites and the sidebar is 500 points wide
- **THEN** they show in two rows of three columns, each tile 156 points wide, the second row holding two tiles at its leading edge

#### Scenario: Five favorites just under three across
- **WHEN** a profile has five favorites and the sidebar is 172 points wide
- **THEN** they show in three rows of two, each tile 74 points wide, the last row holding one tile at its leading edge

#### Scenario: Four favorites wrap below the default width
- **WHEN** a profile has four favorites and the user narrows the sidebar from 228 to 220 points
- **THEN** the row of four 47-point square tiles becomes two rows of two tiles, each 98 points wide

#### Scenario: Three favorites at the narrowest sidebar
- **WHEN** a profile has three favorites and the sidebar is 164 points wide
- **THEN** they show as a row of two tiles and a row of one at its leading edge, each tile 70 points wide

#### Scenario: Three favorites stay in a row down to 173 points
- **WHEN** a profile has three favorites and the sidebar is 173 points wide
- **THEN** they show in one row of three tiles, each 47 points wide

#### Scenario: Nine favorites at the narrowest sidebar
- **WHEN** a profile has nine favorites and the sidebar is 164 points wide
- **THEN** they show in five rows of two, the last row holding one tile at its leading edge
