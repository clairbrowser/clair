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

- Pinned and favorited splits, whose two pins hold their two pages, don't change.
- No link between a copy and the pin it came from: the copy is a plain Today tab from the moment it opens.
- No change to the pin store's format.

## Decisions

### D1: The engine makes the copy, in one place

`ClairSplits` gains `CopyOfPinned(tab)`: for a tab bound to a pin with no split record, it duplicates the tab as `-[ClairBrowser duplicateTab:]` does for a pin (Chromium's `DuplicateTabAt`, or `WebContents::Clone` for a tab another window holds), in the background, as the first Today tab of the shown Space, and returns the copy; for any other tab it returns the tab. `SplitTabs`, `SplitWithNewTab`, `ReplacePane`, `OpenPeekInSplit` and `ClairSplits::OpenLink`'s new-tab branch pass each tab through it before making the split.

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

ClairUI: `SplitRows.today`'s pin menus and `SplitChipPage.pin` for a Today split, `PinMenus`' disabled Split with Tab for a pin whose page is in a split and its Separate Tabs branch for a lone pin, `TabList`'s `inSplit` drop rule for a lone pin, and `BrowserWindowModel.highlightedPinTab` with its test, added earlier in this pull request: a lone pin's tab is never a split's pane, so `highlightedTab` is enough again.

### D6: Tests

`FakeBrowser` mirrors D1, D3's restore rule and D4. Unit tests: a split from a pin's tab holds a copy and leaves the pin's tab alone and unsplit; a closed pin stays closed; the split's row place (D2); the pin isn't highlighted and selecting it shows its page alone. Runtime tests (`SplitViewTests`): Option+click in a pinned tab, a favorite dragged onto the page, Split with Tab on a pinned tab, a favorite's Peek opened in a split, Open Link in Split View from a favorite; `RestoreTests`: a saved Today split with a favorite's page comes back separated.

## Risks / Trade-offs

- [A copy loads the page a second time, and a page with unsaved state shows that state only in the pin's page] → This is Duplicate's behaviour, which the user already knows from the pin's menu.
- [Open Link in Split View briefly makes a split with the pin's tab before D3 replaces the pane] → The replacement is posted in the same turn of the run loop as `LeadWith` is today; the runtime test checks the settled state.
- [The engine key changes] → `engine.yml` builds the branch's engine before the pull request is queued.
- [An existing Today split with a pin's page is separated at the first launch] → Its pages both stay open; only the pairing goes.

## Migration Plan

D3's restore rule is the migration; nothing is written to the pin store. Rolling back to an earlier version needs nothing either, as the copies are plain Today tabs.
