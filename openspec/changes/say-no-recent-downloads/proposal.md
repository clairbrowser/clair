## Why

Pointing at the downloads button with nothing to list does nothing, which reads as a broken button. An open list also closes as soon as the pointer goes a point past its top row. A pressed Space switcher item flashes a button's fill, which a compact strip never shows under the pointer.

## What Changes

- With nothing to list, the downloads list opens with "No recent downloads" in place of its rows. An open list whose last download goes says so too, rather than closing.
- 24 points above the top row keep an open list open. Clicks there go to what's under them.
- A press on a Space switcher item adds no fill. In a whole strip, the fill it has under the pointer stays.

Out of scope: listing the download folder's files, as Cra and Arc do, and the wording of the downloads button's tip.

## Capabilities

### Modified Capabilities

- `sidebar`: when the downloads list opens and closes, and how a pressed switcher item looks.

## Impact

`ClairUI` only: `DownloadsListView`, `DownloadsListHover`, `BrowserWindowModel`, `SidebarFooterView`, `SpaceSwitcherItemView`. No engine input changes.
