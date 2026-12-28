## Why

A favorite's tile answers a click with little motion and one meaning: a favorited split opens on whichever page had the focus last, whichever half is clicked, and Cmd and Option do nothing. Reordering makes room for one tile more than there is, so the grid can gain a row or a column on the way. A black favicon is hard to see on a dark tile, and a white one on a light tile.

## What Changes

- The shown tile's ring is its icon's main colour at half strength, or a neutral grey for an icon without a colour, in place of an opaque lightened colour or the accent colour. The tile casts a faint shadow.
- A favorite dragged within the grid hides its own tile, and the slot stands in for it.
- A press springs, and the Peek's badge springs out of the tile's middle and goes back there.
- A click on a favorited split's tile gives the focus to the page clicked, and a double-click takes that page back to its pinned URL.
- Cmd+click leaves the favorite's page in a new Today tab, in the background. Option+click opens the favorite in Split View with the open tab.
- Favicons on tiles have rounded corners, and a black or white glyph that would be lost on its tile is drawn in an ink that shows.
- A page that loads without a favicon shows the globe, not a spinner.
- Mute is disabled in a favorite's menu while its page makes no sound.

## Capabilities

### Modified Capabilities
- `favorites`: the tile's look, its clicks, its menu, its badge and reordering.
- `split-view`: the favorite split tile's ring and clicks.

## Impact

`ClairUI` only: `FavoriteTileView.swift`, `FavoritesView.swift`, a new `FavoriteClick.swift`, `PageIconView.swift`, `BrowserWindowController+Pins.swift`. No engine input changes: the clicks use the calls that already copy a pin's page, take it back and make a split.
