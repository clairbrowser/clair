# Proposal

## Why

With the location bar set to the toolbar, a Peek's own toolbar has only back, forward, reload, the link icon and the host, as in Arc. The tab's toolbar is washed out behind the Peek and a click on it closes the Peek, so nothing in the window runs a pinned extension, or opens the site controls, for the page in the Peek. The missing extensions also look like a bug.

## What Changes

- **Pinned extensions in the Peek's toolbar.** It shows them at its trailing end, as the tab's toolbar does, with their badges, menus and order, acting on the Peek's page.
- **The site-controls button in the Peek's toolbar,** nearest the Peek's trailing edge. It opens the Site Control Center below it, for the Peek's page, so unpinned extensions, those left out for lack of room, and Site Info are reachable too.
- **What they open belongs to the Peek.** While the Peek's toolbar shows, extension popups open at the Peek's top-trailing corner, and Chromium's bubbles, such as permission prompts and page info, hang from its site-controls button, not from the washed toolbar behind it.

**Out of scope:** the sidebar toggle, the split button and the screen-sharing indicator, which the Peek's toolbar still doesn't have; and a Peek with the toolbar off, where the sidebar's controls act on the Peek as they do today.

## Capabilities

### Modified Capabilities

- `page-toolbar`: the Peek's toolbar gains the pinned extensions and the site-controls button.
- `extensions`: a popup opens by the Peek's corner while the Peek's toolbar shows.
- `browser-window`: Chromium's bubbles attach to the Peek's toolbar while it shows.
- `site-control-center`: "Closing when its button goes away" covers the Peek's button.

## Impact

`ClairUI` only: the page header, the window's bubble anchors and the Site Control Center's place. No engine change, so the engine key stays the same, and no new text.
