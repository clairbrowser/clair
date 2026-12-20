# Proposal

## Why

In Arc, double-clicking a favorite that has navigated away from its pinned URL takes it back there, as Back to Pinned URL does. In Clair the second click does nothing more than the first, so going back takes the context menu's Edit Pinned Page › Back to Pinned URL, two levels down. The owner asked for Arc's double-click.

## What Changes

- Double-clicking a favorite's tile while its page is open away from its pinned URL loads its pinned URL, as Back to Pinned URL does (`pinned-tabs`): a new navigation, so Back returns to where it was.
- The first click of the double-click still selects the favorite, as a click does.
- A favorite at its pinned URL, or whose page wasn't open before the double-click, isn't reloaded: the double-click only selects it.
- A favorited split's tile is unchanged: it has no Back to Pinned URL (`split-view`), and a double-click only selects it.

Not in this change: a double-click on a pinned tab's row, which renames it (`tab-names`), as in Arc.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `favorites`: a new requirement, double-clicking a favorite goes back to its pinned URL.

## Impact

- `native/ClairUI`: `FavoriteTileView` (`FavoriteTileView.swift`) takes the double-click, and `FavoritesView` gives a single favorite's tile what it does.
- `native/ClairUITests`: `FavoritesViewTests`.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same: `returnToPinnedURL(_:)` already exists.
- A Changie fragment, since the change is user-facing.
