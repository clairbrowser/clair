# Tasks

## 1. The button follows the page

- [x] 1.1 Choose a pinned row's button by whether its page is open, and show Cmd+W only on the selected one (design D1, D2). Verify with `PinsLogicTests.anOpenPinnedTabShowsMinusAndAClosedOneCross`, `FakePinsTests.closingAnUnselectedPinnedTabKeepsItsRowAndTheShownTab` and `TabListCellTests.aPinnedTab`.
- [x] 1.2 Do the same for a pinned split's row (D1). Verify with `NamedSplitTests.aPinnedSplitsButtonFollowsItsPages`.
- [x] 1.3 Click − on an open, unselected pinned tab and × on a closed one in the runtime suite's `PinsTests.testPinLifecycle`. Verify that the runtime tests build; the suite runs in the merge queue.
- [x] 1.4 Update the string catalog's comment for "Close and Keep Pinned". Verify with `scripts/check-localization.sh`.
- [x] 1.5 Bring `add-folder-hover-list`, whose rows show the same buttons, in line with the new rule. Verify with `openspec validate --all --strict`.
- [x] 1.6 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
