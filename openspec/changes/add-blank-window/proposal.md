# Proposal

## Why

Every Clair window lists the same tabs, so a side task, such as planning a trip or comparing products, always adds its tabs to a Space. Incognito is the only window with tabs of its own, and it's signed out. Arc has a Blank Window for this: a normal, signed-in window outside every Space.

## What Changes

- **File › Blank Window (Ctrl+Cmd+N)** opens a window on the current Space's profile, with no tab and the command bar open.
- **The window keeps its own tabs.** They're in no Space and no other window, and the sidebar shows no pinned tabs, favorites, folders or Space switcher. Its header reads "This Window".
- **"Move to…"** in the header sends all its tabs to a Space and closes the window.
- **Closing it closes its tabs.** Restore Last Closed Tab brings the window back.
- **After a relaunch** it follows "When opening Clair, restore windows from previous session": with it off, as by default, a quit or a crash loses the window's tabs. After an update it always comes back.
- **Links from outside**, and anything else that opens a page without a window of its own, never open in a blank window.
- **The last regular window's tabs are kept** when it closes, whether or not a blank window is open.

Not included: dragging a tab out of the sidebar to make a blank window, a Dock menu item, moving a single tab between a blank window and a Space from its menu, and renaming the window.

## Capabilities

### New Capabilities

- `blank-window`: opening a blank window, what its sidebar shows, which tabs it holds, moving them to a Space, and what happens to it on close, relaunch and update.

### Modified Capabilities

- `browser-window`: the rules for launching and for reopening with no window open also set blank windows apart.
- `spaces`: tabs in a blank window belong to no Space; closing a window, new windows, swipes and Move to › take blank windows into account.
- `sidebar`: the footer's switcher, the plus menu and the sidebar's own menu in a blank window.
- `pinned-tabs`: no pinned section or favorites in a blank window.
- `tab-folders`: no folders in a blank window.
- `tabs-menu`: Pin Tab, New Folder…, Move to › and Clear Unpinned Tabs in a blank window.
- `tab-selection`: the selection's menu in a blank window.
- `split-view`: splits in a blank window, without the pin and favorite items.
- `tab-auto-close`: a blank window's tabs are left alone.
- `media-player`: a blank window shows only its own tabs' cards.
- `link-rules`: a matched link never opens in a blank window.

## Impact

- **Engine:** `clair_space_tabs`, `clair_browser_window`, `clair_window_group`, `clair_space_session`, `clair_browser_bridge` and `clair_tab_auto_close` in the overlay; a new patch for Chromium's session service, session restore, tab restore, browser creation and choice of window. It needs a new engine.
- **Contract:** additions to `native/ClairHost.h`. Nothing is removed or renamed.
- **ClairUI:** the window model, the sidebar's header, the File menu, and new strings in the catalog.
- **Saved data:** a mark on blank windows in Chromium's session file. Saved Spaces, pinned tabs and favorites don't change.
- **Documentation:** `docs/product.md`, `docs/native-window.md` and a release note.
