# Proposal

## Why

A split made from a pinned tab or favorite today takes the pin's own page as a pane and keeps it bound to the pin. The pinned row then stands for a Today split: it was highlighted together with the split's row, and selecting it shows the split instead of the pinned page. Arc never binds an open tab to another tab this way: a split opened from a pinned tab is a tab of its own, and the pinned tab stays as it was.

## What Changes

- **BREAKING** A pinned tab's or favorite's page is never a pane of a Today split. Whatever makes a split with one puts a copy of its page in the split: Option+click and Open Link in Split View in its page, Split with Tab and Add Split View, dragging it onto the page or a pane, a drop on its row or of it on a Today tab's row, and its Peek's Open in Split View.
- The copy is a new Today tab, made as Duplicate makes one, or opened at the pinned URL while the pin's page is closed. A closed pin stays closed.
- The pinned tab or favorite keeps its page, in its place, not selected. Selecting it shows its page alone. Closing or separating the split leaves it untouched.
- A Today split that an earlier version made with a pin's page comes apart at the next launch: the Today tab alone in the split's place, and the page with its pin.
- Rules that only served a pin's page in a Today split go: Split with Tab disabled on such a pin, its pane closing as Close and Keep Pinned, its chip's pin menu, and the highlight rule added earlier in this pull request.
- Pinned and favorited splits (a split pinned as one item) keep their two pages as their own.
- The split row's hover buttons follow Arc: a Today split that isn't selected shows one × that closes both tabs, in place of a × on each chip, which only the selected one keeps. A middle-click on a split's row closes the whole split.
- **BREAKING** A split's row and a favorited split's tile have one menu for the whole split, in place of a tab menu per chip: Duplicate and a submenu per page (Copy Link, Duplicate, Mute); the pin items; Separate Tabs and Move to Space; Rename…, which names the split; Close Split View and Close Tabs Below.
- Duplicate on a split is new: it opens copies of both pages as a new Today split.
- The menu's Close, reported to do nothing on a split, goes with the chips' menus; Close Split View, covered by the runtime suite, replaces it. The report didn't reproduce (design D10).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `split-view`: a split with a pinned tab or favorite holds a copy of its page; Option+click, Split with Tab, drops, Peek's Open in Split View, closing a pane and relaunch follow. The split row's hover buttons, middle-click and menu change, and a split can be duplicated.
- `favorites`: only a favorited split's pages load another site's URL in their pane.
- `pinned-tabs`: Split with Tab on a pinned tab splits a copy of its page.

## Impact

- **Engine** (`engine/overlay/chrome/browser/clair/window/clair_splits.*`, `clair_browser_window.*`, `clair_browser_bridge.mm`, `clair_peeks.*`, `clair_space_tabs.mm`): the split entry points take a copy in place of a pin's page, and the code for a pin's page in a Today split goes. The engine key changes, so `engine.yml` builds a new engine.
- **`native/ClairHost.h`**: two new `ClairBrowser` methods: one opens the copy of a pin's page, for a pin dragged or chosen from the sidebar, open or closed; one duplicates a split.
- **`ClairUI`**: `BrowserWindowController+Split.swift` no longer opens a closed pin before splitting; the split rows, menus and drop rules drop their cases for a pin in a Today split; `highlightedPinTab` goes. `SplitCell`, `NamedSplitCell`, `SplitRows`, `FavoritesView` and `PinsLogic` get the row buttons and the split's menu, with new strings in `Localizable.xcstrings`.
- **Tests**: `ClairUITests` fakes and split, pin and favorite suites; `tests/runtime` `SplitViewTests` and `RestoreTests`.
- **Users**: an existing Today split holding a pin's page is separated once, at the first launch.
