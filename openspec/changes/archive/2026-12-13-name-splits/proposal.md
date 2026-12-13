# Proposal

## Why

Rename… on a split's row in the sidebar renamed the tab whose chip was under the pointer, so naming a split meant naming each of its tabs, and its row still showed two chips. Arc names the split itself: probed on 2026-12-12 (Arc 1.170), Rename… on a split view's row turns the row into one row with a badge holding the number of its tabs and a field holding "2 Tabs", selected; the name kept, the row shows the badge and the name in place of the chips; an empty name, kept, makes it a row of chips again.

## What Changes

- **Rename… names the split.** In a split row's menu, Today or pinned, whichever chip was right-clicked, Rename… names the split as a whole, in place, as Arc does. Its tabs keep their own names.
- **A named split is one row.** A badge with the number of its tabs where a tab's favicon is, and its name, in Today and in the pinned section. Hovering a named Today split shows one ×, which closes both its tabs; a pinned one keeps its − or ×. Its menu is its focused pane's, or its leading pane's.
- **An empty name undoes it.** Keeping an empty name removes the split's name, and the row shows its chips again. Keeping "2 Tabs" unchanged names nothing.
- **The name lasts.** Through pinning and unpinning, Pin to Favorites, Move to Space, another window and relaunches that restore the split; Separate Tabs drops it. A Today split's name rides in both its tabs' session data; a pinned or favorited split's in its record.
- **Engine contract (breaking for `ClairHost.h`).** `ClairTab.splitName`, `ClairPinnedSplit.name`, `-setSplitName:forTab:` and `-setName:forPinnedSplit:`.

**Out of scope:** Arc's Change Icon… and Reset Name and Icon for splits; showing a split's name in the window's title or the tab switcher; the favorites grid, whose split tiles show no titles (a favorited split's Rename… stays the favorite's dialog); importing Arc's split names.

## Capabilities

### Modified Capabilities

- `split-view`: new requirements "Naming a split", "Clearing a split's name", "The named split's row" and "A split's name lasts", and "The split row's menu" changed for them.
