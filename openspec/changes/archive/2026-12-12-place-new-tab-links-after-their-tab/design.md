# Design

## Context

`clair::NewTabIndex`, called from `TabStripModel::AddTab` (`native-window-hook.patch`), decided where a native window's new tab goes. A link opened in the background (a `PAGE_TRANSITION_LINK` without `ADD_ACTIVE` or `ADD_FORCE_INDEX`) was marked with the active tab, its opener, and `ClairSpaceTabs::Insert` placed it after that tab and the tabs opened from it (`PlaceAfterFamily`). Every other link without a forced index, that is one opened in a new foreground tab, got strip index 0, which `Insert` reads as the top of the list. Chromium itself puts such a tab right after the active tab (`TabStripModel::DetermineInsertionIndex`).

Only real links come as `PAGE_TRANSITION_LINK` without a forced index: `chrome.tabs.create` uses `PAGE_TRANSITION_FROM_API`, DevTools' `Target.createTarget` `PAGE_TRANSITION_AUTO_TOPLEVEL`, the command bar `TYPED`, and Clair's own opens `TYPED` or `AUTO_BOOKMARK`.

## Decisions

### D1. One mark for links, in the background or not
`ClairSpaceTabs::MarkOpenedInBackground` becomes `MarkOpenedFromLink(contents, opener, in_background)`, and `NewTabIndex` marks every unforced link with the active tab, whether `ADD_ACTIVE` is set or not. Its strip index is the end of the strip for both, as it already was for background links: the sidebar's order is the list's, not the strip's.

### D2. Directly after the opener's row
`Insert` places a foreground link with `PlaceAfterRow`: directly after the row holding the opener, past either pane of its split and its Peek wherever they're listed, or at the top when neither pane is listed, as for a pinned tab or a favorite. `PlaceAfterFamily` and `PlaceAfterRow` share `RowIndex`, which finds where the opener's row is listed. A Peek's link, from Shift+click or a `target="_blank"` link inside it, has the Peek as the active tab, and `RowTabOf` turns it into its parent, as for background links.

*Alternative:* after the opener's family, as a background link. Rejected: the user asked for the tab right after the one they clicked in, and Chromium does the same; the family stays together after it.

### D3. The foreground tab joins its opener's family
The new tab's `SpaceTag::opener` is set as a background link's is, so `OpenedFrom` counts it among the tabs opened from its opener: a later background link from that tab goes after it and the rest of the family, rather than between the opener and it.

## Risks / Trade-offs

- [A page's script opening a tab with a user gesture, as `window.open`, is a link too] → it follows its tab, as in Chromium; a popup window is a window, not a tab, and is unaffected.
- [The engine key changes] → the engine has to be rebuilt before the PR merges.
