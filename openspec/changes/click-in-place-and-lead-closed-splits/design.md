# Design

## Context

The tab list already clicks a row that is let go where it stays (`TabListTable.stays`, `draggedClick`), for the rows a click opens. The favorites' grid has its own drag code. The engine focuses the pane whose page Chromium counts as active last, and a page counts as active when it's made.

## Decisions

- **D1. A folder's row is a row a click opens.** Its press opens on the release as a tab's does, so it takes the tab list's path for the click and for a drop in place, and its cell no longer handles its own click. A dragged folder has a place of its own over its row, all of it: the gap under an open folder's row is in the folder, where it can't go.
- **D2. The favorites compare the slot with the tile's own index.** The tile hands its click to the grid as the drag starts, so Cmd and a double-click mean what they mean on the tile. The drop holds the tile in place before the drag's image goes, as a move does, so it doesn't flash.
- **D3. Pages opened together count as looked at together.** Both pages of a split that opens get one last active time, and the leading pane wins a tie. A page opened beside one already open counts as looked at just before it. The rule stays in one place, `ClairSplits::LastFocusedPane`, whatever opens the split; the session saves the times, so a relaunch keeps it. Nothing records which pane was focused in a split whose pages have closed: it opens as one never used.
- **D4. The engine asks ClairUI for a favicon's image.** The rule for a black or white glyph stays in Swift alone. Chromium's two menus share no code, so the one patch has a call in each. Without ClairUI, or with an older one, the favicon shows as it is.

## Risks

- A page's last active time also decides when an unused tab closes (`tab-auto-close`), so the time given is always now or that of the page it opens beside, never an old one.
