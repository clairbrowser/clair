# Tasks

## 1. The engine

- [x] 1.1 Add `ClairTabIndicatorsShared`, set it from `IsBeingMirrored`, include it in `PlaysOrRecords`, and leave the tab-sharing infobar alone (design D1, D2); verify in the test copy, with the branch's engine, that a page that shares a tab gets its frames, with the tab in front and in the background, and until the page stops
- [x] 1.2 Add a runtime test that shares a tab and stops, with its page; verify it passes locally

## 2. The window

- [x] 2.1 Show the recording dot for a shared tab, with its own label (design D2), and sync the catalog; verify with unit tests of the bits, a row and a switcher card, and `scripts/check-localization.sh`
- [x] 2.2 Add `SharedTabBorderView` and show it on the cards (design D3, D4); verify with unit tests of its pulse, its line, which card shows it as the model changes, and `expectSoundLayout(of:sizes:)`

## 3. Checks

- [x] 3.1 Record the border in the test copy and compare its place, width, period and colour with `arc-reference/README.md`; verify they match
- [x] 3.2 Run `tests/probe/resize-walk.sh --states` with the states the change touches; verify no layout fault
- [x] 3.3 Update `docs/native-window.md` and `tests/probe/README.md`, and add the Changie fragment
