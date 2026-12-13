# Design

## Context

A Clair split is a Chromium split of two adjacent tabs (`add-split-view` D1); a pinned or favorited split also has a record in `ClairPinStore` (D10). Neither had a name: the sidebar's split row (`SplitCell`) showed a chip per page, and Rename… in a chip's menu renamed that page's tab, or its pin. Arc, probed with `tests/probe/` on 2026-12-12 (Arc 1.170, a pinned split in a folder, moved to Today and back):

- The split row's menu has Rename… for the split (and Change Icon…; once named, Reset Name and Icon), with a "Tab Options" submenu per tab.
- Rename… turns the row into one row: a 16 pt tile, 4 pt corners, white tinted with the accent colour (231 231 251 over the sidebar's 209 207 230, 237 238 253 on the selected row), holding the tab count in bold accent, centred where a favicon is, and a field holding "2 Tabs", selected, with the placeholder "Title".
- Return keeps the name: the row shows the badge and the name where a tab's title starts. Return on "2 Tabs" unchanged leaves the split unnamed, with its chips. An empty name, kept, makes it chips again.
- A named split, hovered, shows one × in Today and − (selected) in the pinned section. Its name survives moving it between the pinned section and Today. Double-clicking a split's row, named or not, doesn't rename it.

## Decisions

### D1. A Today split's name rides in both panes' tags

`SpaceTag` gains `split_name`, written to the session as `clair_split_name` with the other tags (and kept for Reopen Closed Tab and Window), and read back in `ReadSpaceExtraData`. `ClairSpaceTabs::SplitNameOf(tab)` is the split's name when both panes carry the same one; a tab whose partner closed keeps its own, which names nothing with another tab, so the engine needn't clear tags as tabs close (which at quit could race the session's own writes). Separate Tabs clears both; replacing a pane (`ClairSplits::Replace`) hands the name to the replacement.

*Alternative:* keep names in `ClairSplits`, keyed by `SplitTabId`. Rejected: the session would need a new record of its own, and tags already ride through restore, Reopen Closed Window and moves between windows.

### D2. A pinned or favorited split's name is its record's

`PinnedSplit` gains `name`, stored as `"name"` in its `clair.pins` record. `ClairPinStore::SetName` takes a split's ID as well as a pin's. Pinning a named Today split passes its name to `CreateSplit` and clears the tags; unpinning gives both pages the name in their tags. A pane closed out of a pinned split keeps the record in its removal, so Restore Last Closed Tab brings the name back.

### D3. The contract

`ClairTab.splitName` (the same for both tabs; a pinned split's own), `ClairPinnedSplit.name`, `-setSplitName:forTab:` (a pinned split's pages name its record) and `-setName:forPinnedSplit:` (while its pages are closed). Nil or an empty name clears.

### D4. A named split is another kind of row

`TabListContent.namedSplit` with `NamedSplitCell`, a `TabListTitleCell` whose leading view is `SplitCountBadge`, so the name, its field, the button and the title's truncation are a tab row's. A split shows this way while it has a name or is being named; the table gives a row that changes kind a new cell, whose field takes the keyboard as it joins the window. `RowRename.Row` gains `.split(TabID)` and `.pinnedSplit(PinnedSplitID)`. The chips no longer rename anything: the chip menus' Rename… (`TabMenus`, `PinMenus`) takes a `renameSplit` action.

## Risks / Trade-offs

- [Two splits given the same name, separated and recombined crosswise, share it] → harmless, and only through a pane closed without Separate Tabs.
- [The engine change needs an engine build] → `engine.yml` on the branch.
