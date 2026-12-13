# Tasks

## 1. Engine

- [ ] 1.1 Keep a Today split's name in both panes' tags and the session, a pinned split's in its record, carried through pinning, unpinning, Separate Tabs and replacing a pane, behind `-setSplitName:forTab:`, `-setName:forPinnedSplit:`, `ClairTab.splitName` and `ClairPinnedSplit.name` (design D1 to D3). Verify by the engine building in `engine.yml`.

## 2. Sidebar

- [x] 2.1 Add `NamedSplitCell` and `SplitCountBadge`, make Rename… in a split row's menu name the split, and show a named split as one row (design D4). Verify with `NamedSplitTests` and `TabListRowTests.aNamedSplitsRowIsSound` passing with `ClairUI`'s unit tests.
- [ ] 2.2 Name, clear and relaunch a Today and a pinned split in the test copy, and compare the named row with Arc's with `tests/probe/compare.sh`. Verify by the probe's screenshots.
- [x] 2.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
