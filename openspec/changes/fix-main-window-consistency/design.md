# Design

## Context

Most of the differences come from code that does the same thing twice, so most fixes replace two pieces with one.

## Decisions

- **One view for a title.** `TitledElementView` hovers and says its title in full: a row's box, Back to Pinned URL, a split's chip and a favorite's tile are each one. A chip and its × are siblings in the row, so `TooltipCenter` puts a title under any control over it, in whichever order the pointer entered them.
- **Opening a split.** `SplitRows.open` is the only way in, and a page's own opening (`openSplitPage`), which waited for the engine to open the split, goes.
- **A strayed click is decided at the drop.** The list's own drop compares the target with that of a drop right under the row. The drag's end can't tell a drop from Esc.
- **A page that went.** Chromium reports it as media ending. `ClairTab.isLoading` is true from before a new document commits, and not for a same-document navigation, so no media while it's true means the page went. No engine change.
- **The held look is the pressed look with its fill.** `IconButton.isOpen` gives it to every button, pull-downs included.
- **A split's place** is the engine's: the dropped tab moves beside the other before the split is made. A copy of a pin's page that `ClairUI` made is listed first in Today, so `ClairUI` moves it to the other tab first.

## Risks

- A page that's still loading when its track ends loses its card at once, and gets it back with the next track.
