# Design

## Context

See `proposal.md` for why. This document records what Chromium 159.0.8154.58 does, read in the patched tree on the runner (paths below are in that tree, with their line numbers there), and the decisions that follow. Nothing here was run: the findings are from the source, and the tasks verify them against a built engine.

How a window closes today:

- `ClairWindowGroup::CloseByUser` (`clair_window_group.mm`) hands the tabs to another regular window's group when there is one (`HandTabsTo`). With none, it sets `closing_` and `CloseNext()` closes the members one at a time, hidden ones first, each through `ClairBrowserWindow::Close()` → `UnloadController::OnWindowClosing()`.
- `OnWindowClosing()` (`chrome/browser/ui/unload_controller.cc:176`) runs `HandleBeforeClose()`, then `SessionService::WindowClosing`, then `TabRestoreService::BrowserClosing`, then `TabStripModel::CloseAllTabs()`.
- `SessionService::WindowClosing` (`chrome/browser/sessions/session_service.cc:441`) puts the last tracked window of a profile in `pending_window_close_ids_`: its tabs stay in the session file until another window of that profile opens.

### What the source shows

**1. `SessionService` on macOS.**

- (a) `ShouldRestore()` (`session_service.cc:230`) restores when the profile has no tracked browser, start-up isn't in a synchronous profile launch, no restore is running, and `!app_controller_mac::IsOpeningNewWindow()`. That flag is set only inside `AppController`'s `CreateBrowser()` and `LaunchBrowserStartup()` (`chrome/browser/app_controller_mac.mm:230, 259`), which the Dock (`applicationShouldHandleReopen`, line 1949) and Cmd+N (`IDC_NEW_WINDOW`, line 1774) both go through.
- Dropping that check alone crashes. Chromium 159's `chrome::NewEmptyWindow()` (`chrome/browser/ui/browser_commands.cc:951`) already calls the browser-less `RestoreIfNecessary()`. With the check gone it returns true, the restore is asynchronous (`SessionRestoreImpl::Restore`, `session_restore.cc:378`: `GetLastSession` with a callback, no browser returned), no empty window opens, and `CreateBrowser()` then runs `CHECK(browser)` on `GetLastActiveBrowser()` (`app_controller_mac.mm:265`) with no browser open.
- When `ShouldRestore()` is false, `WindowOpened()` goes on to `SetWindowType()` → `CommitPendingCloses()` (`session_service.cc:521`), which writes the closes: that is where the tabs are lost today.
- When it is true, `RestoreIfNecessary()` (`session_service.cc:594`) calls `MoveCurrentSessionToLastSession()` if this process wrote the session (`move_on_new_browser_`), which forgets the pending ids without writing them, and restores the last session.
- (b) `EnsureMember` creates its browser with `CreateBrowserWindow` outside `AppController`'s flag, after an asynchronous profile load. `Browser`'s constructor creates the window (`ClairBrowserWindow`, which joins its group) and then calls `SessionService::WindowOpened(this)` (`chrome/browser/ui/browser.cc:313, 324`), so a member of a profile with no other tracked browser **does** start `RestoreIfNecessary(browser)` today. It neither commits nor drops the pending closes: it restores them. So today, after the last window closes and Cmd+N opens a new one, switching to a Space of a second profile brings that profile's old tabs back, though the first profile's are gone.
- A restore given a browser adds the first window's tabs to it when it is a visible normal window (`ShouldRestoreToExistingBrowser`, `session_restore.cc:1540`) and then activates the session's selected tab in it (`ShowBrowser`, line 1439), whatever the window was showing. Otherwise it creates a browser, which `ClairWindowGroup::Join` holds until `ArrangeRestoredWindows`.
- (c) Quitting with no window open keeps the pending closes on disk: nothing commits them (`AppController` quits through `CloseAllBrowsersAndQuit` with no browser to close), and `~SessionService` saves the commands as they are. `RuntimeTests.testIdleInstallWaitsForEveryBlocker` already relies on this: it closes the last window, installs, and finds the tab after the relaunch.
- The catch at relaunch: closing a profile's last browser outside a quit rewrites `profile.last_active_profiles` without it (`ProfileManager::OnBrowserClosed`, `chrome/browser/profiles/profile_manager.cc:2288`), so after a quit with no window the list is empty and start-up restores only the last used profile (`startup_browser_creator.cc:880`). Any other profile's tabs come back only when a member for it is created.

**2. Pins and favorites.** `DropNewTabPages` (`clair_space_session.mm`) runs in `SessionRestoreImpl::ProcessSessionWindows` for every restore and sees only the session's windows: it can't tell a quit from a last-window close. A tab bound to a pin or favorite carries `clair_pin` in its session extra data. A split is restored only when both of its tabs are (`session_restore.cc:1147`: `tab_contents_list.size() == 2`), so a split that loses one pane comes back as the other tab alone, with no Clair code.

**3. `TabRestoreService`.** `peek-session.patch` hooks `TabRestoreServiceHelper::BrowserClosing` (`components/sessions/core/tab_restore_service_helper.cc:352`) inside its loop over the window's tabs, leaving tagged tabs out of the window entry. `BrowserClosing` is called from one place, `UnloadController::OnWindowClosing()` (line 213), once the window's pages have agreed to close. It also puts the context in `closing_contexts_`, which is what stops `CreateHistoricalTab` from recording each tab that `CloseAllTabs()` (with `CLOSE_CREATE_HISTORICAL_TAB`) then closes. So skipping the call would record one entry per tab; the entry has to be dropped inside `BrowserClosing`, after `closing_contexts_.insert`. Entries of tabs closed earlier are separate entries and aren't touched.
With no window open, `IDC_RESTORE_TAB` goes to `TabRestorer::RestoreMostRecent` (`app_controller_mac.mm:1789`), and the browser the tab restore creates reaches `RestoreIfNecessary(browser)` with `tab_restore_service->IsRestoring()` true: the session has already been moved (`session_service.cc:600`) and is then not restored (line 612), so the kept tabs would be lost.

**4. `UnloadController`.** `is_attempting_to_close_browser()` is `state_ != kIdle` (`unload_controller.h:140`).

- A close with no page that asks: `HandleBeforeClose()` moves to `kUnloadCompleted` before `CloseAllTabs()`. `CloseAllTabs()` detaches in one batch every tab that needs no unload handling, with one selection change (`tab_strip_model.cc:1056`), and leaves each tab with an unload listener to close by itself when its renderer answers (`CloseWebContentses`, line 4495). Each of those closes makes another tab active with the old one gone from the strip: that is the per-tab `OnActiveTabChanged` with `old_closed`, in strip order, behind the flicker and the overwritten `clair.last_space`.
- A close with a page that asks: the state is `kRunningBeforeUnloadForWindowClose` while `ProcessPendingTabs()` dispatches `beforeunload` to one tab at a time; the confirmation activates that tab while the tab it replaces is still in the strip, so `old_closed` is false. Staying runs `BeforeUnloadFired(false)` → `CancelWindowClose()` → `kIdle`; Clair hears first (`ClairBrowserWindow::BeforeUnloadFired`).
- So `is_attempting_to_close_browser() && old_closed` is true exactly for teardown and false for a page that asks. Two more states are also "attempting": `TabStripEmpty()` moves `kIdle` → `kUnloadCompleted` when the last tab closes without a window close, and a quit runs `kRunningBeforeUnloadForShutdown`. The guard is right in both.
- Multi-member Stay: `CloseNext()` closes hidden members first, each completely. A hidden member whose pages don't ask, or whose pages the user agreed to leave, has closed its tabs before the shown member asks. Staying then clears `closing_` but those tabs are gone; today they are in the profile's pending close and in a tab-restore window entry.
- Chromium has the two-step flow this needs: `RunBeforeUnloadForShutdown(skip, callback)` (line 536) asks a browser's pages and stops at `kBeforeUnloadConfirmed` without unloading, `ResetBeforeUnloadForShutdown()` (line 561) undoes it, and `HandleBeforeClose()` continues from `kBeforeUnloadConfirmed` to `kRunningUnload`. `BrowserCloseManager` uses it for a quit.

**5. Reopening.** `ArrangeRestoredWindows` arranges the browsers a restore created: with restoring windows off, one group on `clair.last_space` through `EnsureMember` and `ShowSpaceAtLaunch`, which shows the Space's tab last active and closes Chromium's own new tab page (`CloseLaunchPage`). A later profile's browsers join `RestoreGroup()` hidden, and `ShowTabRestoredAfterLaunch` replaces a launch new tab page the user hasn't touched (refine-tab-close-and-launch D10). A browser-less restore that finds nothing opens one window on a new tab page (`FinishedTabCreation`, `ALWAYS_CREATE_TABBED_BROWSER`), which `ShowSpaceAtLaunch` already treats as the launch's page.

## Goals / Non-Goals

**Goals:**

- One mechanism, Chromium's pending close, keeps the tabs; the reopen is arranged by the code a launch uses.
- The tabs can't be lost or doubled by whichever command opens the next window.
- A cancelled close leaves the window exactly as it was.

**Non-Goals:**

- Keeping pages alive while no window is open: they close and reload, as after a relaunch.
- Changing a quit with a window open, the close of a window while another is open, or incognito and guest windows.
- Other platforms: Clair is macOS only.
- The latent case in finding 1(b) for a profile that was never part of a last-window close (a stale session of a profile unused for several runs); it behaves as today.

## Decisions

### D1. Nothing is written about the Space while a browser is closing

`ClairBrowserWindow::IsClosingForGood()`: `UnloadController::From(browser_)->is_attempting_to_close_browser()`, or its group `IsClosing()`.

- `SetShownSpace` still sets `shown_space_` and tells ClairUI, but skips `SetLastSpace` and `ShownSpaceChanged` while `IsClosingForGood()`.
- `WindowDidBecomeKey` and `ClairWindowGroup::SwapTo` skip `SetLastSpace` the same way. This is what the request calls guarding `Activate()`: `Activate()` writes nothing itself; `makeKeyAndOrderFront` and `ShowMember` do, through these two.
- `OnActiveTabChanged` returns early, after the find bar and resize lines, when `is_attempting_to_close_browser() && old_closed`: no `SetShownSpace`, no `last_active_`, no `came_from_`, no `[bridge_ activeTabChanged]`, no visibility changes. The window is going; a page shown for a frame between two closes is the flicker.
- With `old_closed` false, as for a page that asks, everything runs as today, so the tab that asks shows in its Space (through `SetShownSpace`, without the writes).
- On Stay, `ClairWindowGroup::CloseCancelled` calls `SyncShownSpace()` on the shown member once the state is back to idle: `SetLastSpace(shown_space_)` if the window is key, and `ShownSpaceChanged`. It is posted, since `BeforeUnloadFired` reaches Clair before `CancelWindowClose()`.

*Alternative:* remembering `clair.last_space` at the start of the close and writing it back at the end. Rejected: the flicker stays, and a crash in between keeps the wrong Space.

### D2. The last window asks every page before any tab closes

In `CloseByUser`'s no-target path, for a regular group, `closing_` is set and the group runs two phases instead of `CloseNext()` straight away.

1. **Ask.** Members are asked one at a time, hidden ones first, with `RunBeforeUnloadForShutdown(false, callback)`. A member with a page that asks is shown first (`ShowMember`), as today. A member with none returns false at once and counts as agreed. The callback with `true` asks the next member; with `false` it calls `ResetBeforeUnloadForShutdown()` on the members that agreed and `CloseCancelled`.
2. **Close.** When every member has agreed, the close is *committed*: D3's marks are written, then `CloseNext()` runs as today. Each member's `Close()` continues from `kBeforeUnloadConfirmed`.

`IsClosing()` is true through both phases, so D1 covers them. Groups that aren't regular, and a quit, keep today's path.

*Alternative:* closing as today and, on Stay, restoring a member that already closed from its pending close. Rejected: its pages reload and lose their state, and its open pins would need a way to come back.

### D3. What marks a last-window close

Two marks, written when the close is committed (D2), and taken back if it is still cancelled afterwards, as by a download warning on a later member.

- **`clair_unload` = "1"**, a session tag on every tab bound to a pin or favorite (`clair_pin` not empty) in the closing group. It is written with `SessionService::AddTabExtraData`, which must happen before `WindowClosing` puts the window in the pending ids, and is added to `SpaceSessionData` so a session rebuild writes it again (`space-session.patch`'s existing hunk). `ClairSpaceTabs` answers "is this tab's group committed to closing" from the live group.
- **`clair.reopen_profiles`**, a Local State list of the profile ids whose member closed holding at least one tab that will come back: not a new tab page, a Peek, a placeholder or a tab with `clair_pin`. Registered beside `clair.last_space`.

The tag travels in the session file with the tabs it is about, so it is right after a crash too, and it is what both a reopen and a relaunch read. A quit with a window open never writes it, so it restores open pins as today (refine-tab-close-and-launch). Tabs restored without the tag are written to the new session without it, so the next quit is an ordinary one.

*Alternative:* a Local State flag alone, read by `DropNewTabPages`. Rejected: Local State and the session file are written at different times, and a flag left set after a crash would unload the pins of an ordinary session.

### D4. Dropping the marked tabs

`DropNewTabPages` becomes `DropTabsNotRestored` (same call site, `space-session.patch`) and also drops a tab with `clair_unload` = "1". Its existing rules then apply unchanged: a window left without tabs isn't restored, and a window whose selected tab was dropped selects its most recently active kept tab.

- Normal windows only, as today; Peeks are dropped just before, by `DropPeeks`.
- A split with one pane dropped comes back as the other tab alone (finding 2). `ReadSpaceExtraData` ignores `clair_split_name` on a restored tab that is in no split once the window is restored.
- A profile whose tabs are all dropped: a browser-less restore opens one window on a new tab page, which the arrangement treats as a launch's; a restore started by a member's creation restores nothing and leaves the member as `EnsureMember` made it.

### D5. Reopening goes through session restore

A new overlay function, `clair::ReopenLastWindow(Profile*)` in `clair_window_hooks`, called from `app_controller_mac.mm` before `CreateBrowser()` for `IDC_NEW_WINDOW` and in the Dock's reopen, and in `TabRestorer::RestoreByID` for the most recent entry (D7). It returns true, and the caller creates nothing, when:

- no regular group is open or being arranged, the profile may create a browser, and
- `SessionServiceFactory::GetForProfileForSessionRestore(profile)->RestoreIfNecessary(StartupTabs(), /*restore_apps=*/false)` returns true. It is called outside `AppController`'s flag, so Chromium's own rule decides, and it moves the session only when this process wrote it.

It also returns true, doing nothing, while a restore it started is still running, so a second Cmd+N opens no second window.

The restore is the launch's from there: its browsers are held, and `ArrangeRestoredWindows` arranges them. With restoring windows off, that is one window on `clair.last_space`, through `ShowSpaceAtLaunch`; with it on, the window as it was, by its `clair_window` tag. No empty window is ever created, so there is no new tab page to remove.

`session_service.cc` gets one changed line, for every other way a window opens with none open (Cmd+T, Open File, a link from another app, a History item): the macOS check becomes `!(app_controller_mac::IsOpeningNewWindow() && !browser)`. A browser created under the flag then restores as any other browser does (finding 1(b)), instead of committing the closes. The browser-less call in `NewEmptyWindow` still returns false under the flag, so `CreateBrowser()`'s `CHECK` holds.

*Alternative:* dropping the check outright, as first proposed. Rejected: it crashes (finding 1(a)). *Alternative:* the changed line alone, with the Dock and Cmd+N opening an empty window that the restore then fills. Rejected: the window would show a new tab page and the command bar before its tabs, and showing `clair.last_space` when it is another profile's would need a second code path beside the launch's.

### D6. A restore never takes over an open window

- `session_restore.cc` (`space-session.patch`): `ShouldRestoreToExistingBrowser()` is false for a regular native window (`clair::IsNativeWindow`), so a restore started by a browser's creation always makes held browsers. Chromium then never activates a restored tab over the page the window was opened for.
- `ClairWindowGroup::Join`: a regular window that joins while no other regular group is open, and that session restore didn't create, becomes `RestoreGroup()`.
- `ArrangeRestoredWindows`: the branch that takes the held browsers into `RestoreGroup()`, hidden, moves above the restoring-windows branch. At launch with restoring on, `RestoreGroup()` is unset, so nothing changes there. `ShowTabRestoredAfterLaunch` only acts on a noted launch page, so a window opened for a page keeps it.
- **Every profile comes back at once.** After an arrangement, the arranged group calls `EnsureMember` for each id in `clair.reopen_profiles` it has no member for; each member's creation restores its profile (finding 1(b)), and the held browsers join the group through the branch above. An id leaves the list when its profile's restore finishes. This also covers the relaunch, where start-up restores one profile only (finding 1(c)).

### D7. Restore Last Closed Tab

- `tab_restore_service_helper.cc` (`peek-session.patch`): `BrowserClosing` returns without an entry, after `closing_contexts_.insert(context)` and after reading the window's extra data, when that data has `clair_reopen` = "1". The key is spelled out, as `clair_peek` is.
- `browser_live_tab_context.cc`: `GetExtraDataForWindow()` adds `clair_reopen` when the browser's group is regular and committed to closing (`clair::AddReopenExtraData`). It is read from the live group; nothing is stored.
- With no regular window open, Cmd+Shift+T calls `ReopenLastWindow` and stops if it returns true. `AppController` enables `IDC_RESTORE_TAB` when `clair.reopen_profiles` isn't empty, as well as when the profile has entries.

So the window's close is one step of Cmd+Shift+T, done by session restore; the tabs closed before it are the next steps, from their own entries, and no entry holds the kept tabs.

### D8. Tests that change

Runtime tests, by file:

- `PeekTests.testThePeekComesBackSurvivesACancelledCloseAndMovesWithItsTab`: its last block closes the last window and presses Cmd+Shift+T. The expectations hold (parent back, no Peek); the comments and messages name the reopen, and it adds that the parent is listed once.
- `SplitViewTests.testASplitComesBack`: the same block for a split; adds one split row, not two, and a Dock or Cmd+N variant.
- `SplitViewTests.testPinnedSplits`: adds a pinned split and a Today-with-favorite split across a last-window close.
- `ProfilesTests.testSharedTabsAndClosingWindowsAcrossProfiles`: its last block expects a second profile's tab back after Cmd+Shift+T; now through the reopen, and for both profiles.
- `ProfilesTests.testStayingOnAPageStopsTheWindowsClose`: adds that the hidden profile's tabs are still open, with their pages' state, after Stay.
- `ProfilesTests.testSettingASpacesProfileAndEmptyingIt`, `TabCloseTests.testClosingTheEmptiedSpacesNewTabPage`: both end on the window closing; each adds the reopen and what it lists.
- `ProfilesTests.testASettingsLinkWithNoWindowOpen`, `LinkRulesTests.testLinksFromOtherApps`: one window, on the link's page; each adds that the kept tabs are listed in their Space.
- `RuntimeTests.testIdleInstallWaitsForEveryBlocker`: unchanged expectation (the tab is back after the relaunch); it now also covers the relaunch with no window.
- New: `SpacesTests` for the Space last shown across a close (three Spaces, tabs with unload listeners), `RestoreTests` for Dock, Cmd+N and quit-with-no-window with pins and favorites, and for restoring windows on.

## Implementation notes

Where the code differs from the decisions above, as written before any of it ran:

- **D2.** The ask phase posts each next member after an answer instead of asking from inside `UnloadController`'s callback, which can run synchronously. A number for each close (`close_generation_`) makes the group ignore the answers to a close it stopped, including the `false` that each `ResetBeforeUnloadForShutdown()` sends back; the resets are posted, so the member that refused has heard its own answer first. A member that leaves while it's being asked (`ContinueClose`) moves the ask on. Once the close is committed, `CloseNext()` no longer shows a hidden member before closing it: every page has answered. `RunBeforeUnloadForShutdown` also marks the member's download warning as answered; that warning only covers off-the-record profiles on macOS, which never take this path.
- **D3.** The marks are written per member, as each closes, before its close reaches `SessionService::WindowClosing` (`MarkClosingMember`), not all at the commit, so a member that joins after the commit is marked too. They count a tab bound to a pin or favorite now (`PinOf`): a Today tab that kept a removed pin's ID for Restore Last Closed Tab (`SessionPinOf`) comes back as the Today tab it is. The commit keeps the profiles `clair.reopen_profiles` already lists, whose restore a reopen started but hasn't finished, as when the reopened window closes before another profile's member has loaded; a close stopped after the commit puts the list back as the commit found it, keeping the profiles of the members that already closed with tabs to keep, which stay in their profile's session until its member is next made. The list is saved by ClairProfiles' stored IDs (add-tab-folders D13) and registered in `ClairSpaceStore::RegisterPrefs`.
- **D2, members joining.** `EnsureMember` makes no member for a closing group, and a profile refused that way stays listed. A member that joins otherwise while the pages are asked is asked before the commit; one that joins after the commit, and wasn't asked, is shown before it closes if a page would ask. `AskNext` does nothing while a member's pages are being asked, so a member leaving meanwhile can't move the ask on twice.
- **D4.** A tab left alone of its split forgets the split's name in `DropTabsNotRestored`, on the session's windows, where the panes' `split_id`s show which split lost a pane, rather than in `ReadSpaceExtraData`, which sees one tab at a time before any split is restored.
- **D5.** `ReopenLastWindow` also returns true, doing nothing, while any session restore of the profile runs or the groups hold restored windows, not only one it started. New Tab, which falls through to `IDC_NEW_WINDOW` in `AppController`, doesn't call it: a window opened for its page keeps it, and the kept tabs come back behind (D6).
- **D1, a close the group didn't start.** A browser close an extension starts, stopped by a page that asks, doesn't set the group's close; `CloseCancelled` still posts `SyncShownSpace()` for it, so the Space the asking page showed becomes the Space last shown once Chromium has heard the answer.
- **D5, the command bar.** When the reopened window shows a Space that lists no tab, `ShowSpaceAtLaunch` no longer asks for the command bar: ClairUI opens it itself for a new window's lone new tab page once the window is key, and on a Dock reopen the window is key at once, so a second request closed it again. It still asks when the Space lists other tabs.
- **D6.** `ShouldRestoreToExistingBrowser()` asks `clair::RestoresBesideBrowser()` in `clair_space_session`, which `session_restore.cc` already includes, rather than `clair::IsNativeWindow`, so the hunk adds no include. An arrangement whose restore brought no window back, as when the profile of a link's window had only pins, still lets `RestoreGroup()` call `EnsureMember` for the listed profiles. A profile already a member of the group leaves the list unless its restore is still running.
- **D7.** `clair::AddReopenExtraData` is in `clair_space_session`, which `browser_live_tab_context.cc` already includes (`space-session.patch`), not in `clair_window_hooks`; the call is in `last-window-reopen.patch`, which comes last in the series.
- **Findings checked on the built engine** (with D2 to D7 in place, so the raw findings themselves weren't observable): closing the last window and pressing Cmd+T opens one window on the new tab page, with the kept Today tabs listed behind it, which arrive in held browsers that join the window (1(b), D6). After a quit with no window open, both profiles' Today tabs come back in one window (1(c), with D6's `clair.reopen_profiles`). After a crash, no crash bubble shows, since tabs always come back, and the tabs return in one window.
- **D8.** `RestoreTests.testQuittingWithNoWindowUnloadsPins` also reads `clair.reopen_profiles` from Local State after each quit. The test page `tests/runtime/pages/unload.html` has unload listeners that never ask, for `SpacesTests.testClosingTheWindowKeepsTheSpaceLastShown`.

## Risks / Trade-offs

- [The reopen depends on Chromium's pending close, which a `SessionService` rework could change] → Three small hunks, each failing the patch check if its context moves; the runtime tests cover each path.
- [A member closes, then a later member's download warning cancels the close] → The marks are taken back for the members still open. The closed member's Today tabs come back when its member is next made; its pins come back not open. Accepted: it needs downloads in two profiles and a cancel on the second.
- [Kept pages reload on reopen, as after a relaunch] → That is Arc's behavior and what the spec says; nothing keeps a renderer alive with no window.
- [`clair.reopen_profiles` is lost before Local State is written, as in a crash] → The tabs are still in the session files; a profile's come back when its Space is first shown instead of at once.
- [`ShouldRestoreToExistingBrowser()` being false changes the crash bubble's Restore] → It restores into held browsers that join the open window, the same result by another path; the task list checks it by hand.
- [Findings are from source, not a run] → Task group 1 builds the engine and checks each with the probe before the rest is written.

## Migration Plan

Nothing to migrate. A session written by an older Clair has no `clair_unload` tag and restores as before. An older Clair reading a newer session ignores the tag and the list, and opens the pins.
