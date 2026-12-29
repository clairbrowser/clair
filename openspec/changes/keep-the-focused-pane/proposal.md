# Keep a split's focused pane, and click any row in its own place

## Why

A split is meant to show with the pane focused last focused, whichever way it's opened. Two ways lose it: a pinned or favorited split whose pages have closed opens on its leading pane, as nothing remembers the focus without them, and a split moved to a Space of another profile may focus the other pane, as its pages reopen there one after the other. And a pinned tab right under an open folder's last item moves into that folder when a click on its upper half strays, where a folder's own row takes such a click anywhere.

## What Changes

- A pinned or favorited split whose pages have closed opens with the pane focused last focused, after a relaunch too. One never focused opens on its leading pane, as now.
- A split moved to another profile's Space, in Today or pinned, keeps the pane focused last.
- Every kind of row acts as clicked when it's let go anywhere on its own row, and shows no insertion line there.

Out of scope: where the pane focused last is kept while a split's pages are open, which is as it was.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `split-view`: the pane a closed split opens with.
- `profiles`: a split moved to a Space of another profile.
- `sidebar`: a row let go on itself.

## Impact

- The engine: `clair_pin_store`, `clair_splits`, `clair_space_tabs.mm` and one call in `clair_browser_window.mm`, so a new engine. `ClairHost.h` changes in a comment only.
- Saved data: a split's record in `clair.pins` gains an optional `focus`. An older Clair ignores it.
- `ClairUI`: the tab list's drop places.
