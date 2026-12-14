# Design

## Context

See `proposal.md` for the motivation. The code as it stands, in `engine/overlay/chrome/browser/clair/`:

- `ClairBrowserWindow::CloseTab` picks the next tab before it closes the active one: `ShowNextRow` over `Rows()` (the shown Space's open pinned tabs, then its Today tabs), then `KeepEmptiedSpace`, which closes the window when `IsEmptiedSpacePage` holds and opens a new tab page otherwise. A page that asks before leaving is left to `BeforeUnloadFired`, through `pending_close_`.
- A favorite's tab is no row. `ShowNextRow` only reaches one as the tab the user came from.
- `IsEmptiedSpacePage` is true for any sole row whose visible URL is the new tab page, pinned or not, with history or not.
- At launch, `ShowSpaceAtLaunch` (restoring off) keeps Chromium's launch new tab page before it looks for a tab, and `TabToShowIn` returns a favorite only from `last_active_`, which is empty at launch. `ShowRestoredSpace` (restoring on) opens a new tab page whenever the selected tab is of another Space or carries the mark `DropNewTabPages` sets.
- A tab closed by its page or an extension goes through `WebContents::Close()` to `UnloadController::CloseContents`, never `CloseTab`. Chromium then activates a tab by strip order, and `ActiveTabChanged` follows it to that tab's Space.

Facts checked against Chromium 159.0.8154.58, the pinned version:

- `BrowserWebContentsDelegate::CloseContents` only calls `UnloadController::CloseContents`, which calls `chrome::CloseWebContents(browser_, contents, true)` when `CanCloseContents(contents)`.
- `chrome::CloseWebContents` reads the tab's index itself, with `GetIndexOfWebContents(contents)`, on entry.
- `TabsRemoveFunction::RemoveTab` calls `contents->Close()`, so `chrome.tabs.remove` and `window.close()` share that path.
- `TabStripModel::CloseTabs` holds the strip's reentrancy guard, so nothing may activate or insert a tab from inside it.

## Goals / Non-Goals

**Goals:**
- One function decides the tab shown after a close, used by the user's close, the emptied Space's check and a close by a page or an extension, so they can't disagree.
- A launch opens a new tab page only when its Space has nothing else to show.

**Non-Goals:**
- `TabStripEmpty()`, the window group's close, and handing tabs to another window stay as they are.
- `TabToShowIn` and a Space switch stay as they are (D4).
- No change to what is stored in the session or the pin store.

## Decisions

### D1. `NextAfterClose(row)` chooses; `ShowNextRow` shows

`NextAfterClose(row)` returns the tab `ShowNextRow` would show, or null, and changes nothing. `usable(candidate)` stays as today: not `row`, and not shown in another window when `closing_for_another_window_`. In order:

1. `came_from_`, if it's in `Rows()` or is an open favorite, and usable.
2. For a row of `Rows()`: the nearest usable row above, then below; else the usable open favorite with the latest `LastActiveTime`, among `space_tabs_->FavoriteTabs()` with `RowOf(fav) == fav`.
3. For a favorite's tab: the first usable row of `Rows()`; else another usable open favorite, as in 2.
4. Otherwise null.

`ShowNextRow(row, then)` becomes `NextAfterClose` and `ChooseRow`. Candidates come only from `Rows()` and `FavoriteTabs()`, both built from `ClairSpaceTabs::bound_` and the Space's list, so a pin with no tab and a tab of another Space can't be chosen.

*Alternative:* add favorites to `Rows()`. Rejected: `Rows()` is also what the tab commands and Close Tabs Below walk, and favorites are no rows there (`spaces`, "Tab commands").

### D2. `IsCleanNewTabPage(tab)`

True only when all hold:

- `space_tabs_->PinOf(tab).empty()`.
- `clair::IsNewTabPageURL(contents->GetVisibleURL())`, always. A tab's initial entry is no way round it: a new tab loading a typed URL shows that URL as its visible one and isn't clean.
- `contents->GetLastCommittedURL()` is a new tab page URL or empty.
- `!controller.CanGoBack() && !controller.CanGoForward()`.

### D3. `IsEmptiedSpacePage(row)`

The checks it has (`row`, a regular profile, `RowOf(row) == row`, no split partner), then: `Rows()` is exactly `row`, `IsCleanNewTabPage(row)`, and `NextAfterClose(row) == nullptr`.

Asking `NextAfterClose` answers whether another window's showing a favorite matters: it does only when `closing_for_another_window_`, exactly as for the close that follows. With the flag off, a favorite another window shows is taken from it, so the new tab page's close shows the favorite and the window stays.

`KeepEmptiedSpace` and the rule that this close closes the window, whatever other Spaces hold, are unchanged.

### D4. The launch's choice is its own function; `TabToShowIn` is untouched

`TabToShowIn(space)` keeps returning a Space's clean new tab page. `ShowSpace` relies on it when the user switches back to an emptied Space: returning null there would open a second new tab page (`OpenNewTabPage` after `TabToShowIn`).

A new `TabToShowAtLaunch(space)`, used only by `ShowSpaceAtLaunch` and `ShowRestoredSpace`:

1. `TabToShowIn(space)`, unless it's a clean new tab page.
2. Else the Space's row with the latest `LastActiveTime` that isn't a clean new tab page and isn't shown elsewhere.
3. Else the open favorite with the latest `LastActiveTime` that isn't shown elsewhere.
4. Else null. The caller then keeps or opens a new tab page.

### D5. `ShowSpaceAtLaunch` and `ShowRestoredSpace`

`ShowSpaceAtLaunch(space)`, after `ShowLaunchPage`:

- With a `TabToShowAtLaunch(space)`: `SetShownSpace(space)`, show it, then close this strip's clean new tab page if the launch left one active here, with `CLOSE_NONE` under `choosing_next_`, so it isn't kept for Restore Last Closed Tab and no row is remembered as come from. Returns false.
- Without: keep Chromium's launch new tab page if it's the active tab and in `space`, else `ShowSpaceOnNewTab`. As today.

`ShowRestoredSpace(space)`, after `ShowLaunchPage`:

- The active tab stays when it's a tab of `space` or a favorite's, and not a clean new tab page.
- Else `TabToShowAtLaunch(space)` shows.
- Else `OpenNewTabPage(/*show_command_bar=*/true)`.

`EnsureMember` creates its browser with `CreateBrowserWindow` and no tab, and `ShowSpaceAtLaunch` already takes a null active tab, so a member made at launch has no new tab page to leak. `ClairWindowGroup::ArrangeRestoredWindows` changes only for a profile whose session restores after the window has shown (D10).

### D6. The mark for a selected new tab page goes

`kNewTabWasSelectedKey`, `ClairSpaceTabs::SetRestoredNewTabWasSelected` and `TakeRestoredNewTabWasSelected`, and the tag's field are removed. `DropNewTabPages` writes the key into the session's data in memory, during restore, and `ReadSpaceExtraData` reads it back in the same launch: it is never stored, so no data format changes.

With D5 the mark has no reader. What it stood for, "the selected tab is arbitrary", is replaced in `DropNewTabPages`: when the selected tab is dropped, the window selects its kept tab with the latest `last_active_time`, not its first.

*Found while implementing:* a favorite's tab among the kept ones would stay active under D5's first rule, though the spec puts the Space's restored tabs before an open favorite. So `DropNewTabPages` passes over the kept tabs bound to a favorite, by the pin in their session data, and selects one only when the window kept nothing else.

**Known gap.** Restoring on, a window that quit on a new tab page, kept only a favorite's tab, and whose Space's restored tabs all came back in another window, shows that favorite: D5's first rule can't tell it from a window that really showed the favorite, which "On, two windows" says comes back on it. Telling them apart needs the mark again. It wasn't brought back: hitting this takes several windows and one Space's tabs spread across their strips, and the favorite it shows is one the user had open.

### D7. A close by a page or an extension: `page-close-next-tab.patch`

A new patch, listed in `engine/patches/series`, adds to `UnloadController::CloseContents`, inside `if (CanCloseContents(contents))` and before `chrome::CloseWebContents`:

```cpp
// Clair: a native window picks the tab it shows next, in its Space.
clair::WillCloseContents(browser_, contents);
```

`clair::WillCloseContents` (`clair_window_hooks`) finds the tab's `ClairBrowserWindow` and calls `PrepareClose(tab, nullptr)`, the part of `CloseTab` that runs before the tab goes, moved into one function both use.

Its guards. It does nothing unless: the window is native and its profile regular; the window isn't a member its group has ordered out, which shows no tab and closes as Chromium's own window does once its last tab goes (*found while implementing*: a full-screen window under another profile's cover); the tab is in this strip; `!strip->closing_all()`; `!choosing_next_`; the tab is neither a Peek nor a placeholder; and `IsActiveRow(tab)`.

What `PrepareClose` does, in `CloseTab`'s order:

1. A pane of the shown split: `ClairSplits::PartnerOf(tab)` becomes active, with the pinned split's bookkeeping `CloseTab` does today. The split isn't broken some other way.
2. `NeedToFireBeforeUnloadOrUnloadEvents()`: only `pending_close_` is set. `BeforeUnloadFired` chooses when the page agrees, and changes nothing when it doesn't.
3. Else `ShowNextRow(tab, then)`; without a next tab, `OpenNewTabPage(true)`, or for the user's close `KeepEmptiedSpace`.

Guardrails:

- **Index.** `OpenNewTabPage` inserts at index 0 and shifts every index. The hook passes none on: `chrome::CloseWebContents` looks the tab up by its contents after the hook returns.
- **Synchronous.** The hook passes no `then`, so `ChooseRow` sets `wait_for_copy = false` and the next tab is active when the hook returns, a tab taken from another window included. Chromium then closes a tab that is no longer active, and activates nothing itself.
- **No second new tab page.** `CloseContents` runs twice for a page that asks: once for the request, once after the page agreed. By the second, `BeforeUnloadFired` has shown the next tab, so `IsActiveRow(tab)` is false and the hook does nothing. The same holds when the close began in `CloseTab`: `pending_close_` is set once, `BeforeUnloadFired` clears it and opens at most one page, and the hook finds the tab inactive.
- **A page whose handlers Chromium skips** (known gap). The page-asks branch trusts `NeedToFireBeforeUnloadOrUnloadEvents()`. Chromium skips the handlers, and closes the tab at once, when a tab unload handler's `ShouldSkipBeforeUnload` holds (the actor's tab close) or the tab shows a page of a disabled extension. `BeforeUnloadFired` then never comes, `pending_close_` stays set, no next tab shows, and Chromium activates one by strip order. Telling these apart needs Chromium's own answer, an accessor on `TabStripModel`; it isn't worth a patch for two cases this narrow.
- **The emptied Space's new tab page.** When an extension removes it and the strip holds tabs of other Spaces, Chromium would activate one of them and the window would follow to that Space; `TabStripEmpty()` wouldn't run. So the hook never leaves this tab to Chromium, and never calls `KeepEmptiedSpace`: it opens a fresh new tab page first, as for any other tab with no next one. A page or an extension therefore never closes a native regular window by closing a tab. Chromium's own window closes (`chrome.windows.remove`, the close flow) don't come through `CanCloseContents` as true, and stay as they are.

*Alternatives.* A hook inside `TabStripModel::CloseTabs`: rejected, it runs under the reentrancy guard. Routing the close to `CloseTab` and swallowing it: rejected, `UnloadController` must see every `CloseContents` to finish a window close. Adding to `native-window-hook.patch`: rejected, a separate small patch rebases alone.

### D8. Clair's own closes

- **`CloseTabsAutomatically`.** Idle tabs are never a window's shown pages (`ShownPages()` in `clair_tab_auto_close.mm`). As a guard, it skips any row for which `IsActiveRow` holds, so it can never empty a shown Space.
- **`CloseTabsOfDeletedSpace`.** `DeleteSpace` moves every window showing the Space to its neighbour and closes the tabs only once all have moved, so no shown window's active tab is among them. No change.

### D9. The launch new tab page of a hidden member

With restoring off and two profiles, when the start-up profile's session restored nothing, Chromium opens its browser on a new tab page. If the last Space is the other profile's, that browser stays in the group, hidden, with the page in its own Space.

Checked: nothing closes it, and nothing needs to. The start-up profile's session was empty, so that Space has no other tab and the profile no open favorite: the page is exactly what an emptied Space keeps. When the user switches to that Space, `ShowSpace` finds the active tab already in it, or `TabToShowIn` returns it, and no second page opens (D4). In another Space of that profile it stays one row in its own Space, as any emptied Space's page does, and `DropNewTabPages` drops it at the next launch.

Closing it at launch was rejected: it would empty that browser's strip and close the start-up profile's browser while Chromium's start-up still holds it.

One difference remains from a Space emptied by hand: the first switch to it doesn't open the command bar, since no page is opened. A runtime test covers the count of pages (tasks 3.5).

### D10. A profile whose session restores after the window shows

*Found while implementing.* With restoring off, when the last Space is a profile's other than the start-up one, `EnsureMember` makes that profile's member with no tab, and `ShowSpaceAtLaunch` finds nothing to show and opens a new tab page with the command bar. Chromium restores that profile's session only afterwards; its browsers reach `ArrangeRestoredWindows`' branch for a later profile, and `TakeIn` hands their tabs to the member through `HandTabsTo`, behind the new tab page.

- `ShowSpaceAtLaunch` remembers the page it leaves the window on (`launch_page_`, `launch_space_`) when it's a clean new tab page in the Space shown.
- After that branch's `TakeIn`s, `ShowTabRestoredAfterLaunch()` on the group's shown member shows `TabToShowAtLaunch(launch_space_)` and closes the page with `CloseLaunchPage`, but only while the page is still the active tab, clean, in the Space the launch showed, the member isn't hidden, and nothing was done in the command bar. Any of those failing means the user moved on: the mark is dropped and nothing switches again. When the tabs that came back are all another Space's, the mark stays for a later restore.
- The command bar. ClairUI already closes it whenever the active tab changes, so no call closes it. What the engine needs is whether the user has typed, moved the selection or deleted a suggestion in it: `-[ClairWindow commandBarIsTouched]`, an addition to `ClairHost.h`. `OpenCommandBarWhenShown` drops its wait for key, and its posted task opens the bar only on the tab that was active when it was posted, so a bar asked for the new tab page never opens on the tab shown in its place.

## Risks / Trade-offs

- [A favorite shows where a new tab page used to, which changes specified behavior] → The delta specs change those scenarios, and the Changie fragment says so.
- [The hook runs for every `CloseContents`] → It returns at once unless the tab is the window's active row; its guards are listed in D7 and each has a runtime test.
- [`page-close-next-tab.patch` touches `unload_controller.cc`, which Chromium is reworking (its `State` enum is recent)] → The patch is one include and one call; a version bump that moves `CloseContents` fails the patch check, not silently.
- [Runtime tests can't be written failing-first on the development machine: they need the branch's engine] → Each test is written with the code it covers, run against the branch's engine with `scripts/run-local.sh` and the probe where a hand check is enough, and in `quality.yml`.
- [An extension can no longer close a window by removing its last tab] → `chrome.windows.remove` still does.
