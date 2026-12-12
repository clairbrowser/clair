# Tasks

One pull request, on a branch such as `feat/new-tab-page-shortcuts`. Group 1 goes first and its engine is built before group 2 is pushed: every push that changes the engine key restarts the patch check until that key's engine is published.

## 1. Engine: the empty page

- [x] 1.1 Add `engine/patches/clair/empty-new-tab-page.patch` (design D1), with a header saying what it removes and why, and list it in `engine/patches/series` after `clair/restore-google-search.patch`. Verify that the pull request's patch check passes.
- [x] 1.2 Push, start the branch's engine build (`gh workflow run engine.yml -f ref=<branch>`) and fix what its log shows. Verify that `chromium-engine-<key>` is published in `clairbrowser/engine` and the pull request's engine check passes.
- [x] 1.3 Add the runtime class `NewTabPageTests` with a test that visits a page of the page server several times, opens a new window, and finds no link or tile for that page in the new tab page's web content, and that the tab's title is still "New Tab". Verify that it passes in the quality checks.

## 2. ClairUI: the logo and the shortcuts

- [x] 2.1 Add `resources/icon/logo-mono.svg` to `ClairUI`'s resources in `native/ClairUI.xcodeproj` and load it as a template image from ClairUI's bundle (D8). Verify with a unit test in CI that the image loads, is a template and is square; if it doesn't load on the runner, bundle a PDF rendered by a script in `scripts/assets/` instead, with its test, and say so under D8 as "As built".
- [x] 2.2 Add the layout function (D4): from a page's size to what fits and each piece's frame. Verify with unit tests in CI: the whole block at 328 by 266 and above, the logo alone below that down to 120 by 120, nothing below, the block centred, and every frame in whole points.
- [x] 2.3 Add the function that decides when the view shows (D3). Verify with unit tests in CI: a regular window on a new tab page shows it; an incognito window, a guest window, a visited page, a still and a crashed new tab page don't.
- [x] 2.4 Write `NewTabPageView` (D2, D4, D5, D7): the logo, the four rows and their key caps, opaque, taking no events, with the accessibility group, its rows and the hidden logo. Verify with unit tests in CI: `hitTest` returns `nil` everywhere in it, the four rows' labels and values in order, no element for the logo, and the pieces shown at a size for the whole block, the logo alone and nothing.
- [x] 2.5 Add the strings (D6) with their comments, use `MainMenuTitles.focusLocationTitle` for the first row, and sync the catalog. Verify that `scripts/check-localization.sh` passes and that `Localizable.xcstrings` gained five keys.
- [x] 2.6 Give `PageCardView` the view, stacked above the page's view and below the infobars and the crashed-page view, with the page's frame, and have `BrowserWindowController` set it for each card from 2.3. Verify with unit tests in CI: the view's place in the stack and its frame with and without an infobar and docked DevTools; each card of a split following its own tab; the view going when its tab's address changes and coming back on `chrome://newtab/`.
- [x] 2.7 Add to `NewTabPageTests`: a new window shows the element `new-tab-page` with four rows, also while the command bar is open; choosing a page removes it and going back returns it; View › Add Split View shows it in the trailing pane only; an incognito window doesn't show it. Verify that they pass in the quality checks, and compare the three runtime jobs' durations.
- [ ] 2.8 Check by hand with the probe (`tests/probe/launch-clair.sh`), in Light and Dark Mode: the page at 1,400 points and in a pane dragged to about 250 points and beside docked DevTools dragged as far as it goes (a split pane stays at least 210 points wide, a page beside DevTools 150), the command bar empty and with five suggestions over it, DevTools docked, a click on the logo in a split's other pane, the keyboard after Esc, VoiceOver's reading of the rows, and whether anything flashes when a page is chosen. Verify that the pull request lists each check and its result, and that D4 carries the final sizes and colours as "As built". Left open: done in #366 except VoiceOver's reading by ear, which needs the owner; the unit and runtime tests check the rows' labels and values and that the logo has no element.

## 3. Release notes

- [x] 3.1 Add a Changie fragment of kind New saying that a new tab page shows Clair's logo and keyboard shortcuts in place of most-visited sites. Verify that the merge gate's Changie check passes.

## Workflow follow-up

- After the pull request merges, one docs-only pull request ticks the remaining tasks, syncs the delta specs (`new-tab-page`, `search-engine`) and archives the change.
- Delete the hand check's screenshots and recordings once the change is archived.
