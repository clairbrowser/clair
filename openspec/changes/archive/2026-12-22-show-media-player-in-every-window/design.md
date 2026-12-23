# Design

## Context

`add-sidebar-media-player` D3 gave a tab's card to the window that holds the tab. Each window kept its own list of tabs with media, their order and their dismissals, and a browser swapped in for another profile's took the list of the one it replaced.

Every window already hears of every tab's changes (`SpacesModelListener`), and a regular window already lists every Space's tabs, pins and favorites (`BrowserWindowController.switcherTabs`). Playing, pausing and changing track act on a tab in whichever window holds it.

## Goals / Non-Goals

**Goals:**
- The same cards, in the same order, in every regular window that doesn't show the tab.
- Nothing about an incognito or guest tab in another window.

**Non-Goals:**
- Telling cards of different windows apart.

## Decisions

### D1. The regular windows share one list of tabs with media

`MediaTabs` holds the tabs with media, when each last started playing and which cards were dismissed. `SpacesModel`, which is app-wide, has the regular windows' one; an incognito or guest window makes its own. Each window's `MediaPlayerState` takes from it the tabs the window doesn't show.

A regular window covers a tab whose Space is one of the user's, or that has none, as a favorite's. An incognito or guest tab's Space is a private one, so it never gets in. An incognito or guest window covers the tabs its own browser holds.

*Alternative:* leave each window its own list and widen what it takes. Rejected: a window opened later wouldn't know the order, and a dismissal would have to be sent from window to window.

This replaces the rule in `add-sidebar-media-player` D3 that the tab's window decides, and its hand-over of cards on a swap.

### D2. Back to Tab stays in the window

The card calls `-[ClairBrowser showTab:]`, as before. It takes a tab from another window of the same profile, switches to the tab's Space, and goes through the window group for another profile's (`add-tab-switcher-and-tabs-menu` D4), so no other window comes forward. A window that was showing the tab keeps a still (`share-tabs-across-windows` D2) and, no longer showing the live page, gets a card for it.

Muting still goes to the browser that holds the tab, since `-[ClairBrowser setMuted:forTab:]` only reaches its own profile's.

*Alternative:* bring the holding window forward. Rejected by the author: the user should stay in the window they're in.

### D3. A dismissal ends when a window leaves the tab

A dismissed card used to come back as its tab was shown, which no one saw while one window had it. With several, it would come back in the others while the first still showed the tab, so it now ends when a window that showed the tab shows another. Swapping in another profile's browser counts as leaving, and a browser that is swapped out ends no dismissal until its window is key again: it isn't on screen, whatever tab it changes to.

## Risks / Trade-offs

- **Going back to a tab that another window shows takes it from there.** → That is how tabs are shared between windows everywhere else in Clair.
