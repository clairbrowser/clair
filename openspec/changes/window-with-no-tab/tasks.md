# Tasks

## 1. The no-tab state in the engine

- [ ] 1.1 Make the placeholder a page that never loads (`kNoRendererProcess`, initially hidden, no navigation) in the code `BeginStill()` uses, shared with a new `ShowNoTab(bool command_bar)`; verify by building the engine (`engine.yml` on the branch) and, in a runtime test, that a window showing a still has no renderer for its placeholder
- [ ] 1.2 Add `ShowNoTab()` and `shows_no_tab()` to `ClairBrowserWindow`, and return `ClairTabIDNone` from `-[ClairBrowser activeTabID]` while the placeholder is active, updating the comment in `native/ClairHost.h`; verify with a runtime test that a window put in the state reports no active tab and no highlighted row
- [ ] 1.3 Mark the first page Chromium adds to a regular native window's empty strip as the placeholder in `clair::NewTabIndex` (new tab URL, no session tags, no pin), and swap it for the never-loaded page once the window has its Space; verify with the `spaces` scenarios "New window" and "Other windows" as runtime tests in `SpacesTests`
- [ ] 1.4 List a placeholder that starts a navigation while the window shows no tab at the top of the shown Space; verify with a runtime test that loads a URL into the active tab of a window with no tab through the test hook and finds one listed tab
- [ ] 1.5 Update `docs/native-window.md`: the hidden page under "Every page is a tab in a real `Browser`", and the tab with no URL under "What extensions see, and the user doesn't"

## 2. Every flow enters the state

- [ ] 2.1 Replace `OpenNewTabPage()` in `ShowSpace`, `ShowSpaceOnNewTab`, `OpenInShownSpace` and `ShowRestoredSpace` with `ShowNoTab()`; verify with the `spaces` scenarios "Empty Space", "Switching to another empty Space while the command bar shows" and "Creating a Space", and the `profiles` scenario "Creating a Space on another profile"
- [ ] 2.2 Replace the three close paths (`KeepEmptiedSpace`, the close by a page or an extension, `BeforeUnloadFired`) with `ShowNoTab()` and delete `IsEmptiedSpacePage` and `KeepEmptiedSpace`; verify with every scenario of "Tab chosen after a close", "The next tab among pinned tabs and favorites" and "A tab closed by its page or an extension" in `TabCloseTests`, and "What Clear keeps" in `PinsTests`
- [ ] 2.3 Make `StillTabClosed()` drop the still and stay on the placeholder; verify with "The still's tab closes" in `SharedTabsTests` and the `profiles` scenario "A window showing a still"
- [ ] 2.4 Replace `launch_page_`, `NoteLaunchPage` and `CloseLaunchPage` with the launch's no-tab flag, keeping `ShowTabRestoredAfterLaunch`'s test; verify with every scenario of "Windows restored at launch", "A launch that opens a page", "New tab pages aren't restored" and "Reopening with no window open" in `RestoreTests`
- [ ] 2.5 Delete `OpenNewTabPage()` and what only it used, and verify nothing in `engine/overlay` adds a new tab page but `ClairSplits::MakeWithNewTab` (`grep -rn "kChromeUINewTabURL\|AddTabAt" engine/overlay`)

## 3. A Space switch takes a tab shown elsewhere

- [ ] 3.1 Add the last step to `TabToShowIn()` (the most recently active row another window shows), leaving `TabToShowAtLaunch()` and new windows without it; verify with the `spaces` scenarios "Every tab is showing elsewhere", "Several tabs showing elsewhere" and "New window" in `SharedTabsTests`

## 4. Commands in a window with no tab

- [ ] 4.1 In `clair_native_window.mm`, close the window on `IDC_CLOSE_TAB`, and refuse and disable the listed tab and page commands while the window shows no tab, checking the list against the tab-state commands in Chromium's `browser_command_controller.cc`; verify with every scenario of "Commands in a window with no tab" as runtime tests, one of which presses each refused shortcut and finds no tab, no find bar and no DevTools
- [ ] 4.2 Disable the commands that split the shown tab; verify with the `split-view` scenario "No tab" in `SplitViewTests`

## 5. ClairUI

- [ ] 5.1 Add `showsNoTab` to `BrowserWindowModel` and have `NewTabPageVisibility` show the logo and shortcuts for it; verify with unit tests in `NewTabPageViewTests` and an observation test that the card gains and loses the view as the model changes, and `expectSoundLayout` at the smallest and largest window sizes
- [ ] 5.2 Open the command bar in new-tab mode whenever the window shows no tab, in `showCommandBar(mode:)`, and remove `offerCommandBarIfNew()`; verify with the `command-bar` scenarios "With no tab", "New window" and "Esc in a new window", and a unit test of the mode chosen
- [ ] 5.3 Show the URL field's placeholder and neither of its buttons, and disable the navigation buttons, with no tab; verify with the `sidebar` scenarios "No tab" as unit tests, then `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh --states` for the new state
- [ ] 5.4 Validate `ClairUI`'s own tab commands (pin, rename, copy URL, split) against the missing active tab; verify with unit tests of each menu's items with no tab
- [ ] 5.5 Check the toolbar (`page-toolbar`) with no tab against the sidebar's URL field, and add a requirement to this change only if it behaves differently; verify by reading the probe's screenshot of the state with the toolbar shown
- [ ] 5.6 Run `scripts/check-localization.sh` after syncing the string catalog, and verify it passes with no new string, since the state reuses the new tab page's text

## 6. The rest of the change

- [ ] 6.1 Remove "A window always shows a tab" from `docs/product.md`, and verify no other document says a window always shows a tab (`grep -rn "always shows a tab" docs`)
- [ ] 6.2 Add a Changie fragment (`changie new`) saying a new window and an empty Space no longer add a "New Tab", and that switching to a Space takes a tab another window shows
- [ ] 6.3 Run the runtime suites this change touches locally, under the UI lock, once the branch's engine is published (`SpacesTests`, `SharedTabsTests`, `TabCloseTests`, `RestoreTests`, `NewTabPageTests`, `PinsTests`, `ProfilesTests`, `SplitViewTests`, `NativeWindowTests`), and verify each passes
- [ ] 6.4 Sync the delta specs into `openspec/specs/` and verify `openspec validate --specs` passes

## Workflow follow-up

- Delete `openspec/changes/window-with-no-tab/` once its specs are synced, in the same pull request, as `docs/CONTRIBUTING.md` asks.
