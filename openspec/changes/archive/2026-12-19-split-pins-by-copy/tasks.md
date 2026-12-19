# Tasks

## 1. Engine: a pin's page is copied into a split

- [x] 1.1 Add `ClairSplits::CopyOfPinned` (design D1), with the copy as the first Today tab of the shown Space, and for a tab another window holds; verify by reading it against `-[ClairBrowser duplicateTab:]`, which it shares its code with
- [x] 1.2 Pass each tab through it in `ClairBrowserWindow::SplitTabs`, `SplitWithNewTab`, `ReplacePane`, `OpenPeekInSplit` and `ClairSplits::OpenLink`'s new-tab branch, placing the split's row as D2 says; verify with the runtime tests of 4.2
- [x] 1.3 In `OnSplitTabChanged(kAdded)`, separate a restored split holding a lone pin's tab and replace the pane of one Chromium made (D3); verify with the runtime tests of 4.2 and 4.3
- [x] 1.4 Add `-[ClairBrowser openCopyOfPin:]` to `native/ClairHost.h` and `clair_browser_bridge.mm` (D4); verify the header's comment says what it returns for an open pin, a closed pin and an unknown pin
- [x] 1.5 Remove the engine's cases for a bound tab in a Today split (D5), and update `docs/native-window.md` where it describes them; verify `grep -rn "Today split" engine/overlay` finds no such case left
- [x] 1.6 Once 5.1 and 5.2, the other engine work, are in, push the branch and build its engine (`gh workflow run engine.yml -f ref=<branch>`); verify the run publishes `chromium-engine-<key>` for `scripts/engine/engine-key.sh`'s key

## 2. ClairUI: splitting from a pin

- [x] 2.1 Give `FakeBrowser` and `FakeHost` the engine's behaviour: the copy in `split(tab:with:side:)`, `splitWithNewTab`, `replacePane`, `openPeekInSplit`, and `openCopy(ofPin:)`; verify with new `FakeSplitTests` cases: a split from a pin's tab holds a copy, the pin's tab has no partner, and a closed pin stays closed
- [x] 2.2 Call `openCopy(ofPin:)` from the drop on the page or a pane, the drop on a row, and the pin's Split with Tab ›, and delete `whenPinOpens`, `pendingPinSplit` and `finishPendingPinSplit`; verify with `SplitWindowTests`: each path leaves the pin's page as it was and makes a Today split in the place D2 gives
- [x] 2.3 Remove ClairUI's cases for a pin in a Today split (D5), `highlightedPinTab` and its test included; verify with a `SplitWindowTests` case named for the bug: after a split from a pinned tab, the pin's row isn't highlighted, and activating the pin shows its page with no shown split
- [x] 2.4 Run `xcodebuild … test` with `-only-testing` for `SplitWindowTests`, `FakeSplitTests`, `SplitRowListTests`, `PinsLogicTests`, `FavoritesViewTests` and the tab list suites the menus and drop rules touch; verify they pass, and `scripts/check-localization.sh` passes

## 3. Specs and release note

- [x] 3.1 Replace the Changie fragment added earlier in this pull request with one for this behaviour; verify `.github/scripts/merge-gate` Changie check passes
- [x] 3.2 Sync the delta specs into `openspec/specs/` (`split-view`, `favorites`, `pinned-tabs`), which also replaces the highlight sentence and scenario added earlier in this pull request; verify `openspec validate --all --strict` passes

## 4. Checks against the built engine

- [x] 4.1 With `tests/probe/launch-clair.sh` and the probe, pin a tab, Option+click a link in it, select the pin, then drag a favorite onto the page; verify in the accessibility tree that only one of the pin's row and the split's row is selected each time, and that the pin's row shows its page alone
- [x] 4.2 Add `SplitViewTests` runtime tests: Option+click in a pinned tab, a favorite dragged onto the page (open and closed), Split with Tab on a pinned tab, a favorite's Peek opened in a split, and Open Link in Split View from a favorite; update the tests that expect a pin's page in a Today split; verify with `tests/runtime/run.sh` for `-only-testing:ClairRuntimeTests/SplitViewTests`
- [x] 4.3 Add a `RestoreTests` case that launches with a saved Today split holding a favorite's page; verify it comes back as the Today tab alone with the favorite's page open
- [x] 4.4 Run `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh --states split-shown,drop-split-pin,pin-open,favorite-shown,menu-pin,menu-favorite,menu-split --modes light`; verify the pixel report shows only the intended differences, and put it in the pull request

## 5. The split row's buttons and menu

- [x] 5.1 Reproduce the menu's Close doing nothing on a split in the test copy (`tests/probe/launch-clair.sh`), trace it and fix its cause (D10); verify with a runtime test that fails before the fix, and name the cause in the pull request — Not reproduced on main's engine (`15fd4e79bac0c7f4`) with the probe: Close Tab in the menu of either chip of a Today split, shown or not, and of a pinned tab's chip in a Today split, each closed its page. With the author's agreement, nothing more is traced; the item goes with D8, and Close Split View, on `CloseSplit`, is covered by 5.6's runtime test.
- [x] 5.2 Add `-duplicateSplitOfTab:` and `-duplicatePinnedSplit:` to `native/ClairHost.h`, the bridge and `ClairSplits` (D9), before the engine build of 1.6; verify with the runtime test of 5.6
- [x] 5.3 Give a Today split's row its button by selection and every split row its middle-click (D7); verify with `SplitRowListTests` cases for a selected and an unselected Today split, a layout test of the row with the button at the 164 pt sidebar, and `tests/probe/compare.sh --states split-shown,split-hover,hover-split,hover-splitClose,pinSplit-shown,pinSplit-hover,hover-pinSplit`
- [x] 5.4 Add `PinsLogic.splitMenu` and `SplitMenus.items`, use them for Today, pinned, named and favorited splits, and remove `inSplit` from the tab menus (D8); verify with `PinsLogicTests` cases for each kind of split, open and closed, with one Space and two, and in an incognito window
- [x] 5.5 Add the new strings to `Localizable.xcstrings` with translators' comments, and mirror D9 in `FakeBrowser`; verify `scripts/check-localization.sh` passes and a `FakeSplitTests` case duplicates a Today split and a closed pinned split
- [x] 5.6 Add `SplitViewTests` runtime tests: Close Split View and a middle-click on a Today and a pinned split, Duplicate on both, Rename… from either chip, a page's Copy Link and Mute, and the favorited split's tile menu; verify with `tests/runtime/run.sh` for `-only-testing:ClairRuntimeTests/SplitViewTests` — Passed in quality run 50456359574 on hosted runners. The middle-click is `testAMiddleClickClosesASplit`, which hosted runners skip, since they can't post mouse events; `TabListCellTests` covers the row's middle-click.
- [x] 5.7 Capture the four hover states with the probe (selected and unselected, Today and pinned) and compare them with the Arc captures in `arc-reference/` (and `add-split-view`'s `today-split-hover.jpg`); verify the buttons match and put the captures' report in the pull request

## Workflow follow-up

- Update pull request #477's title and description for this change, archive the change to `openspec/changes/archive/`, rebase, and queue it once its engine is published.
