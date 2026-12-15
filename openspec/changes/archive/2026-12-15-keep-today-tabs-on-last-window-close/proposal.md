# Proposal

## Why

Closing the last window on macOS doesn't quit Clair, yet today it closes every tab: the Dock icon or Cmd+N then opens an empty window, and the only way back is Reopen Closed Window. Arc keeps the Today tabs and comes back where the user was, with the pinned tabs and favorites listed but not loaded. The same close also has a bug: while the window's tabs close one by one, the sidebar flickers through every Space and the Space last shown is overwritten with whichever Space closes last, so the next window opens on the wrong Space.

## What Changes

- **Closing a window no longer changes the Space last shown, and the sidebar no longer flickers through Spaces while the window's tabs close.** A page that asks before leaving still shows its tab, in its Space, so the user sees what is asking; staying leaves the window on what it then shows.
- **BREAKING** (specified behavior): closing the last regular window on macOS (the red button, Cmd+Shift+W, or Cmd+W on an emptied Space's clean new tab page) keeps its Today tabs and Today splits. They come back when the window is reopened from the Dock, with Cmd+N, or by anything else that opens a window, and after quitting with no window open and relaunching. Cmd+Q with a window open is unchanged.
- **BREAKING** (specified behavior): pinned tabs and favorites whose pages were open when the last window closed come back not open, as sidebar rows and tiles only, as in Arc. A split of a Today tab with a pinned tab or favorite comes back as the Today tab alone. Peeks and new tab pages don't come back, as today.
- **BREAKING** (specified behavior): Reopen Closed Window no longer exists for a regular window. With no window open, Restore Last Closed Tab (Cmd+Shift+T) reopens the window as the Dock does; with a window open it restores the tabs closed earlier, as before, and never opens the kept Today tabs a second time.
- A window whose close the user cancels by staying on a page keeps every tab of every profile: the window asks each page of each of its profiles before it closes any tab.
- The window reopens as a launch does with one window: on the Space last shown, on its tab last active, else on a new tab page with the command bar open, with no leftover new tab page.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spaces`: "Closing a window keeps its tabs" keeps the last window's Today tabs; a new requirement keeps the Space last shown across a window's close.
- `browser-window`: a new requirement for reopening with no window open; "Tabs always restored at launch" gains the case of a quit with no window open.
- `peek`: "Peeks end with the session" names reopening the window in place of Reopen Closed Window.
- `split-view`: "Splits after a relaunch" covers the reopened last window, and a split with a pinned tab or favorite.

## Impact

- Engine (changes the engine key, so the branch needs an engine build):
  - `engine/overlay/chrome/browser/clair/window/`: `clair_browser_window.mm`, `clair_window_group.{h,mm}`, `clair_space_session.{h,mm}`, `clair_window_hooks.{h,mm}`; `clair_space_tabs.mm` and `clair_space_store.{h,mm}` beside them.
  - `engine/patches/clair/space-session.patch` (two more hunks in `session_restore.cc`) and `peek-session.patch` (one more in `tab_restore_service_helper.cc`), plus a new `last-window-reopen.patch` touching `session_service.cc`, `app_controller_mac.mm` and `browser_live_tab_context.cc`.
- Data: a new session tag on tabs, `clair_unload`, and a new Local State list, `clair.reopen_profiles`. Both are additive; an older Clair ignores them. No identifier changes.
- Tests: `tests/runtime/` (`PeekTests`, `ProfilesTests`, `SplitViewTests`, `LinkRulesTests`, `SpacesTests`, `RestoreTests`, `PinsTests`); the list is in `design.md`.
- `ClairUI` and `ClairHost.h` are unchanged.
- A Changie fragment, since the behavior is user-facing.
