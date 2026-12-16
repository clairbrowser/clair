# Tasks

## 1. The button follows the selection

- [x] 1.1 Revert #456's code and string comment, for pinned tabs and pinned splits. Verify with `PinsLogicTests.theSelectedPinnedTabShowsMinusAndTheOthersCross`, `TabListCellTests.aPinnedTab` and `NamedSplitTests.aPinnedSplitsButtonFollowsTheSelection`, and with `scripts/check-localization.sh`.
- [x] 1.2 Cover × on an open pinned tab that isn't selected, and keep #456's test of closing one while keeping its row, which Close Tab in the menu does. Verify with the two unit tests in `FakePinsTests`.
- [x] 1.3 Restore the runtime suite's `PinsTests.testPinLifecycle` to × on an open pin and on a closed one. Verify that the runtime tests build; the suite runs in the merge queue.
- [x] 1.4 Delete #456's unreleased Changie fragment. Verify that `.changes/unreleased/` no longer holds it.
