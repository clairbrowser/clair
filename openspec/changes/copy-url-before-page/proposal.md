## Why

A page that handles Shift+Cmd+C itself, as some web apps do, keeps Clair's Copy URL from running. The Spaces' and the tabs' number shortcuts already come before the page.

## What Changes

- Shift+Cmd+C copies the URL whatever the page does with the key, and the page doesn't receive it.
- With no URL to copy, as on a new tab page, the key still goes to the page.
- A page that holds the keyboard lock in full screen still receives the key.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `browser-window`: Copy URL's shortcut comes before the page.

## Impact

`native/ClairHost.h` (a tag for the menu item) and `clair_native_window.mm`, so a new engine; `MainMenuTitles.swift`; `SpaceShortcutTests` and its page.
