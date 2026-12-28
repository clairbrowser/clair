## MODIFIED Requirements

### Requirement: Pages of a pinned split
A pinned or favorited split SHALL keep a pinned URL for each page. Selecting it SHALL open each page that isn't open, as a split. Its row or tile SHALL show no "/" and offer no Back to Pinned URL; a double-click on a favorited split's tile goes back to it ("Clicking the favorite split tile").

#### Scenario: Navigated away
- **WHEN** the "Mail" pane of a pinned split follows a link to another page of its site
- **THEN** the row shows the new title in its chip, with no "/", and Tabs › Back to Pinned URL is disabled

### Requirement: The favorite split tile
A favorited split SHALL take one tile in the favorites grid, divided into a segment per page by a thin line, each segment with its page's icon centred, as in Arc. While the window shows it, the tile SHALL turn white in Light Mode, or light grey in Dark Mode, with a 2-point ring that blends from the colour of the leading page's own ring to the trailing page's (`favorites`, "The shown favorite's ring and shadow").

#### Scenario: Not shown
- **WHEN** a profile's favorites are a split of "Verge" and "Ars" and the single favorite "Wikipedia"
- **THEN** the grid shows two tiles, the first divided into a "Verge" and an "Ars" segment

#### Scenario: Shown
- **WHEN** the window shows the favorited split
- **THEN** its tile is white with a ring blending from "Verge"'s colour to "Ars"'s

### Requirement: Ways of splitting a pinned tab or favorite
Each of these SHALL make a split with a copy of a pinned tab's or favorite's page ("A split with a pinned tab or favorite") outside a split: Option+click or Open Link in Split View in its page, Split with Tab › and Add Split View, dragging it onto the page or a pane, a drop on its row or of it on a Today tab's row, Option+click on a favorite's tile, and its Peek's Open in Split View. The split's row SHALL take the place of the Today tab it was made with, or else be Today's first.

#### Scenario: Open Link in Split View
- **WHEN** the window shows the favorite "Mail" and the user chooses Open Link in Split View on a link in it
- **THEN** a split of a copy of "Mail" and the link's page is the first row of Today

#### Scenario: Onto a pane
- **WHEN** the window shows a split of "News" and "Docs" and the user drops the pinned tab "Mail" on the trailing pane
- **THEN** the split shows "News" and a copy of "Mail", "Docs" is its own row below, and "Mail" stays pinned with its page

## ADDED Requirements

### Requirement: Clicking the favorite split tile
A click on a favorited split's tile SHALL show the split with the focus in the pane of the page clicked, whether or not its pages are open. A double-click SHALL also take that page back to its pinned URL when it's away from it, and leave the other page as it is.

#### Scenario: The trailing half
- **WHEN** a favorited split of "Verge" and "Ars" isn't open and the user clicks the trailing half of its tile
- **THEN** both pages open as a split, with "Ars" focused

#### Scenario: The other half while it shows
- **WHEN** the window shows that split with "Ars" focused and the user clicks the leading half of its tile
- **THEN** "Verge" has the focus

#### Scenario: Double-clicking a half
- **WHEN** both pages have followed a link to another page of their site and the user double-clicks the leading half
- **THEN** "Verge" loads its pinned URL and has the focus, and "Ars" keeps its page
