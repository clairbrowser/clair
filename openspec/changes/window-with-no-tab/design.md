# Design

## Context

See `proposal.md` for the motivation. What shapes the approach:

- **Chromium needs an active tab.** A `Browser` with an empty tab strip closes, and every page must be a tab in a real `Browser` (`docs/native-window.md`, "Every page is a tab in a real `Browser`"). So "no tab" can only mean "no tab the user can see".
- **Clair already has such a tab.** While a window shows a still, its active tab is a *placeholder* (`ClairBrowserWindow::BeginStill`): a page marked before it joins the strip, so it is in no Space, has no row and no session tags (`ClairSpaceTabs::MarkPlaceholder`). `HighlightedRow()` returns none for it, `HandTabsTo()` leaves it behind when a window closes, and `EndStill()` closes it once another tab becomes active. A group member that is swapped out already sits on its placeholder with no still (`Conceal`).
- **The placeholder loads `chrome://newtab`,** as any new tab does, and `ClairUI` never shows its page: the card shows the still.
- **A listed new tab page is opened from these places:** `OpenNewTabPage()` from `KeepEmptiedSpace`, the two close paths beside it, `OpenInShownSpace`, `ShowRestoredSpace`, `ShowSpaceOnNewTab` and `ShowSpace`; `StillTabClosed` through `ListPlaceholder`; and Chromium itself, for the first page of a window (`chrome::OpenEmptyWindow`, and session restore and startup with nothing to restore). Around them sit `IsEmptiedSpacePage`, `KeepEmptiedSpace`, `CloseLaunchPage`, `launch_page_`, `NoteLaunchPage` and `ShowTabRestoredAfterLaunch`, which exist to tell such a page from a real tab and remove it later.
- **Commands go through one place.** `ExecuteCommand()` and `validateUserInterfaceItem:` in `clair_native_window.mm` run and validate every Chromium command for a native window.
- **Cmd+T already creates nothing.** It opens the command bar, and the tab is made when an entry is chosen (`clair_autocomplete.mm`, new foreground tab). This change leaves that path alone and reuses it.

## Goals / Non-Goals

**Goals:**

- One state, "the window shows no tab", reached the same way from every flow, with one function to enter it.
- No tab in a Space that the user didn't open, and none left behind.
- Less code than today: the clean-up written around listed new tab pages goes.
- No new Chromium patch.

**Non-Goals:**

- **Hiding the placeholder from extensions.** `chrome.tabs` lists it today under a still, as a "New Tab", and will list it the same way for a window with no tab, where it lists a new tab page today. Hiding it takes patches to the tabs and windows APIs and to the tab indexes extensions count (Cra carries three for this). It joins the list in `docs/native-window.md`, "What extensions see, and the user doesn't", and can be a change of its own.
- **A permanent placeholder in every window.** See Decision 1.
- **A placeholder that never loads.** It would save a renderer process for each blank window and still, but extensions would see a tab with no URL, and Chromium running on an active tab with no page is unproven here. Left as a possible improvement (Decision 2).
- **A split's new pane with no tab behind it.** Chromium's split needs two tabs (`AddToNewSplit` `CHECK`s), so the pane is a real tab on the new tab page while its command bar is open (Decision 10).

## Decisions

### 1. The placeholder is the page under both a still and no tab, made when needed

`ClairBrowserWindow` gets one entry point, `ShowNoTab(bool command_bar)`, which makes the placeholder if the window has none, activates it, and asks `ClairUI` for the command bar. `BeginStill()` shares the part that makes and activates it. The window shows no tab exactly when its placeholder is active and it has no still. Leaving is what `EndStill()` does today: another tab becomes active, and the placeholder closes in a posted task.

That task closes by the mark, not by the handle. Today `EndStill()` clears `placeholder_` at once and closes the page it named later, unless it is active again by then; a page skipped that way, one Chromium opened and the window never adopted (Decision 3), or one an extension's cancelled close left behind (Decision 2) would stay in the strip with no row to show it. So whenever a tab that isn't a placeholder becomes active, the task closes every tab in the strip that carries the placeholder mark and isn't active. A window then holds at most one placeholder, and none while it shows a tab, whichever path made it.

Every `OpenNewTabPage()` call becomes `ShowNoTab()`, and `OpenNewTabPage()` goes. `StillTabClosed()` drops the still and stays on the placeholder; `ListPlaceholder()` survives only as the safety net of Decision 4.

*Alternatives.* A placeholder every window keeps for its whole life, as Cra's hidden browser does: the state never has to be entered, but Clair relies on a `Browser` closing with its last tab (hidden members, the group's close, `HandTabsTo`), and each of those would need to learn to ignore it. A `Browser` with no tab at all: Chromium closes it, and `GetActiveWebContents()` is assumed non-null throughout.

### 2. The placeholder stays a loaded new tab page, and survives an extension

The placeholder loads `chrome://newtab`, as it does under a still today, so to Chromium and to extensions a blank window holds what it holds now: a new tab. `ClairUI` doesn't show that page. It draws the logo and shortcuts itself (`NewTabPageView`) when the model says the window shows no tab, rather than over a tab that reports `isNewTabPage`.

An extension can close the placeholder (`chrome.tabs.remove`), and Chromium would then pick the strip's next tab or close the window. `clair::WillCloseContents`, which already runs before a page or an extension closes a tab, makes a new placeholder active first when the one closing is the window's and the window shows no tab or a still. One an extension navigates becomes a tab (Decision 4).

*Alternative.* A page created with `kNoRendererProcess` and never navigated, as Cra's host page: no renderer for a blank window, but a tab with no URL in `chrome.tabs`, and an active tab with no page for every Chromium feature that reads one. It can replace this later without changing the specs.

### 3. A window's first page from Chromium becomes the placeholder

Chromium opens a window's first page itself in `chrome::OpenEmptyWindow` (Cmd+N, an extension's `windows.create()` with no URL) and after a session restore or startup that restored nothing. All go through `TabStripModel::AddTab`, where `clair::NewTabIndex` already runs before the tab joins the strip. There, the first tab of a native window's empty strip, on the new tab page, with no session tags and no pin, is marked as the placeholder, so it never joins a Space or shows in another window's sidebar. It is the window's placeholder from then on, already on the new tab page, so `ShowNoTab()` has no page to make.

A restored tab comes through `chrome::AddRestoredTab` with its tags and is never marked. A window opened on a page (a link rule, Open Link in New Window) has a URL and is never marked.

*Alternative.* Patch each Chromium site to skip its page: three patches to keep across engine updates, and an extension's or a future site's first page would still slip through.

### 4. Nothing navigates the placeholder; if something does, it becomes a tab

`ClairUI` opens the command bar in new-tab mode whenever the window shows no tab, in one place (`showCommandBar(mode:)`), so Cmd+L, a click on the URL field and the engine's own requests all create a tab through the path Cmd+T uses. The placeholder closes as that tab becomes active.

As a net for paths Clair doesn't own (a URL dropped on the window, AppleScript, an extension's `tabs.update`), a placeholder that starts a navigation while the window shows no tab is listed at the top of the shown Space (`ListPlaceholder`) and is an ordinary tab from then on. Under a still it is left unlisted, as today.

*Alternative.* Only the net, with the command bar in current-tab mode: fewer lines in `ClairUI`, but the window would have two command bars for the same thing, and the "New Tab" row wouldn't highlight.

### 5. `ClairUI` learns the state from `activeTabID`

`-[ClairBrowser activeTabID]` returns `ClairTabIDNone` while the placeholder is active, where it returns the placeholder's ID today. The model's `activeTab` is already nil then. `BrowserWindowModel` gains `showsNoTab` (no active tab and no still), which the page area, `URLDisplay`, the URL field's buttons and the navigation buttons read. The comment on `activeTabID` in `ClairHost.h` changes; the header's only addition is Decision 10's.

`offerCommandBarIfNew()` and its `tabs.count == 1` test go: the engine asks for the command bar when it enters the state from a new window, a launch, a close or a switch to a Space that lists no row (`ShowNoTab(true)`), and not from a switch to a Space that lists tabs, and `ClairUI` opens it once the window is key, as it does for a launch today (`OpenCommandBarWhenShown`).

### 6. Commands are refused where they are dispatched

In `clair_native_window.mm`, while the window shows no tab: `IDC_CLOSE_TAB` closes the window through the group's `CloseByUser`, as `KeepEmptiedSpace` does for an emptied Space today; `IDC_FOCUS_LOCATION` opens the command bar, which Decision 4 turns into new-tab mode; a fixed list of commands that act on the active tab or its page is refused in `ExecuteCommand()` and reported disabled in `validateUserInterfaceItem:`. `ClairUI`'s own tab commands (pin, split, copy URL, rename) validate against `model.activeTab`, which is nil.

The list is written out in the code rather than derived: Chromium enables most of these for any active `WebContents`.

### 7. A Space switch shows the window's own tab, or none

`TabToShowIn()` returns the tab last active in the Space in this window (`last_active_`) while it is still a row, whichever window shows it now; `ShowTabOfSpace()` takes it as selecting its row does, leaving a still. It no longer asks whether another window shows a row, and it no longer looks through the Space for a row this window never showed: with none of its own, `ShowSpace()` calls `ShowNoTab()`, asking for the command bar only when the Space lists no row at all.

A window Clair opened at launch, or by reopening the last window, has no `last_active_` for the Spaces it didn't show when Clair quit, and would land empty on the first switch to each. Its group carries a flag, set where `ArrangeRestoredWindows()` and `ReopenLastWindow()` create it, that lets `TabToShowIn()` fall back to the Space's most recently active row. A window from File › New Window, a link or a link rule never has the flag.

*Alternative.* Saving every window's last tab for each Space in the session, so no window needs the flag: the rule would be one line, but it adds a session tag for each window and Space, and the restore code to read it back.

`TabToShowAtLaunch()` is unchanged, and still passes over rows another window shows: restoring a window to a still is left for a later change (proposal, "Left for a later change").

### 8. A launch that has no tab yet waits in the same state

`launch_page_`, `NoteLaunchPage()` and `CloseLaunchPage()` go. A window that entered no tab at launch remembers only that it did and for which Space. `ShowTabRestoredAfterLaunch()` keeps its test (still no tab, same Space, command bar untouched) and shows the restored tab; there is no page to close afterwards.

`IsEmptiedSpacePage()` and `KeepEmptiedSpace()` go: a close with no next row calls `ShowNoTab()`, and closing the window is Close Tab's job in a window with no tab (Decision 6). `IsCleanNewTabPage()` stays only where a real tab on its new tab page is told from a page worth keeping.

### 9. Incognito and guest windows use the same state

`ShowNoTab()`, the first-page rule and the refused commands don't test `is_regular()`. An incognito window has a Space of its own and lists only its own tabs, so nothing else of this change reaches it: no still, no taking. Two things follow. Closing its last tab calls `ShowNoTab()` where Chromium closed the window, and `NewTabPageVisibility` loses its `profileKind` test, so `ClairUI` draws the logo over Chromium's incognito page on the rare tab that is on its new tab page there.

### 10. A split's new pane closes with its command bar

`MakeWithNewTab()` is unchanged: the pane is a real tab on the new tab page, in the split's row. `ClairUI` already knows the command bar it opened for a new pane (`opensCommandBarOnNewPane`); it keeps that command bar's model and, when it is cancelled with nothing chosen, closes the pane's tab, which ends the split. Choosing a page navigates that tab with `should_replace_current_entry`, so its history starts at the page and Back can't show the new tab page again. `ClairUI` asks for this through a new `ClairOpenDisposition` in `ClairHost.h`, for the new pane's command bar only; Cmd+L on any other tab keeps its history.

*Alternative.* A pane `ClairUI` draws with no tab behind it until a page is chosen: nothing would be listed while the command bar is open, but the page area, the pane headers and the divider would each need a second, tab-less kind of pane.

## Risks / Trade-offs

- **A placeholder that is never closed leaks, unseen, until its window closes** → closing by the mark (Decision 1) makes one placeholder a rule of the strip, not of each path.
- **Going no tab during a close happens too late, and Chromium closes the window or shows the strip's next tab** → `ShowNoTab()` runs where `OpenNewTabPage()` runs today, under the same ordering, and each close path has its scenario as a runtime test.
- **A command missing from the refused list reaches the placeholder** → it acts on a hidden new tab page, as it can under a still today; the list is checked against Chromium's `browser_command_controller.cc` tab-state commands, and a runtime test presses each shortcut in a window with no tab.
- **The first-page rule marks a page it shouldn't** (Decision 3) → the conditions are narrow (empty strip, new tab URL, no tags, no pin, native window), and Decision 4's net lists it the moment it navigates.
- **An extension sees a "New Tab" in a blank window and acts on it** → closing it is caught (Decision 2) and navigating it makes it a tab (Decision 4); moving or grouping it is covered by a runtime test with a test extension, and documented where it can't be helped.
- **Many existing runtime tests expect a listed new tab page** → they change with their scenarios in the same pull request; the suite's helpers that wait for "one new tab page" become waits for the no-tab state.
- **A window from File › New Window lands empty on every Space it hasn't shown a tab in** → decided by the author, as Arc's new window shows no tab; the sidebar lists the Space's tabs, one click away.
- **Coming back to a Space dims another window that took the tab meanwhile** → it is what selecting the row does; that window keeps the row highlighted, and a click in it takes the tab back.
- **`ClairUI`'s logo doesn't cover Chromium's incognito page** → the view draws the page's background itself; a unit test checks it is opaque, and the probe's screenshot of an incognito tab opened on `chrome://newtab` confirms it.
- **Command bar timing at launch** → the engine keeps asking once the window is key (`OpenCommandBarWhenShown`), the one path that already avoids the bar closing as the page takes focus.

## Migration Plan

Nothing is stored for this state, so there is no data to migrate. A profile that quit with listed new tab pages loses them at the next launch, as it does today ("New tab pages aren't restored"). Rolling back is reverting the pull request and its engine.

## Open Questions

- Whether the toolbar (`page-toolbar`), when shown, needs wording of its own for a window with no tab, or follows the sidebar's URL field as it does on a new tab page today. It doesn't change the approach; it is checked when the URL field is done.
