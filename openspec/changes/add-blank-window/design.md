# Design

## Context

See `proposal.md` for why. What shapes the approach:

- **Tab lists are per profile.** `ClairSpaceTabs` keeps one list per Space ID for each profile. `is_regular()` is a property of the profile, and about 50 places in the overlay read it as "this window shows the user's Spaces". An off-the-record profile has one private Space, which isn't in `ClairSpaceStore`, and its windows list only the tabs they hold.
- **ClairUI decides by `profileKind`.** `BrowserWindowModel.showsSpaces`, `showsPins` and `listsOwnTabsOnly` all come from it, and nearly every view reads those three.
- **Window groups.** A regular window is a `ClairWindowGroup` with a browser per profile. `RegularByActivation()` picks the group for link rules, for handing tabs over when a window closes, and for deciding which close is the last.
- **Chromium keeps the last window's tabs only while no other window of the profile is open.** `SessionService` holds that close as pending when `HasOpenTrackableBrowsers()` is false. Any other normal browser of the profile makes it final, and creating one later commits it (`SetWindowType()` calls `CommitPendingCloses()`). A blank window is such a browser, so without a change it would lose the tabs `spaces`, "Closing a window keeps its tabs", promises.
- **Per-window session data exists.** Chromium stores extra data for each window in its session file and passes it to `CreateRestoredBrowser()`, and to tab restore's window creation. The session file's rebuild writes only the keys it knows.
- **Not observed in Arc.** Arc's help page describes the Blank Window. The header's wording and "Move to…" haven't been measured in the app, so their look follows Clair's own Space header.

## Goals / Non-Goals

**Goals:**

- One definition of "this window shows the user's Spaces", in the engine and in ClairUI, that a blank window answers no to.
- A blank window can't leak a tab into a Space, whichever path creates, restores or moves the tab.
- The last regular window's tabs survive every order of opening and closing blank windows.

**Non-Goals:**

- A Space store entry, sync or export for blank windows.
- Swapping a blank window to another profile.
- Blocking an extension from moving tabs in or out with `chrome.tabs.move`; such a tab joins the list of the window it lands in.

## Decisions

### 1. A private list for each window, on the normal profile

A blank window's browser gets a Space ID of its own, `window-<uuid>`, which is never in `ClairSpaceStore`. Its `ClairSpaceTabs` stays the profile's, so a tab moves between it and a Space without changing profile or reloading.

- `ClairBrowserWindow::ShowsSpaces()`: a regular profile and not blank. Every window-level `is_regular()` check moves to it.
- `ClairSpaceTabs::IsUserSpace(space)`: for the checks made for a tab or a list. A blank window's list isn't one, so it gets no pins, automatic closing or Move to ›.
- `ClairSpaceTabs::Insert()` asks the window first: a tab that lands in a blank window joins its list, whatever Space or pin its tags name. A tab that leaves one has a tag no store knows, so the existing fallback puts it in the Space its new window shows.
- `ClairWindowGroup::is_regular()` is false for a blank window's group. It then never switches, takes no handed-over tabs, isn't chosen for link rules, and doesn't count when a close is the last.

*Alternatives:* a hidden Space in `ClairSpaceStore` would have to be filtered from every list, menu, shortcut and saved file, and would reach the data shaped for sync. Hiding tabs in ClairUI alone leaves the engine choosing next tabs, stills and Cmd+number from the shared list. An off-the-record, guest or isolated profile is signed out, keeps no history and can't be restored.

### 2. The mark is a browser creation parameter

`BrowserWindowCreateParams` gains `clair_blank`, false by default. `clair::IsBlankBrowser(browser)` reads it from the browser's `BrowserInitState`. It's known before the window, the session service or a tab exists, and it can't change.

*Alternative:* a flag set on `ClairBrowserWindow` afterwards comes too late: `SessionService::WindowOpened()` has already run and may have started a restore.

### 3. Blank windows don't count as open in the session service

In `session_service.cc`, for a blank browser:

- `WindowOpened()` starts no restore, and `SetWindowType()` tracks the window without committing pending closes or setting `has_open_trackable_browsers_` and `move_on_new_browser_`.
- `HasOpenTrackableBrowsers()` and `IsOnlyOneTabLeft()` skip it, and `ScheduleResetCommands()` sets the two flags only for a regular window.
- `WindowClosing()` and `WindowClosed()` always make its close final, so a closed blank window never waits to be reopened.

The regular window that opens next then restores as today. That restore reads the whole session, the open blank window included, so decision 4 leaves it out.

A rebuild of the session file during a pending close would drop the waiting window: Chromium rewrites the file from the open windows every 250 commands. So `WindowClosing()` keeps the pending window's commands (`kept_commands_`), and each rebuild writes them again until the close is committed or a restore has brought them back. Deleting history goes through them too (`DeleteKeptPages()`): a deleted page leaves a kept tab's history, but the page the tab is on stays, as it does in an open tab.

The profile must stay loaded meanwhile. Chromium unloads one when its last window closes, and a blank window opened after that would start a new session file holding only itself; quitting then would lose the kept tabs. So committing the last regular window's close takes a `ScopedProfileKeepAlive` for each profile that keeps tabs, released once a restore has brought them back. The next such close takes it again if there are tabs to keep, so the profile unloads only after a last close that keeps none.

*Alternative:* copying the kept tabs into a store of Clair's own would duplicate what session restore does for history, scroll position and splits.

### 4. One place drops blank windows from a restore

The mark is written as window extra data, `clair_blank`, when the window opens and again in the session file's rebuild. `DropTabsNotRestored()`, which already filters a session before any window is made, drops a marked window unless both are true:

- the restore is the first for its profile since Clair started, so a window that's still open never comes back twice;
- every window is being restored, which `g_restore_windows` already means: the setting is on, or `StartupBrowserCreator::WasRestarted()`, as after an update.

The drop is a function of its own beside it, `clair::DropBlankWindowsNotRestored()`, since it needs the restore's profile. Dropping has to happen there. With the setting off, `ArrangeRestoredWindows()` gathers every restored window's tabs into one, which would put them in a Space. That function shows a restored blank window as it does one that isn't regular.

With the profile still loaded, Chromium also remembers which window a tab closed in, so one closed before the last regular window did would come back in a window of its own. `BrowserLiveTabContext::FindContextWithID()` gives it the regular window open now.

Restore Last Closed Tab doesn't go through that filter: the window's entry carries the same extra data, and `BrowserLiveTabContext::Create()` turns it into the creation parameter. A blank window whose tabs were all moved away has none left and makes no entry.

With no regular window open, there are two things it could bring back: the kept tabs, which are a pending close and not an entry, and what a blank window has closed. Today `TabRestorer::RestoreByID()` always reopens the kept tabs first, which is right only while nothing can close after them, and a blank window's own Cmd+Shift+T never reaches that code. So the time of the last regular window's close is kept, and both paths compare it with the newest entry's: only a blank window can make an entry newer than that close, and such an entry comes back first.

### 5. Outside pages skip blank windows in `FindTabbedBrowser()`

Links from other apps, notifications and Clair's own `openURL:` reach a window through `ProfileBrowserCollection::FindTabbedBrowser()`, and Clair's through `MostRecentlyActive()`. The first skips blank browsers by a patch, unless its caller asks for them, the second by decision 1. The Bookmarks and History menus and `chrome.search` mean the window in front, so they ask. Callers that take the last active browser directly are checked one by one, since some mean "the window in front", which may be blank.

"Switch to Tab" already activates the tab in the window holding it. `ClairBrowserWindow::ShowTab()` takes a tab of the same profile into its own window, so it compares both windows' `ShowsSpaces()` first.

### 6. The menu item is ClairUI's

Clair's wording comes from its string catalog, so ClairUI adds File › Blank Window after Chromium's New Window, found by its command tag. It calls a new `-[ClairHost openBlankWindow]`, which picks the profile. A new tag beside `kClairSpaceItemTag` lets the engine fire the shortcut before the page and drop its key repeats. Chromium and Clair use Ctrl+Cmd+N for nothing else. `OnboardingMenuGuard` takes the item as it does Clair's others.

### 7. The contract

Added to `ClairHost.h`, with nothing removed:

- `ClairHost -openBlankWindow`;
- `ClairBrowser blank`, constant for the window's life;
- `ClairBrowser -moveAllTabsToSpace:`;
- `kClairBlankWindowItemTag`.

`ClairProfileKind` stays as it is, since the profile is a regular one and the window keeps the system's appearance. In ClairUI, `showsSpaces` becomes "regular and not blank", `listsOwnTabsOnly` its opposite, and `MediaPlayerState` takes that in place of the profile's kind.

### 8. Moving every tab

The engine moves the window's rows as one operation: it finds or opens the regular window, has it show the Space, moves the rows there in reverse so they end in order at the top, activates the one that was shown, and closes the emptied window. Within a profile it uses `HandTabsTo()`'s path, which keeps pages, Peeks and splits; to another profile, each row goes through `MoveTabToSpace()`'s. With no regular window open, the new one is created for the first moved page, so the kept tabs come back behind it as for any page (`browser-window`, "A window opened for a page keeps the last window's tabs").

### 9. The header

`BlankWindowHeaderView` takes the Space header's place, with its height, font and inset. "Move to…" is a text button at the trailing end, shown while the pointer is over the sidebar, as Clear is in an incognito window. It leaves no room for a Clear button at the narrowest sidebar, 164 pt, so Clear stays in the Tabs menu with its shortcut.

## Risks / Trade-offs

- **A missed `is_regular()` check leaks a tab into a Space or lets one be pinned** → go through every use in one pass, sorting each into window, list or profile; a runtime test opens, moves, restores and closes tabs in a blank window and checks that each Space's list is unchanged.
- **The session patch touches the code that keeps every user's tabs** → the first task proves it with the last-window orders in the spec before anything else is built. Every hunk does nothing for a browser that isn't blank.
- **A pending close can now last as long as a blank window is open**, long enough for Chromium to rebuild the session file, which this design first took not to happen → the pending window's commands are kept and written again (decision 3), and deleting history rebuilds the file around them.
- **A profile kept loaded with no window open uses memory** → only while it has kept tabs, and it's what running with a blank window needs.
- **An engine update may move the patched functions** → the patch only calls into the overlay, and the patch check reports a hunk that no longer applies.
- **With the setting off, quitting loses a blank window's tabs without asking** → decided by the author; the pages are in history.

## Migration Plan

Nothing to migrate: older session files have no mark, so every window in them is regular. An older Clair ignores the mark, and would restore a blank window's tabs into a Space.
