# Tasks

## 1. The session: prove the risky part first

- [x] 1.1 Add `clair_blank` to `BrowserWindowCreateParams` and its clone, and `clair::IsBlankBrowser()`, in a new `engine/patches/clair/blank-window.patch` listed in `engine/patches/series`; verify that the patch applies with the patch check in `docs/building.md`
- [x] 1.2 Patch `session_service.cc` so a blank browser starts no restore, commits no pending close, doesn't count as open, and always closes for good (design, decision 3); verify with 1.6
- [x] 1.3 Write the window mark when a blank window opens and in the session file's rebuild, and turn it back into the creation parameter in `session_restore.cc` and `browser_live_tab_context.cc`; verify with 1.6
- [x] 1.4 Drop marked windows in `DropTabsNotRestored()` unless it's the profile's first restore since launch and every window is being restored; verify with 1.6
- [x] 1.5 Keep each profile that has kept tabs loaded from the last regular window's committed close until its restore; verify that it unloads after the restored window closes with no tab to keep, and stays loaded when that window closes with tabs to keep
- [x] 1.6 Add `openBlankWindow` to `ClairHost.h` and the engine with the least that opens one, build the engine (`gh workflow run engine.yml -f ref=<branch>`), and verify by hand with a throwaway profile: the three scenarios of "The last regular window's tabs with a blank window open", and the setting on, off and after a restart in "Blank windows after a relaunch"
- [x] 1.7 With a blank window open and a last window's close pending, delete the history of a kept page and check whether the session file still holds its address; if it does, rebuild the file around the pending windows, and record the outcome in `design.md`

## 2. The engine: a window outside every Space

- [x] 2.1 Give a blank window its own Space ID and add `ClairBrowserWindow::ShowsSpaces()` and `ClairSpaceTabs::IsUserSpace()`; verify that a new blank window lists no tab
- [x] 2.2 Go through every `is_regular()` in the overlay and move each to the window's check, the list's check or neither; verify that a search finds no window-level use left, and list the ones kept in the pull request
- [x] 2.3 Make `Insert()` place a tab by the window it lands in, so restored, moved, linked and extension-opened tabs join the blank window's list; verify with 5.1
- [x] 2.4 Make a blank window's group not regular, and check `CloseByUser()`, `ArrangeRestoredWindows()`, `SpaceForNewWindow()` and `SetLastSpace()` against it; verify that Cmd+N from a blank window shows the Space last shown
- [x] 2.5 Skip blank windows in automatic closing; verify with the runtime suite's short clock that an idle tab in one stays
- [x] 2.6 Skip blank browsers in `FindTabbedBrowser()`, and check each caller of `GetLastActiveBrowser()` in `app_controller_mac.mm` and the startup code; verify the two scenarios of "Pages opened from outside"
- [x] 2.7 With no regular window open, make Restore Last Closed Tab bring back whichever closed last, from the menu bar and from a blank window (design, decision 4); verify every scenario of "Restoring with no regular window open"
- [x] 2.8 Make `ShowTab()` bring the holding window forward when either window is blank; verify both scenarios of "Switching to a tab across blank windows"

## 3. The contract and moving tabs

- [x] 3.1 Add `blank`, `moveAllTabsToSpace:` and `kClairBlankWindowItemTag` to `ClairHost.h` with their comments, and correct the comments that describe incognito and guest windows' own Space; verify that `ClairUI` and the engine build
- [x] 3.2 Implement `openBlankWindow`'s choice of profile, and the shortcut before the page with its repeats dropped; verify the scenarios of "Opening a blank window" and "A blank window's profile"
- [x] 3.3 Implement `moveAllTabsToSpace:` (design, decision 8); verify every scenario of "Moving every tab"
- [x] 3.4 Build the engine for the finished contract and patches; verify that the engine check passes on the branch

## 4. ClairUI

- [x] 4.1 Add the blank state to `BrowserWindowModel` and derive `showsSpaces`, `showsPins` and `listsOwnTabsOnly` from it, and give `MediaPlayerState` the same; update `FakeBrowser` and `FakeHost`; verify with unit tests that a blank window lists only its own tabs, has no pins and shows only its own media cards
- [x] 4.2 Add File › Blank Window after New Window, with its shortcut, and hand it to `OnboardingMenuGuard`; verify with unit tests of its place, its action and its being held during onboarding
- [x] 4.3 Build `BlankWindowHeaderView` with "This Window" and "Move to…", its menu of Spaces and its VoiceOver action; verify with one layout test at the smallest and largest sizes, one observation test, and a test of the menu's contents with one Space and with several
- [x] 4.4 Check the views that read `profileKind` (the header's height, the badge, the new tab page's logo, the tab row's icon) and keep a blank window's as a regular one's; verify with the existing suites for those views
- [x] 4.5 Sync the string catalog; verify with `scripts/check-localization.sh`
- [ ] 4.6 Add a blank window to the probe's states; verify with `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh`, in Light and Dark Mode

## 5. Runtime tests and documentation

- [x] 5.1 Add runtime tests that need the engine, extending existing launches where one fits: tabs stay out of every Space, moving to a Space without a reload, the last regular window's tabs, and relaunching with the setting on and off; verify that each passes locally with `tests/runtime/run.sh test -only-testing:…`
- [x] 5.2 Extend the runtime test that relaunches as an update does, or add one, so a blank window comes back with the setting off; verify that it passes locally
- [x] 5.3 Document in `docs/native-window.md` how a blank window differs from a regular one, and in "Closing the last window" why it doesn't count as open and why the profile stays loaded; verify that its links resolve
- [x] 5.4 Add to `docs/product.md` what Clair decided: the restore rule, Restore Last Closed Tab bringing the window back, and Clear only in the menu; verify that no other line there contradicts it
- [x] 5.5 Add the Changie fragment (`changie new`); verify that it names File › Blank Window and its shortcut

## Workflow follow-up

- Sync the delta specs into `openspec/specs/`, then delete this change's folder, in the same pull request.
