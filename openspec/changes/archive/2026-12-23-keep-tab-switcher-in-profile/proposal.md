# Proposal

## Why

Ctrl+Tab lists the window's recent tabs of every profile, so after switching from a personal Space to a work one, a quick Ctrl+Tab goes back to a personal tab and takes the window to the other profile. Arc's Ctrl+Tab stays in the profile the window shows.

## What Changes

- Ctrl+Tab and Ctrl+Shift+Tab cycle only through the recent tabs of the profile of the Space the window shows: its favorites, and the tabs and pinned tabs of every Space that uses it.
- Each profile's order is kept while the window shows another, so coming back finds it as it was.
- With one recent tab in the profile, Ctrl+Tab does nothing, whatever other profiles hold.

Not in this change: how the switcher looks, its keys, and incognito and guest windows, which only ever list their own tabs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-switcher`: which of the window's tabs are its recent tabs.

## Impact

- `native/ClairUI`: `BrowserWindowController+Switcher.swift`, and the profile swap in `BrowserWindowController.swift`.
- `native/ClairUITests`: `TabSwitcherTests`.
- No engine change.
- A Changie fragment, since the change is user-facing.
