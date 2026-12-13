# Tasks

## 1. Animate tab rows

- [x] 1.1 Add `TabListChange.Style.fade(opening:)` for tabs whose rows only come or only go, with nothing else changing (design D1). Verify with `TabListChangeTests` (`aTabOpeningFadesIn`, `aTabClosingFadesOut`, `aTabReduceMotionOrAnotherSpaceIsAtOnce`, `otherChangesAreAtOnce`) and `ClairUI`'s unit tests passing.
- [x] 1.2 Fade a closed tab's row out with the table, and a new tab's row in with layer animations, the rows below sliding (design D2). Verify by recording opening and closing a tab in the test copy with `tests/probe/record.sh` and comparing the frames with Arc's.
- [x] 1.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
