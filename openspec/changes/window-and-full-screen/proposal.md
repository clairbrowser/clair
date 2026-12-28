## Why

The author reviewed how Clair's window and its full screen behave and chose these changes: a hidden sidebar should leave the page the whole screen, the window controls should be reachable wherever macOS reveals its title bar, and the window should be easier to drag, resize and leave.

## What Changes

- In macOS full screen with the sidebar hidden, the page's card fills the screen, and the window controls show in the title bar macOS reveals at the top. Over a page in full screen, that title bar is opaque.
- A second Esc leaves the window's full screen at any time while the first one's notice shows. An Esc the page uses doesn't count.
- The docked sidebar keeps its width in a narrow window; only the page shrinks. The smallest window stays 500 by 300 points.
- A first window opens at 1400 by 880 points, centred.
- The strip that drags the window from the page's top reaches 60 points from the card's top, its toolbar included, and every pane of a split has it.
- A hidden sidebar comes out by itself in a window with no tab, and for the New Space form and the Space's icon picker, without docking.
- The card's shadow is darker and tighter, and the sidebar's edge takes a press 4 points to each side.

## Capabilities

### Modified Capabilities

- `browser-window`: full screen, leaving it with Esc, the window controls there, the first window's size, the page-top strip, and the sidebar in a narrow window.
- `sidebar`: the hidden sidebar in a window with no tab, and how wide the revealed one can be.
- `spaces`: the New Space form and the icon picker with the sidebar hidden.
- `page-toolbar`: where the page-top strip ends under the toolbar.

## Impact

`ClairUI`; the engine's Esc count and `ClairHost.h` (whether the notice still shows); a new patch to Chromium's `window_sizer.cc`. The engine key changes.
