# Proposal

## Why

Three things go wrong around the tab a window shows after a close or a launch. A window opens a blank new tab page, or closes, while a favorite's page is open and could show instead. A relaunch can open a new tab page over tabs that came back. And a tab closed by its page (`window.close()`) or an extension (`chrome.tabs.remove`) bypasses Clair's choice of the next tab, so Chromium picks one in strip order, which can be a tab of another Space.

## What Changes

- **Open favorites are a fallback after a close.** When the Space has no other open row, the window shows the profile's most recently active open favorite before it falls back to a new tab page. Closing a favorite with no row to show goes to another open favorite. A pinned tab or favorite whose page isn't open is never opened by a close.
- **Only a clean new tab page closes the window.** Closing the Space's only tab closes the window only when that tab is an unpinned new tab page with no history and no open favorite could show in its place. A pinned tab on the new tab page, or a tab that went back to it, closes as any other tab and leaves a fresh new tab page.
- **A launch prefers a tab that came back.** With restoring windows off or on, the window shows a restored tab of its Space, else an open favorite, and opens a new tab page only when there is neither. **BREAKING** for one specified behavior: a restored window that showed a new tab page no longer comes back on a new tab page when its Space has another tab.
- **A close by a page or an extension picks the next tab as the user's close does**, in the same Space, and never closes the window or changes its Space.
- **Removed:** the in-memory mark on a restored tab that said a new tab page had been selected in its window. Nothing stored changes.

**Out of scope:**
- The order of rows, where a new tab goes, and what Cmd+T does.
- Closing a window, moving its tabs to another window, and quitting.
- Deleting a Space and closing idle tabs, which already keep each window on its Space (design D8).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spaces`: changes "Tab chosen after a close" and "The next tab among pinned tabs and favorites", and adds "A tab closed by its page or an extension".
- `browser-window`: changes "Windows restored at launch" and "New tab pages aren't restored".

## Impact

- `engine/overlay/chrome/browser/clair/window/clair_browser_window.{h,mm}`: the choice after a close, the emptied Space's page, the launch and restore choices.
- `engine/overlay/chrome/browser/clair/window/clair_space_session.{h,mm}` and `clair_space_tabs.{h,mm}`: the removed mark, and the tab a restored window selects when its selected one was a new tab page.
- `engine/overlay/chrome/browser/clair/window/clair_window_hooks.{h,mm}` and a new patch, `engine/patches/clair/page-close-next-tab.patch`, to `chrome/browser/ui/unload_controller.cc`.
- The engine key changes, so the branch needs an engine build.
- Runtime tests in `tests/runtime/` and a Changie fragment.
