# Design

## Context

The Peek's toolbar is a `PageHeaderView` in the `.peek` slot, the same class as the tab's toolbar. It already makes a button for every pinned extension; `PageHeaderContent.peek` answers false to `showsExtensions` and `showsSiteControls`, so its arrangement leaves them out. A shown Peek is Chromium's active tab, and extension actions, page info and the Site Control Center act on the active tab, so they already act on the Peek's page.

What assumes the tab's toolbar is where things open: `BrowserWindowController.focusedToolbar`, whose `controlFrames()` anchor the bubbles; `anchorResolver`'s `card`, whose corner places extension popups; and `SiteControlCenterPlace`, which names the sidebar or a pane.

## Decisions

### D1. The header shows them by its content

`PageHeaderContent.peek` answers true to `showsExtensions` and `showsSiteControls`, and still false to the sidebar toggle, the indicators and the split button. The trailing group then places them, and leaves them out in a narrow Peek, with the rules the tab's toolbar has. The site controls never go before the extensions, so what is left out stays reachable from the Site Control Center.

*Alternative:* the pinned extensions alone. Rejected by the author: extensions left out or not pinned would have no button.

### D2. Anchors come from the Peek's toolbar while it shows

`focusedToolbar` becomes the Peek's toolbar while `model.shownPeek` is set and no still shows, else the focused pane's header, and the resolver's `card` becomes the Peek's card, in window coordinates, in the same case. Everything that hangs from a header follows from these two: permission prompts and page info from the Peek's site-controls button, and an extension's popup from the Peek's top-trailing corner, with its tile as the anchor, so that a second click on the tile, where the popup doesn't cover it, closes the popup. With the toolbar off outside a split, no header shows and the sidebar's controls anchor, as now.

An indicator's bubble (screen sharing) falls back to the site-controls button, as for any indicator a header doesn't show.

The resolver's `card` was also wrong without a Peek: it converted the card's frame, which is in its pane's coordinates since the panes became a split view, as if it were in the page area's, so popups opened off by the card's inset, and by the leading pane's width from a split's trailing pane. It now converts the card's own bounds, which restores `extensions`' "Opening a popup from the toolbar" and "A popup from the trailing pane".

*Alternative:* leave popups at the page card's corner. Rejected: they would open beside the Peek, over its round buttons, away from the tile that was clicked.

### D3. The Site Control Center has a Peek place

`SiteControlCenterPlace` gains `.peek`. The button's click sets the place for its slot, and `presentsSiteControlCenter` is true for the Peek's header while the place is `.peek` and a Peek shows. When the Peek closes, expands or hides with its tab, the header's effect clears `isSiteControlCenterOpen`, as it does for a pane that loses the focus, so the popover closes and the next button opens it with one click. `shownPeek` is what changes as a Peek starts to close, so the popover doesn't ride the closing animation.

## Risks / Trade-offs

- [This departs from Arc, whose Peek toolbar has neither] → the author's decision.
- [The washed toolbar behind the Peek has the same controls with the same accessibility identifiers, and comes first in the tree] → as back, forward and the host already do. A runtime test that means the Peek's looks inside `clair.peekToolbar`.
- [A Peek is about 80% of the card's width, so it leaves extensions out sooner than the tab's toolbar] → they are in its Site Control Center.
