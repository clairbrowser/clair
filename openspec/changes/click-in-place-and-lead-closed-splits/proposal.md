# Act on a click in place, and lead a closed split

## Why

Three things in the interface still differ from the same thing elsewhere. A folder's row and a favorite's tile let go in their own place do nothing, where a tab's row acts as its click. A split that opens for the first time focuses its trailing pane, for no reason but that Chromium made that page last. And the Bookmarks menu shows a black or white favicon as it is, lost on the menu, where Clair's own menus draw it in the text's colour.

## What Changes

- A folder's row let go in its own place opens or closes the folder, and a favorite's tile opens the favorite or the favorited split.
- A split with no pane focused last shows with its leading pane focused, wherever it's opened from. One with a pane focused last keeps it, as now.
- The Bookmarks and History menus draw a page's favicon as Clair's other menus do.

Out of scope: the Space switcher's items, which do nothing when let go in their own place.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: a folder's row let go in its own place, and the favicons of the Bookmarks and History menus.
- `favorites`: a favorite let go in its own place.
- `split-view`: the pane focused as a split first shows.
- `chromium-engine`: the hook that hands those menus' favicons to Clair.

## Impact

- The engine: `clair_splits.mm`, `clair_space_tabs.mm`, `clair_importer.mm`, `clair_native_layer.mm` and one new patch, so a new engine.
- `ClairHost.h`: one optional class method on the entry point.
- `ClairUI`: the tab list's press and drop, and the favorites' drop.
