# Design

## Context

`FavoritesLayout` gives the favorites' rows and columns from their count alone: rows of at most four, as few rows as that allows, as few columns as those rows allow. Its tile width shares whatever width it's given. `FavoritesView` is a grid view (`adopt-idiomatic-appkit-window` D6) whose rows it builds in `updateConstraints()`, again only when the tiles or a drag's slot change, since its columns didn't depend on its width. `PinnedExtensionsView` is the other kind of grid that D6 describes: its column count follows its width, so it computes the count with `PinnedExtensionsGrid` in `layout()`, before `super.layout()`, and builds its rows again only when the count or the tiles change.

## Arc, measured

Measured on 2026-12-13 in Arc's window with the probe (`tests/probe/`), dragging the sidebar's edge with XCUITest's drag from 164 to 500 points, in Spaces whose profiles have three, four and five favorites (the owner added the fifth during the run). Frames come from Arc's accessibility tree: the tiles are the buttons in `sidebarFavoritesCollectionView`.

| Sidebar | Five favorites | Four favorites | Three favorites |
|---|---|---|---|
| 500 | three and two, 156 wide | | |
| 499 | | one row, 114.8 wide | |
| 400 | | one row, 90 wide | |
| 300 | | one row, 65 wide | |
| 260 | | one row, 55 wide | 75.7 wide (259) |
| 240 | | one row, 50 wide | |
| 232 | | one row, 48 wide | |
| 228 | three and two, 65.3 wide | one row, 47 wide, square | |
| 220 | | two rows of two, 98 wide | |
| 210 | | two rows of two, 93 wide | |
| 201 | | two rows of two, 88.5 wide | one row, 56.3 wide |
| 190 | | two rows of two, 83 wide | one row, 52.7 wide |
| 180 | three and two, 49.3 wide | two rows of two, 78 wide | one row, 49.3 wide |
| 174 | | | one row, 47.3 wide |
| 172 | two, two and one, 74 wide | | |
| 164 | two, two and one, 70 wide | two rows of two, 70 wide | a row of two and a row of one, 70 wide |

- Tiles are 47 points tall at every width, 8 points from the sidebar's edges and from each other, rows 8 points apart. A shorter last row stays at the leading edge, its tiles as wide as the others.
- Every width fits one rule: at most four across, and fewer if a tile would be under 47 points wide, then as few rows as that allows and as few columns as those rows allow. Four square tiles need 228 points, three need 173, two need 118, so at the least width, 164 points, a row holds two.
- The cap of four holds in wide sidebars: at 500 points, where eight square tiles would fit, five favorites show as three and two.
- Arc's divider doesn't settle at every width: drags to 225 and 227 points ended at 228, to 229 at 232, and to 176 at 180. Clair's divider isn't changed here.
- With two pinned extensions, Arc shows them as 30-point buttons in the URL field at 201 points and wider (at 259 points, with the pointer over the sidebar), and at 190 points and narrower as a row of 28-point tiles above the favorites, which then start 36 points lower. `arc-site-control-center` measured ten extensions, which moved into the URL field only above 340 points, so where they move depends on how many there are. Clair's pinned extensions always have their own row, as that change chose, so this changes nothing in Clair.

## Decisions

### D1. The rule in `FavoritesLayout`, with a 47-point least tile

`FavoritesLayout(count:width:)` takes the most columns from the width: `max(1, min(4, floor((width - 2 × 8 + 8) / (47 + 8))))`, the most 47-point tiles that fit with 8 points at the edges and between them, at most four. Rows and columns follow from it as before, and so do the tile width, the frames, the height and the drop index, which already take the width. The least tile width is a constant of its own (`minimumTileWidth`, 47), equal to the tile's height but named for what it limits. `max(1, …)` keeps one column in a width narrower than one tile, which the sidebar's 164-point least width never gives.

*Alternative:* share `PinnedExtensionsGrid`'s code with a parameter for the cap, the least width and the insets. The two rules differ in each of those and in where the insets are, so one helper with four parameters reads worse than two four-line rules.

### D2. `FavoritesView` builds its rows in `layout()`, as the pinned extensions do

The columns now follow the view's width, so the view takes the count from `FavoritesLayout` for its width in `layout()`, before `super.layout()`, and builds the grid's rows again when the count, the tiles or the drag's slot changed (D6, rule 1). `updateConstraints()` still reads the model: it shows the tiles and finds the slot, and builds the rows at once when either changed, for the width the view has, since it takes a gone favorite's tile out of the grid: a row left for `layout()` would keep an empty cell, whose column AppKit asks to be no width, against the grid's. A new count changes the grid's height, and so the column's, which settles in one more pass, since the count depends on the width alone and nothing in the favorites sets the width.

The room a drag opens is built the same way: the slot's cell joins the cells counted, so a drag in a narrow sidebar opens a slot on the row it would take, and the dragged tile is drawn the size of that slot, as now. The pointer finds its slot through the cells as they show, the open slot one of them (`FavoritesLayout.dropIndex(at:count:openSlot:width:)`): over the open slot it stays there, even where the slot adds a row, which a layout of the favorites alone would put on another row.

### D3. A width change moves the rows without animation

When the sidebar narrows past a wrap point, the grid's rows change at once and the list below moves with them, in the same layout pass as the resize. Arc's grid also changes at once. The room a drag opens still slides, as before.

## Risks / Trade-offs

- [A count from a fractional width at the boundary, such as 227.9 points from a revealed sidebar's animation] → the grid shows two rows until the width reaches 228; it changes at most once per crossing, since the count depends only on the width.
- [Building the rows in `layout()` runs during the window's resize] → the rows are built again only when the count changes, a few times across the whole range of widths, as the pinned extensions' are.
