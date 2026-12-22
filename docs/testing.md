# Testing

Which tests Clair keeps, where each belongs, and how they're looked after. `CLAUDE.md` has the rules in short ("Unit tests in ClairUI", "Runtime tests", "Maintaining tests"); this page has the reasons, the examples they come from and the costs. [Building](building.md#quality-checks) describes how the suites run.

## What the tests cost

Every merge that changes the native layer waits for the unit tests, in its merge group; a pull request's own pushes run none of them, so run the suites you changed locally before queueing. The runtime suite runs every night on `main` and before a release, so its time is paid once a day, but a test that fails there fails for everyone who merged that day. Counts and times are from 21 December 2026; measure again before relying on them.

| Layer | Where | Tests | Time on a hosted Mac | What one more costs |
| --- | --- | --- | --- | --- |
| Logic unit test | `native/ClairUITests`, a suite that opens no window | about 1,270 | 2.5 minutes together | about 0.1 s |
| Window unit test | `native/ClairUITests`, the `@Suite(.serialized)` suites that open a window or run the run loop | about 200 | 8.5 minutes together | about 2.5 s |
| Script test | `*.test.sh` beside its script | one file a script | seconds | seconds |
| Runtime test | `tests/runtime/ClairRuntimeTests`, XCUITest against the packaged app | 168 | 71 minutes, over three jobs | 26 s on average, 6 s before its first step |

The unit tests grew from 444 to 1,478 in five weeks, and the runtime suite from 103 to 168. While the suite ran in the merge queue, 12 of its last 18 failures there were in the runtime suite, each costing about 50 minutes; that is why it now runs nightly.

A runtime test's cheapest part is the launch: the tests that do almost nothing else take 6 to 7 s (`NativeWindowStructureTests.testBrowserWindowLayoutWithoutTheToolbar`, `EngineTextTests.testTheEnginesTextComesFromTheCatalog`). A second profile and its Space add about 10 s (`ProfilesTests.startWithWorkProfile`), and a relaunch 8 to 12 s.

## Which layer a test belongs to

A behavior is tested once, at the cheapest layer that can show it's broken. The other layers rely on that test and don't repeat it.

| What decides the behavior | Layer | How |
| --- | --- | --- |
| Swift in `ClairUI` that needs no view: a list's order, a filter, a menu's items, what a control is left out at a width, a schedule | Logic unit test | Call the function, or drive the controller against `FakeHost` and `FakeBrowser` (`FolderPopoverListTests`, `TabSelectionLogicTests`, `IdleInstallScheduleTests`) |
| A view of `ClairUI`: its layout, what it reads from the model, its keyboard and pointer handling | Window unit test | One `expectSoundLayout` test and one observation test for the view; another only for an edge case the logic can't show |
| How a view looks: a place checked against Arc, a colour, an opacity, an animation | No permanent test | `tests/probe/compare.sh` and `resize-walk.sh` when the change is made; the layout test keeps it sound afterwards |
| C++ in `engine/overlay` that includes no Chromium header | Script test | Compile it alone with the system's clang, as `scripts/engine/order-key.test.sh` does for `clair_order_key.mm` |
| A shell script | Script test | Its `*.test.sh` |
| The engine: Chromium's own behavior, or `engine/overlay` code that needs Chromium | Runtime test | |
| What is written to disk and read by another launch or another version: Local State, preferences, the session, a profile's folder | Runtime test | Quit, read or edit the file, start again (`FoldersTests.testFolderRecords`) |
| The data folder and the keychain item, the first run, a reset | Runtime test | `AppTests.testUsesClairsDataDirectoryAndKeychainItem`, `DataResetTests` |
| The package: Sparkle, the update and its relaunch, the app's icon and Info.plist | Runtime test | `UpdateMenuTests`, `IdleInstallTests` |
| Another process: an extension, a page's script, a link from another app, the Dock | Runtime test | `LinkRulesTests`, `ExtensionActionTests` |
| The keyboard or the pointer crossing between `ClairUI` and a page | Runtime test | `FindTests`, the rename step of `PinsTests.testPinLifecycle` |

Most of the runtime suite's time is there because the decision is made in the engine, where only a launch can reach it: the tab shown after a close, the session, idle tabs. Where a design leaves a choice, a decision made in `ClairUI`, or in plain C++ a script test can compile, is checked in seconds.

When a behavior crosses layers, the runtime test walks one path through the seam, and the unit tests walk the branches. `UpdateTests.anIdleInstallWaitsForEveryBlocker` shows that any blocker stops the install and `IdleInstallScheduleTests` when it's tried again; `IdleInstallTests.testIdleInstallWaitsForEveryBlocker` then only has to show that the engine reports each blocker, not hold each for three idle periods.

## What makes the suites grow

Each pattern below was found in the suites as they stood on 21 December 2026 (unit tests as of `26f79f0`).

### A runtime test repeats what a unit test pins

`NestedFoldersTests.testAClosedFoldersPopover` checks that the popover lists a folder's tabs flat, in the sidebar's order, and that typing filters them. `FolderPopoverListTests.nestedFoldersAreListedFlat` and `searching` pin both, in milliseconds. What needs the app there is the pointer resting on the row and the keyboard going back to the page.

`NewTabPageTests.testANewWindowShowsTheShortcuts` compared the rows' labels and keys with the test's own copy of them, three times, though `NewTabPageViewTests.theFourRowsInOrder` pins both. `ProfilesTests.testWarnBeforeQuitting` checked the quit dialog's sentence and that its buttons exist, which `ClairDialogTests.quitDialogIsWordedAndLaidOutAsDias` pins, before the part that needs the app: that Always quit is remembered by the next launch. Both now leave those checks to the unit tests.

### Several runtime tests launch the same app

A test class's functions often start alike and check one thing each, so each pays the launch and the setup again. These were found, and merged since:

- `NewTabPageTests`: four tests started with `startWithPage()` and took 47 s; three of them checked the view in a new window, and are now `testANewWindowShowsItAndAnIncognitoWindowDoesnt`.
- `ProfilesTests`: 13 of 15 tests called `startWithWorkProfile()`, about 16 s each time. Two loaded the same extension into the same two profiles, and are now `testAnExtensionAndAHiddenProfilesWindow`. It's 10 of 12 now.
- `OnboardingTests`: two tests shared their first seven steps, a first run and an Arc import, and are now `testAnImportsTodayTabsOpenInTheFirstWindowAndSurviveAClose`.
- `TabCloseTests`: all six tests called `startInHome()`. Two became steps of `testATabClosedByItsPageAndOneThatStays`.

A shared launch isn't always enough. `FullscreenTests.testHiddenCursorNoticeEndsWithEscape` and `testPointerLockInPageFullscreenShowsTheFullscreenNotice` both open `pointer-lock.html` and lock the pointer, but each ends its lock with Esc, and Chromium refuses a new lock for 1.25 s after that: merged, the second would need a fixed sleep. They stay apart.

The long scenarios show the other way works: `PinsTests.testPinLifecycle` walks a pin's whole life, from pinning to Restore Last Closed Tab, on one launch in 33 s.

### Fixed sleeps

The suite's own `Task.sleep` calls added up to at least 330 s of its 71 minutes, and helpers that sleep are called many times. About 300 s of fixed waiting has gone since, as each entry says.

- **Before a quit.** `// Let session restore write the tabs.` and a 3 s sleep came before most quits and before the last window's close: most of `RestoreTests`' 33 sleeps were this one, and `FoldersTests`' `relaunch()` helper slept 3 s before each quit. They waited for nothing: Chromium's session service does save 2.5 s after a change, but a quit ends each profile's session service first, which saves what's pending, and commits the preferences (`Browser.quit()`'s comment has the calls). Those sleeps are gone. What a test waits for before a quit is its own last step, when XCUITest sent it: the key or click may reach Clair after the quit does.
- **To show nothing happens.** `ProfilesTests.testAnExtensionAndAHiddenProfilesWindow` slept 2 s after each of six `chrome.windows.update` calls, though each call's promise had resolved and the engine refuses at once; it checks after each call now, and after the next step. `IdleInstallTests` held each of four blockers for three idle periods, 60 s; it now waits for the line Clair logs when an idle install is held back by that blocker alone, which says more in a third of the time.
- **A clock that's too slow.** `TabAutoCloseTests.testIdleTimeAcrossARelaunch` sleeps about 45 of its 65 s, because the test clock's smallest unit is a second and a relaunch has to fit well inside the setting: a hosted runner's relaunch and checks take 15 to 20 of the setting's 24 s already. Its sleeps count from when the tab went idle, so the test's own steps are part of them.
- **In unit tests.** `KeyboardAfterRenameTests.settle(for:)` sleeps 0.1 s on each call, `DownloadFlightTests.theCatchLeavesTheButtonInPlace` 0.6 s, and `FindBarTests` 50 ms four times to show nothing searched. `OverlayViewsTests` and `PeekTests` show the other way: the wait is a closure the test replaces (`state.wait`, `confirm.wait`), so no time passes.

### The real network

`CertificateDataTests.testFetchesPKIMetadataOnAFreshDataFolder` took 63 s: it waited out the component updater's first check, a minute after launch, and then downloads from Google, the one request the suite still sends to the real network. Chromium's `--component-updater=initial-delay=10` makes the wait ten seconds.

`SearchTests.testSuggestionsFromGoogle` needed Google to answer with suggestions, and failed a merge group when it didn't. Its successor, `testTheSearchEnginesSuggestionsAreListedAndSearched`, gets them from `tests/runtime/server.py`: `run.sh` makes a certificate for `www.google.com` for the run, and the test starts Clair with `--host-resolver-rules` and `--ignore-certificate-errors-spki-list`, so the suggest request Clair builds for Google reaches the server over HTTPS, and the test reads what it sent (`/paths`). Use the same two switches for any other host a test must hear from. `SearchTests.testSearchingOpensGoogle` reads the request the tab is about to send and needs no answer.

### Tests that never run

`FoldersTests.testDraggingIntoAndOutOfFolders`, `NestedFoldersTests.testDraggingNestedFolders` and `SplitViewTests.testAMiddleClickClosesASplit` threw `XCTSkip` wherever the runner may not post mouse events, which is every hosted runner. They and their helpers were kept up to date and checked nothing in CI, so they were deleted: the unit tests cover the drops (`FolderRowsTests`, through `PinsLogic.listDrop`) and the row's middle-click (`TabListCellTests`). One step is left that only runs where the runner may post events: `SplitViewTests.testASplitComesBack` drags the divider there, and goes on without the drag elsewhere.

### A unit test goes through a window for a decision

`FolderPopoverViewTests.aSplitsPagesHaveItsButton` opens a window to click a row's button and find `closeSplit` called. `FolderPopoverListTests.aSplitsPagesHaveARowEach` already pins that the row's action is `.closeSplit`, without a window. The window test's own part is that the button is wired to the row's action, which one test shows for every kind of row.

### A unit test checks how a view looks

`SidebarFooterTests.aWholeStripsItemsLook` and `aCompactStripsItemsLook` compare layers' opacities and dot sizes with the view's own constants (`views[0].look.dotInk == Item.currentDotOpacity`). `MediaPlayerViewTests.theListEndsEightPointsAboveTheBanner` lays a window out four times for one spacing. What's a decision in them, such as which item is the wide one, has its own test.

### Arguments that take the same branch

`MediaPlayerViewTests.theSidebarLaysOutSoundlyWithCards` takes six pairs of a card count and a banner, each at rest and fanned, at two widths: 24 layout passes, where the rule asks for the smallest and the largest. `MediaPlayerViewTests.oneLineShowsWhileTheListOverflows` runs `.waiting` and `.complete` for a line that only depends on whether a banner shows. `SidebarFooterTests.nineSpacesFitBetweenTheButtons` and `SidebarPaneTests.theWindowLaysOutSoundlyFromItsSmallestSize` are parameterized over one value.

### "A spec scenario" as a reason

`CLAUDE.md` asked for a test for each spec scenario no other test covers. The specs have scenarios for where a control sits and what a title reads, so each got a test, often at both layers: the sidebar spec's "The keyboard after a rename" has the ten tests of `KeyboardAfterRenameTests` and a runtime test. A scenario needs a test at one layer, and a scenario about looks needs none.

## Runtime tests

### What a new one must justify

Say in the test's comment which row of the table above makes it a runtime test. Without one, it's a unit test. A regression test names the bug and why a unit test couldn't have caught it.

Don't write one for:

- what a unit test pins: a title, a menu's items and their order, a list's order or its filter, a dialog's wording;
- how something looks;
- each branch of a decision: one path through the seam, and the branches in unit tests;
- a variant of an existing test's path: add its step there;
- a behavior that can't run on a hosted runner. A test that always skips is deleted, or rewritten so it runs (`SplitViewTests.testDroppingATabOnATabsRow` drags with XCUITest's own drag for that reason).

The build-pipeline spec lists what the suite covers at least ("Runtime suite contents", "Native window coverage"). Those stay, whatever else is merged or removed.

### Extend a launch before adding one

Before adding a test function, look for one in the class that starts the same way: the same arguments, preferences, profiles and pages. Add the new steps to it, and say in its comment what it now covers. A new function needs a launch the others can't share: other arguments or preferences, a first run, or a state the earlier steps would spoil.

A scenario still has to fail clearly. Keep it under about 60 s (the allowance is 120 s, and `LinkRulesTests.testLinksFromOtherApps` already takes 96), give each step's assertion a message that says which step it was, and use `require()` for a step the later ones depend on.

### What makes one cheap

- **Wait on a condition.** `Harness.wait(for:until:)`, `waitForTabs`, `waitForSpace`, `waitForExistence`. A new `Task.sleep` needs a comment saying what can't be waited for. Where the harness has nothing to wait on, add it to the harness once rather than sleeping in each test.
- **Showing that nothing happens.** Don't sleep after each case. Do the cases, then one step the app must finish after them, and check once.
- **Clocks.** Shorten them through the test's environment (`CLAIR_TEST_AUTO_CLOSE_HOUR_SECONDS`, `CLAIR_TEST_UPDATE_IDLE_SECONDS`, Chromium's own switches), and wait the shortest time that still shows the behavior.
- **No real network.** Pages come from `tests/runtime/pages` through `server.py`. A request that must go elsewhere is read as it's sent, not answered, or sent to `server.py` in that host's name, as `SearchTests` does.
- **Relaunches.** Each costs 8 to 12 s. Check everything a relaunch can show after the one relaunch.
- **Setup.** Write state to the data folder before the launch where the test isn't about making it (`NestedFoldersTests.start(with:)` writes its folders' records), rather than clicking through the UI to build it.

### A retried pass is a failure

`tests/runtime/run.sh` retries a failed test once, so a test that fails half the time passes most runs and fails a night now and then. A test that failed and then passed has a bug, in the test or in Clair. Find them in a job's log:

```sh
gh run view --job <id> --log | grep -E "Test Case .* failed \("
```

Fix the wait or the race, or delete the test. Don't raise a timeout to get past it, and don't leave it for the retry.

## Unit tests

`CLAUDE.md`'s "Unit tests in ClairUI" has the rules. What the patterns above add to them:

- **Test the decision, not the view.** Put the decision in a function or a type that needs no view, and test that. The window suites are 14% of the tests and 77% of the time.
- **Looks have no test.** A colour, an opacity, a spacing or a curve is checked with the probe when it changes. A test that compares a view with its own constants passes whatever the constants are.
- **One layer.** A scenario the runtime suite has to walk, such as the keyboard reaching the page, doesn't also need every variant through a window.
- **Showing that nothing happens** takes no time when the wait is a closure the test replaces.

## Maintaining tests

Each time a change adds or changes a test:

1. **Read the suite or the class it lands in**, all of it, before writing the test.
2. **Merge or remove what the new test supersedes**, in the same pull request: a test whose path the new one walks, a variant that now takes the same branch, a runtime test whose decision moved into `ClairUI`. Delete a removed test with the helpers only it used.
3. **Say what it cost.** For a runtime class, give in the pull request the class's time in the latest run on `main`, and the launches and relaunches the change adds and removes (6 s a launch, 8 to 12 s a relaunch). Don't start a quality run only to time it: that takes three hosted Macs for half an hour. The next nightly run after the merge has the real time; read the class there, and follow up if it grew by more than the pull request predicted. Each job's log has a line for each class and each test:

   ```sh
   gh run view --job <id> --log | grep -E "Test Case .* (passed|failed) \(|Executed [0-9]+ tests"
   ```

   For unit tests, give the number of tests added and removed in suites that open a window. A pull request that adds runtime time also says what it merged or removed to make room, or why nothing could go.
4. **Fix or delete a test that passed on its retry**, whoever's change it was.

Moving classes between the three runtime jobs (`.github/scripts/quality/runtime-test-group.sh`) evens them out without making any of them shorter. Do it last: once the longest job's classes have nothing left to merge, move or remove.
