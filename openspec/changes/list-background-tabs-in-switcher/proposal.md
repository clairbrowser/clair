# Proposal

## Why

A tab opened in the background isn't in Ctrl+Tab's switcher until the window shows it, so the tab a user just opened is the one the switcher can't reach.

## What Changes

- A new tab that opens in the background joins its window's recent tabs right after the shown tab, the newest first. A quick Ctrl+Tab then shows it. The author chose this place over keeping the previous tab second.
- Tabs restored at launch, imported or opened in another window still join only once the window shows them.
- `ClairHost.h` gains `-[ClairWindow tabDidOpen:]`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-switcher`: adds "Tabs opened in the background" and changes "Choosing a tab".

## Impact

`ClairHost.h` and `clair_space_tabs.{h,mm}`, so a new engine; `RecentTabs` and the window controller in `ClairUI`.
