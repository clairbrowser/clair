## Why

The toolbar shows only the page's host. Someone who needs to see where on a site they are, or which scheme, port or query a page has, must open the command bar. Arc has a setting for this, "Show full URL when Toolbar is enabled", and Clair doesn't.

## What Changes

- Settings › Advanced gets the toggle "Show full URL when Toolbar is enabled", right below "Allow window dragging from the top of webpages", as in Arc. It's off by default, as Arc's is.
- While it's on and the toolbar shows, the toolbar, a split's pane headers and a Peek's toolbar show the page's whole URL, with what's around the host dimmed.
- A URL too long for its room is cut at its end. It never pushes out a control that the host alone would leave room for.

Out of scope: Arc's "Show Full URL" item in the host's context menu, and the sidebar's URL field, which keeps showing the host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `settings-window`: the new toggle on the Advanced page.
- `page-toolbar`: what the toolbar shows while the toggle is on, and how it gives way in a narrow window.

## Impact

`ClairUI` only: `ToolbarPreference`, the Advanced page, `URLDisplay`, `PageHeaderState` and `PageHeaderView`. No change to `ClairHost.h` or the engine: the tab's `urlText` already holds the URL formatted for people.
