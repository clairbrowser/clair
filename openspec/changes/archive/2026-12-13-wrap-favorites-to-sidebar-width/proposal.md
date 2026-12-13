# Proposal

## Why

Clair's favorites grid takes its columns from the number of favorites alone: four favorites stay in one row at any sidebar width, so in a narrow sidebar each tile shrinks to about 31 points wide and 47 tall. Arc's favorites wrap to the sidebar's width instead: a tile is never narrower than it is tall, so four favorites become two rows of two once a sidebar is too narrow for four square tiles. `favorites` took Arc's rule only at the default width, where the two agree, and says nothing about other widths.

## What Changes

- **Favorites wrap to the sidebar's width, as Arc's do.** A tile is at least 47 points wide, square at the least, and at most four fit across. The grid takes as few rows as that allows, then as few columns as those rows allow, as now. Four favorites show four across at 228 points and wider, and two rows of two below; three show three across at 173 points and wider, and a row of two and a row of one below.
- **Arc's measurements are kept** in this change's design, with the widths where Arc's grid wraps, so the rule can be checked again.
- A drag over the favorites makes room in the grid as wide as the sidebar allows, as the tiles do.

**Out of scope:** pinned extensions, which already wrap to the sidebar's width (`sidebar`, "Pinned extensions wrap to the sidebar's width") and, unlike Arc's, stay in their own row below the URL field at every width, as `arc-site-control-center` chose; and Arc's divider, which snaps to a few widths near 228 points.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `favorites`: "Favorites grid" wraps to the sidebar's width, with tiles at least 47 points wide.

## Impact

- `native/ClairUI/FavoritesLayout.swift` (the rule), `native/ClairUI/FavoritesView.swift` (the grid's columns now follow its width, so it builds its rows in `layout()`, as `PinnedExtensionsView` does).
- `native/ClairUITests/PinsTests.swift` and `FavoritesViewTests.swift`.
- `docs/native-window.md`, where it describes the favorites' grid.
- A Changie fragment.
