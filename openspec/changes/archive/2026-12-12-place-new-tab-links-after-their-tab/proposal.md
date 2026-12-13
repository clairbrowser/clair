# Proposal

## Why

A link that opens a new active tab, as a `target="_blank"` link or Cmd+Shift-click does, goes to the top of the sidebar's tab list, far from the tab it was clicked in, which the user then loses track of. A link opened in the background already follows its tab; one opened in the foreground should too, as Chromium places it.

## What Changes

- **Links opened in a new foreground tab follow their tab.** The new tab is inserted directly below the row of the tab the link was clicked in, its Peek and split included, before the tabs opened from that one in the background. From a tab not in the list, as a pinned tab or a favorite, it goes at the top of the list, as before.
- **It counts as opened from that tab.** A later link that tab opens in the background follows it too, with the others opened from the tab.
- **Shift+click inside a Peek** opens its new tab the same way: directly below the Peek's parent, rather than at the top.

**Out of scope:**
- Where Cmd+T, the "New Tab" row, the command bar, extensions and links from other apps put their tabs: still the top of the list.
- Links opened in the background: unchanged.

## Capabilities

### Modified Capabilities

- `sidebar`: "New tabs at the top" no longer covers a link opened in a new foreground tab; a new requirement, "Links opened in a new foreground tab", places it below its tab and counts it among the tabs that came from that tab, which links opened in the background follow; "An expanded Peek goes below its tab" is no longer the one exception.
- `peek`: "Links inside a Peek" opens a Shift+clicked link's tab below the Peek's parent.
