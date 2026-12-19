# Design

## Context

See `proposal.md` for the motivation. This replaces what `add-split-view` decided for a pin's page in a Today split (its design, "A Today split holding a pin-bound tab", and D6, D9, D10 where they mention it).

Today a Clair split is a Chromium split of two tabs in the window's strip (`ClairSplits`). A pinned tab's or favorite's page is an ordinary tab bound to its pin (`ClairSpaceTabs::PinOf`), so splitting it puts the bound tab itself in the split. Code in several places then copes with a bound tab in a Today split: the split's row is listed through its partner, Split with Tab is disabled on the pin, its pane closes as Close and Keep Pinned, a restore after the last window closed drops the pin's pane, and ClairUI's split row gives the pin's chip the pin's menu.

Splits are made through these entry points:

- `ClairBrowserWindow::SplitTabs`, `SplitWithNewTab`, `ReplacePane` and `OpenPeekInSplit`, called from `ClairBrowser` (`clair_browser_bridge.mm`) with tab IDs;
- `ClairSplits::OpenLink`, for Option+click;
- Chromium's own `RenderViewContextMenu::OpenLinkInSplitView`, which calls `TabStripModel::AddToNewSplit` and reaches `ClairSplits::OnSplitTabChanged` as `kNewSplitTabAdded`;
- session restore and tab restore, which also reach `OnSplitTabChanged`.

For a pin dragged or chosen in the sidebar while its page is closed, ClairUI opens the pin first (`whenPinOpens`, `pendingPinSplit`) and splits once its tab exists.

## Goals / Non-Goals

**Goals:**

- One rule the engine keeps: a tab bound to a pin that isn't in a pinned split is never in a Chromium split.
- A closed pin stays closed when a split is made with it.
- Less code than today: the cases for a bound tab in a Today split go, in the engine and in ClairUI.

**Non-Goals:**

- Pinned and favorited splits keep their two pins and pages; only their row's menu and middle-click change.
- Arc's other menu items (Share Split View…, Add Tab…, Convert to Vertical Split View, Change Icon…, Archive) aren't taken.
- No link between a copy and the pin it came from: the copy is a plain Today tab from the moment it opens.
- No change to the pin store's format.

## Decisions

### D1: The engine makes the copy, in one place

`ClairSplits` gains `CopyOfPinned(tab)`: for any tab bound to a pin, a pinned or favorited split's page included, it duplicates the tab as `-[ClairBrowser duplicateTab:]` does for a pin (Chromium's `DuplicateTabAt`, or `WebContents::Clone` for a tab another window holds), in the background, as the first Today tab of the shown Space, and returns the copy; for any other tab it returns the tab. `SplitTabs`, `SplitWithNewTab`, `ReplacePane`, `OpenPeekInSplit` and `ClairSplits::OpenLink`'s new-tab branch pass each tab through it before making the split.

As built, the entry points never get a page that's already a pane, so a pinned or favorited split's page reaches `CopyOfPinned` only when it's open apart from its partner. D3's check of a split Chromium made spares only a pane whose partner's pin shares its nonempty split record (`ClairSplits::IsLonePinnedPage`). The copy joins the Space of the Today tab it splits with when that's another (`ClairSplits::PlaceBeside`).

Why here and not in ClairUI: Option+click, Open Link in Split View and Peek's button never pass through ClairUI with a choice to make, and the rule has to hold for all of them. ClairUI keeps passing the IDs it has.

Alternative considered: move the pin's page into the split and unbind the pin. The author chose the copy: the pin keeps its page and its state.

### D2: Where the split's row goes

A split of a copy and an existing Today tab takes the Today tab's place: the copy moves beside it (`MoveTabBeside`) before `Make`. A split of a copy and a new tab (Option+click, New Tab, a Peek's page) is the first Today row, where the copy already is. This is what `SplitWithNewPage` and `MakeWithNewTab` do today for a pin, with the copy in the pin's place.

### D3: A split Chromium makes by itself, and one an earlier version saved

`OnSplitTabChanged(kAdded)` checks the split's panes whenever `ClairSplits` didn't make it. If one is bound to a pin with no split record:

- during session restore or tab restore, it posts `Separate`: the Today tab stays in the split's place and the page stays with its pin. This is the rule "Splits after a relaunch" already had for the last window, now for every restore, and it migrates existing sessions.
- otherwise (Open Link in Split View), it posts a replacement of that pane by its copy, through the same code as `Replace`, without listing the bound tab as a row below.

Alternative considered: patch `RenderViewContextMenu::OpenLinkInSplitView` to call Clair. The observer already handles this path for pane order (`LeadWith`), so it costs no patch.

### D4: One host method for a pin from the sidebar

`ClairBrowser` gains:

```objc
// Opens a copy of the pin's page as a background Today tab, first in the
// shown Space: a duplicate of its page, or its pinned URL while it has
// none. Returns the copy's tab, or ClairTabIDNone.
- (ClairTabID)openCopyOfPin:(ClairPinID)pinID NS_SWIFT_NAME(openCopy(ofPin:));
```

ClairUI's three paths that start from a pin (a pin dropped on the page or a pane, a pin dropped on a row or a tab dropped on a pin's row, and the pin's Split with Tab ›) call it and pass the returned tab to the existing split calls. `whenPinOpens`, `pendingPinSplit` and `finishPendingPinSplit` go. For an open pin the result is the same as D1; calling it in ClairUI for both keeps one path.

Alternative considered: keep opening a closed pin first and let D1 copy it. That leaves the pin's page open in the background after every such split, which the spec rules out.

### D5: What goes

Engine: `MakeWithNewTab`'s and `SplitWithNewPage`'s pin cases, `Replace`'s check that the replaced pane isn't bound, the `whole_split` check when moving a tab to a Space, the refusal to pin a split with a bound pane, `RowIndex`'s and `KeepSplitName`'s notes on a bound tab in a Today split, the pane close as Close and Keep Pinned for a lone pin, and the last-window restore's handling of such a split. `LeavesFavorite` keeps `!active->IsSplit()`, which now only means a favorited split.

As built, these stay, their notes reworded: `Replace`'s check that the replaced pane isn't bound, the `whole_split` check when moving a tab to a Space (`clair_space_tabs.mm`), the refusal to pin a split whose partner is bound, and auto-close's. A Today tab dropped on a pane of a shown pinned split still leaves that split's other page in a Chromium split with a Today tab, and these keep that page with its pin: `Replace` doesn't list a bound pane below the split, and the others don't move, pin or close it as a Today tab.

ClairUI: `SplitRows.today`'s pin menus and `SplitChipPage.pin` for a Today split, `PinMenus`' disabled Split with Tab for a pin whose page is in a split and its Separate Tabs branch for a lone pin, `TabList`'s `inSplit` drop rule for a lone pin, and `BrowserWindowModel.highlightedPinTab` with its test, added earlier in this pull request: a lone pin's tab is never a split's pane, so `highlightedTab` is enough again.

### D6: Tests

`FakeBrowser` mirrors D1, D3's restore rule, D4 and D9. Unit tests: a split from a pin's tab holds a copy and leaves the pin's tab alone and unsplit; a closed pin stays closed; the split's row place (D2); the pin isn't highlighted and selecting it shows its page alone. Runtime tests (`SplitViewTests`): Option+click in a pinned tab, a favorite dragged onto the page, Split with Tab on a pinned tab, a favorite's Peek opened in a split, Open Link in Split View from a favorite; `RestoreTests`: a saved Today split with a favorite's page comes back separated. For D7 to D9, unit tests of `PinsLogic.splitMenu` for each kind of split, of the row's button by selection, and of the middle-click; runtime tests of the menu's Close Split View, Duplicate and Rename…, and of a page's Copy Link.

### D7: The row's buttons

`SplitRows.today` gives `SplitCell.Content` the row button `.closeSplit` and no `onChipClose` while the split isn't selected, and the reverse while it is; `SplitCell` already shows whichever it's given. The row button narrows the trailing chip as a pinned split's does. `onMiddleClick`, which `NamedSplitCell` has, comes to `SplitCell` too and closes the split (`closeSplit(of:)`) for every kind of split row; the chips' own middle-click goes.

### D8: One menu builder

`PinsLogic.splitMenu(kind:isOpen:canPin:canMoveToSpace:pages:)` returns the groups the spec lists, for a Today, pinned or favorited split, with a `.page(index)` entry per page whose submenu is `[copyLink, duplicate, mute]`. `SplitMenus.items` turns it into `MenuBuilder` entries, calling the actions that exist: `pin(tab:)`, `pinToFavorites(tab:)`, the pin store's unpin and remove, `separateSplit(of:)` or `separatePinnedSplit`, `moveTab` or `movePin`, `beginRenaming` with the split's row, `closeSplit(of:)`, `closeTabs(below:)`, and for a page `copyLink`, `duplicate` and `setMuted`. `SplitCell.Content.menuItems` loses its chip index, and `SplitRows.today`, `SplitRows.pinned`, `NamedSplitCell` and `FavoritesView`'s split tile all use it. `todayMenu`, `pinnedMenu` and `favoriteMenu` lose `inSplit`.

Alternative considered: keep the chip menus and add group items. The author wants Arc's single menu.

### D9: Duplicating a split

`ClairBrowser` gains `-duplicateSplitOfTab:` and, for a pinned or favorited split whose pages may be closed, `-duplicatePinnedSplit:`. The engine duplicates each open page as `duplicateTab:` does, opens a closed page's pinned URL, places the two as D2 says, and calls `ClairSplits::Make` with the source's ratio, focusing the pane that corresponds to the focused one. Done in the engine because the two copies and the split must appear as one row at once; from ClairUI, two `duplicate` calls and a `split` would show three states.

### D10: The menu's Close

Close Tab in a split chip's menu does nothing today, by the author's report. ClairUI passes the chip's tab straight to `-closeTab:`, so the cause isn't visible from there. Before the item is replaced, the fault is reproduced in the test copy and traced in the engine, so that Close Split View doesn't sit on the same fault; what it was goes in the pull request.

Outcome: the fault didn't reproduce on main's engine with the probe. Close Tab in the menu of either chip of a Today split, shown or not, and of a pinned tab's chip in a Today split, each closed its page; with the author's agreement, nothing more was traced. Close Split View, on `CloseSplit`, is covered by the runtime suite.

## Risks / Trade-offs

- [A copy loads the page a second time, and a page with unsaved state shows that state only in the pin's page] → This is Duplicate's behaviour, which the user already knows from the pin's menu.
- [Open Link in Split View briefly makes a split with the pin's tab before D3 replaces the pane] → The replacement is posted in the same turn of the run loop as `LeadWith` is today; the runtime test checks the settled state.
- [The per-tab pin items go from a split's menu: one page of a split can no longer be pinned by itself from there] → Separate Tabs first, as in Arc.
- [The engine key changes] → `engine.yml` builds the branch's engine before the pull request is queued.
- [An existing Today split with a pin's page is separated at the first launch] → Its pages both stay open; only the pairing goes.

## Migration Plan

D3's restore rule is the migration; nothing is written to the pin store. Rolling back to an earlier version needs nothing either, as the copies are plain Today tabs.
