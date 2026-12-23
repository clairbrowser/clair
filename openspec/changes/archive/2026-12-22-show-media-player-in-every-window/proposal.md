# Proposal

## Why

A tab's player card shows only in the window that holds the tab. With a second window open, pausing or skipping what the first one plays means going back to it. The player is most useful when it is in whichever window the user is in.

## What Changes

- Every regular window shows the player cards of every regular tab that plays or is paused, whatever window holds it and whatever Space or profile it is in, in the same order.
- As today, a window has no card for a tab it shows. The other windows do.
- "Back to Tab" shows the tab in the window that was clicked, switching to its Space. If another window was showing the tab, that window keeps a faded still of it, as when its row is selected.
- A card dismissed in one window goes from every window.
- Incognito and guest windows stay as they are: each has cards for its own tabs alone, and no other window shows them.

Not in this change: a mark on a card for the window or Space its tab is in, and any change to how cards look.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `media-player`: which windows show a tab's card, going back to a tab another window holds, and dismissing.

## Impact

- `native/ClairUI`: `MediaPlayerLogic.swift`, `SpacesModel`, and what `BrowserWindowController` tells the cards. No view changes.
- `native/ClairUITests`: `MediaPlayerLogicTests`.
- No engine change: `ClairHost.h` already reaches a tab in any window.
- A Changie fragment, since the change is user-facing.
