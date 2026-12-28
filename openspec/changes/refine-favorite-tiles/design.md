## Context

`FavoritesView` lays the tiles out in a grid view, with an empty cell for a drag's slot. `FavoriteTileView` draws a tile and takes its mouse events. The window's controller asks the engine.

## Goals / Non-Goals

**Goals:** the behavior in the specs, without an engine change.

**Non-Goals:** tab rows, whose press, spinner and favicons stay as they are; the menu of a favorited split.

## Decisions

- **The dragged tile takes the slot's cell.** The tile itself, hidden, sits where the slot is, rather than leaving the grid for the empty cell. After a drop it's already in its place, so nothing moves. The slot, and a drop's index, then count the other tiles only, which is also how the engine counts: the controller no longer corrects the index.
- **One decision for a click.** `FavoriteClick` turns the click count and the modifier keys into what's asked, with no view; the controller carries it out on the page clicked, a single favorite's or a pane's.
- **Cmd+click copies the page, then goes back.** The engine has no call that moves a live page out of its pin and keeps the pin. A copy has the page's URL and history, but loads again, and loses what was typed in the page. A new engine call was rejected for now: it would need an engine build for that difference alone.
- **The fill decides whether a glyph is lost.** `PageIconView.adaptsFavicon` went by the appearance. The shown tile is light in Dark Mode too, so its view says so (`isOnLightFill`): a black glyph stays black on it.
- **The shadow has a hole.** The active row's shadow view, which shows only around its shape, now takes a colour and a radius and serves the tile as well.

## Risks / Trade-offs

- [Cmd+click on a page with unsaved input loses it in the copy] → The favorite keeps its page unless it's away from its pinned URL, and Back returns to it.
