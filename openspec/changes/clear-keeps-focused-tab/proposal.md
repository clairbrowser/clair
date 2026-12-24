# Proposal

## Why

Clear closes every Today tab of the Space, the one the user is reading included, so clearing the sidebar also takes away the page in front of them. And an incognito window, whose tabs are all unpinned, has no Clear at all, where Arc shows one beside its "Incognito" badge.

## What Changes

- **Clear keeps the focused Today tab.** The sidebar's Clear, Shift+Cmd+K and Tabs › Clear Unpinned Tabs close the Space's Today tabs except the one the window they were used in shows. A split, or a tab with its Peek, counts as one.
- **Alone, the focused tab closes.** When the focused Today tab is the only one, Clear closes it as Close Tab does: the window then shows its next tab, or a new tab page, or closes if that tab was an unused new tab page.
- **From a pinned tab or a favorite,** Clear closes every Today tab, as today.
- **Incognito windows get Clear,** at the trailing end of the badge's row while the pointer is over the sidebar, as in Arc, and Shift+Cmd+K and Tabs › Clear Unpinned Tabs work there. It follows the same rule on that window's own tabs; clearing its only tab closes the window.
- **One wording.** The button's tooltip is "Clear unpinned tabs" and the menu item "Clear Unpinned Tabs" in both kinds of window; Arc's incognito tooltip reads "Clear Today tabs".

**Out of scope:** guest windows, which keep no Clear; any change to what the sidebar's divider looks like.

## Capabilities

### Modified Capabilities

- `pinned-tabs`: what Clear closes, and Clear in incognito windows.
- `tabs-menu`: Clear Unpinned Tabs in incognito and guest windows.

## Impact

- `native/ClairHost.h`: `-[ClairHost clearTodayInSpace:]` becomes `-[ClairBrowser clearToday]`, since what Clear keeps depends on the window. An engine input, so the change needs an engine build.
- `engine/overlay`: `ClairBrowserWindow::ClearToday()` replaces `clair::ClearToday()`.
- `ClairUI`: the incognito badge's row, the Tabs menu's state.
