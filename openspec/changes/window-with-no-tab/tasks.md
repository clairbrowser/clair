# Tasks

## 1. The no-tab state in the engine

- [x] 1.1 Share the code `BeginStill()` uses to make and activate the placeholder with a new `ShowNoTab(bool command_bar)`, reusing a placeholder whose close is still pending; verify with the `spaces` scenarios "Opening a page", "Dismissing the command bar" and "Selecting a tab" as runtime tests in `SpacesTests`
- [x] 1.2 Close placeholders by their mark: when a tab that isn't one becomes active, close every marked tab in the strip that isn't active, where `EndStill()` closes the one `placeholder_` names; verify by reading each path that makes a placeholder (`BeginStill`, `ShowNoTab`, the first-page rule, the extension guard) against it, and that `SharedTabsTests` still pass
- [x] 1.3 Add `shows_no_tab()` to `ClairBrowserWindow`, and return `ClairTabIDNone` from `-[ClairBrowser activeTabID]` while the placeholder is active, updating the comment in `native/ClairHost.h`; verify with a runtime test that a window put in the state reports no active tab and no highlighted row
- [x] 1.4 Mark the first page Chromium adds to a native window's empty strip as the placeholder in `clair::NewTabIndex` (new tab URL, no session tags, no pin), which is the window's placeholder from then on; verify with the `spaces` scenarios "New window" and "Other windows" as runtime tests in `SpacesTests`
- [x] 1.5 List a placeholder that starts a navigation while the window shows no tab at the top of the shown Space; verify with a runtime test in which a test extension calls `chrome.tabs.update` with a URL on the active tab of a window with no tab, and the Space lists one tab
- [x] 1.6 Make a new placeholder active in `clair::WillCloseContents` when an extension closes the window's own; verify with a runtime test in which a test extension removes the active tab of a blank window and of a window on a still, and each window stays open as it was
- [x] 1.7 Update `docs/native-window.md`: the hidden page under "Every page is a tab in a real `Browser`", and the placeholder's "New Tab" under "What extensions see, and the user doesn't"

## 2. Every flow enters the state

- [x] 2.1 Replace `OpenNewTabPage()` in `ShowSpace`, `ShowSpaceOnNewTab`, `OpenInShownSpace` and `ShowRestoredSpace` with `ShowNoTab()`; verify with the `spaces` scenarios "Empty Space", "Switching to another empty Space while the command bar shows" and "Creating a Space", and the `profiles` scenario "Creating a Space on another profile"
- [x] 2.2 Replace the three close paths (`KeepEmptiedSpace`, the close by a page or an extension, `BeforeUnloadFired`) with `ShowNoTab()` and delete `IsEmptiedSpacePage` and `KeepEmptiedSpace`; verify with every scenario of "Tab chosen after a close", "The next tab among pinned tabs and favorites" and "A tab closed by its page or an extension" in `TabCloseTests`, and "What Clear keeps" in `PinsTests`
- [x] 2.3 Make `StillTabClosed()` drop the still and stay on the placeholder; verify with "The still's tab closes" in `SharedTabsTests` and the `profiles` scenario "A window showing a still"
- [x] 2.4 Replace `launch_page_`, `NoteLaunchPage` and `CloseLaunchPage` with the launch's no-tab flag, keeping `ShowTabRestoredAfterLaunch`'s test; verify with every scenario of "Windows restored at launch", "A launch that opens a page", "New tab pages aren't restored" and "Reopening with no window open" in `RestoreTests`
- [x] 2.5 Delete `OpenNewTabPage()` and what only it used, and verify nothing in `engine/overlay` adds a new tab page but `ClairSplits::MakeWithNewTab` (`grep -rn "kChromeUINewTabURL\|AddTabAt" engine/overlay`)

## 3. A Space switch shows the window's own tab, or none

- [x] 3.1 Make `TabToShowIn()` return only the window's own last tab of the Space, whoever shows it, and have `ShowSpace()` enter no tab otherwise, with the command bar only when the Space lists no row; verify with the `spaces` scenarios "Empty Space", "Coming back to a Space", "A new window switching Spaces" and "A new window coming back to a Space", and both command bar scenarios of "Switching Spaces"
- [x] 3.2 Give the group a flag for a window opened at launch or by reopening the last window, and let `TabToShowIn()` fall back to the Space's most recently active row for it; verify with the `spaces` scenarios "The Space's tabs are elsewhere", "Every tab is showing elsewhere" and "The most recent tab is showing elsewhere" in `SharedTabsTests`, and that `RestoreTests` still pass

## 4. Incognito and guest windows

- [x] 4.1 Drop the `is_regular()` tests from the no-tab paths, so a new incognito or guest window opens with no tab and its last tab closing leaves it open; verify with the `spaces` scenarios "An incognito window" and "An incognito window's last tab", and the `pinned-tabs` scenario "The incognito window's only tab"
- [x] 4.2 Remove the `profileKind` test from `NewTabPageVisibility`; verify with a unit test that the view is opaque, the `new-tab-page` scenario "An incognito window", and the probe's screenshot of an incognito tab opened on `chrome://newtab`

## 5. A split's new pane

- [x] 5.1 Close the new pane's tab when its command bar is cancelled with nothing chosen; verify with the `split-view` scenarios "Esc", "Selecting another tab instead" and "Choosing a page" in `SplitViewTests`, and a unit test of the decision
- [x] 5.2 Add a `ClairOpenDisposition` to `native/ClairHost.h` that loads in the current tab in place of its history entry (`should_replace_current_entry`), and use it for a new pane's command bar only; verify with the `split-view` scenario "Choosing a page", that Back is disabled afterwards, and that Cmd+L on an ordinary tab still adds to its history

## 6. Commands in a window with no tab

- [x] 6.1 In `clair_native_window.mm`, close the window on `IDC_CLOSE_TAB`, and refuse and disable the listed tab and page commands while the window shows no tab, checking the list against the tab-state commands in Chromium's `browser_command_controller.cc`; verify with every scenario of "Commands in a window with no tab" as runtime tests, one of which presses each refused shortcut and finds no tab, no find bar and no DevTools
- [x] 6.2 Disable the commands that split the shown tab; verify with the `split-view` scenario "No tab" in `SplitViewTests`

## 7. ClairUI

- [x] 7.1 Add `showsNoTab` to `BrowserWindowModel` and have `NewTabPageVisibility` show the logo and shortcuts for it; verify with unit tests in `NewTabPageViewTests` and an observation test that the card gains and loses the view as the model changes, and `expectSoundLayout` at the smallest and largest window sizes
- [x] 7.2 Open the command bar in new-tab mode whenever the window shows no tab, in `showCommandBar(mode:)`, and remove `offerCommandBarIfNew()`; verify with the `command-bar` scenarios "With no tab", "New window" and "Esc in a new window", and a unit test of the mode chosen
- [x] 7.3 Show the URL field's placeholder and neither of its buttons, and disable the navigation buttons, with no tab; verify with the three `sidebar` scenarios named "No tab" as unit tests, then `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh --states` for the new state
- [x] 7.4 Validate `ClairUI`'s own tab commands (pin, rename, copy URL, split) against the missing active tab; verify with unit tests of each menu's items with no tab
- [x] 7.5 Check the toolbar (`page-toolbar`) with no tab against the sidebar's URL field, and add a requirement to this change only if it behaves differently; verify by reading the probe's screenshot of the state with the toolbar shown
- [x] 7.6 Run `scripts/check-localization.sh` after syncing the string catalog, and verify it passes with no new string, since the state reuses the new tab page's text

## 8. The rest of the change

- [x] 8.1 Remove "A window always shows a tab" from `docs/product.md`, and verify no other document says a window always shows a tab (`grep -rn "always shows a tab" docs`)
- [x] 8.2 Add a Changie fragment (`changie new`) saying a window with nothing to show is empty and no longer adds a "New Tab", incognito windows included; that switching Spaces shows the tab the window last showed there, or none; and that a split's new pane closes with its command bar
- [x] 8.3 Run the runtime suites this change touches locally, under the UI lock, once the branch's engine is published (`SpacesTests`, `SharedTabsTests`, `TabCloseTests`, `RestoreTests`, `NewTabPageTests`, `PinsTests`, `ProfilesTests`, `SplitViewTests`, `SearchTests`, `NativeWindowTests`), and verify each passes
- [ ] 8.4 Sync the delta specs into `openspec/specs/`, add the window with no tab to the Purpose of `new-tab-page`, and verify `openspec validate --specs` passes

## Workflow follow-up

- Delete `openspec/changes/window-with-no-tab/` once its specs are synced, in the same pull request, as `docs/CONTRIBUTING.md` asks.
