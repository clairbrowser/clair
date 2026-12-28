## Why

A Peek is quick to open and leave, but some of its moments are rough. Its page vanishes from the card as it closes, a Peek becomes a tab with no sign that it was the same page, its buttons only darken under the pointer, and Confirm flashes up on every Esc a page uses for itself. A link that asks for a new tab leaves a pinned tab or favorite for a tab of its own, although a preview is what a Peek is for, and Option+click does nothing special inside one.

## What Changes

- A closing Peek shrinks as a picture of its card, with its page and toolbar. An expanded one has its size at once, then swells slightly and settles.
- The round buttons are white, or black with a little of the accent colour in Dark Mode; they rise under the pointer and shrink while pressed. They're half a point smaller.
- Confirm shows half a second after an Esc the page hasn't handed back, and a second Esc before then closes the Peek. Close itself widens and reddens into it, and keeps its tooltip.
- Option+clicking a link in a Peek closes the Peek and opens the link in Split View with the tab under it.
- A link with `target="_blank"`, and `window.open()` after a click, open in a Peek from a pinned tab or favorite, even to the same site.

## Capabilities

### Modified Capabilities

- `peek`: its buttons, its animations, Confirm, the links inside it, and which links of pinned tabs and favorites open one.
- `split-view`: Option+click inside a Peek, and the link status there.

## Impact

- `ClairUI`: `PeekViews.swift`, `PageCardView.swift`, `BrowserWindowController`, `SplitLogic`.
- The engine: `clair_peeks`, `clair_splits`, `clair_window_hooks`, `clair_pinned_link_throttle`, and `ClairHost.h`, which gains `-[ClairWindow peekWillClose:picture:]`. It needs a new engine.
