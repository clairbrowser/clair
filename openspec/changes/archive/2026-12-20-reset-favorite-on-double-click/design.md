# Design

## Context

Today (`native/ClairUI/FavoriteTileView.swift`, `FavoritesView.swift`):

- `FavoriteTileView` takes its own presses: `mouseDown` remembers where the press started, `mouseDragged` past the drag threshold starts a drag, and `mouseUp` inside the tile calls `Content.open`. It never reads the event's `clickCount`, so each click of a double-click opens the favorite again, which does nothing more.
- `FavoritesView.content(of:highlighted:)` builds each tile's `Content`, with `open` calling `actions.openPin(_:)` for a favorite and `SplitRows.open` for a favorited split.
- Back to Pinned URL is `actions.returnToPinnedURL(_:)`, which `BrowserWindowController` passes to `model.spaces.returnToPinnedURL(_:)` and the host. The host's `ReturnToPinnedURL` loads the pinned URL in the bound tab whatever it shows, so a call while the tab is at its pinned URL reloads it.
- `PinsLogic.isNavigatedAway(_:)` says whether a pin's page is open at another URL than its pinned URL. A tab just opened, with nothing committed yet, counts as at its pinned URL (`ClairSpaceTabs::IsAtPinnedURL`).

## Goals / Non-Goals

**Goals:**

- A double-click on a favorite's tile does what Back to Pinned URL does, when the menu would offer it enabled.

**Non-Goals:**

- A double-click on a pinned tab's row, which renames it (`tab-names`).
- A double-click on a favorited split's tile, or on one of its chips: a favorited split has no Back to Pinned URL.
- Any change to `ClairHost.h` or the engine.

## Decisions

### D1: The tile acts on the second click's release

`FavoriteTileView.mouseUp` reads the event's `clickCount`. The first click opens the favorite, as now. On a release with a `clickCount` of 2, inside the tile and with no drag started, it calls `Content.goBack` after `open`. A third click, and any later, does nothing more: the page is already going back. A Control-click's menu sets no press, so it never counts.

The release, not the press: the tile already acts on releases, so a press that becomes a drag never goes back, and the second click's release also opens it, which then does nothing more, as before.

*Alternatives:* `mouseDown` with `clickCount == 2` (a second press that turns into a drag would send the page back as it lifted); a delay to tell one click from two, as Finder does (the first click would wait for the double-click interval, where Arc selects at once).

### D2: `Content.goBack` checks the pin when it's called

`FavoriteTileView.Content` gains `goBack: (() -> Void)?`, nil for a favorited split. For a favorite, `FavoritesView` gives a closure that reads the pin again from `model.spaces` and calls `actions.returnToPinnedURL(_:)` only if `PinsLogic.isNavigatedAway` holds for it then.

It reads the pin when called because the `Content` the tile holds is the one from before the first click: the first click may have opened the page, or the model may not have caught up with a navigation. Checking guards against the host's reload of a page at its pinned URL, so a double-click on a favorite at its pinned URL, or one not open, only selects it.

*Alternatives:* a `goBack` set only when the tile's content was built navigated away (stale between the clicks, as above); checking in the host's `ReturnToPinnedURL` (it would change the menu command's behaviour too, and the engine key, for no gain).

## Risks / Trade-offs

- [The double-click interval is the system's] → a slow second click is two single clicks and doesn't go back. That is what any double-click in macOS does.
- [Arc's behaviour is the owner's description, not a recording] → it matches the menu command Clair already has; a probe of Arc can confirm it later without changing the design.
