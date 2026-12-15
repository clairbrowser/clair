# Proposal

## Why

Hovering a pinned tab shows − ("Close and Keep Pinned") only while the tab is selected. On one whose page is open but not selected, it shows × ("Remove Pin"), so closing a page in the background from its row loses the pin. To close it and keep the pin, the user has to select the tab first, or find Close Tab in its menu. Clair copied this from Arc, where × archives the tab.

## What Changes

- **The button follows the page, not the selection.** A pinned tab whose page is open shows −, "Close and Keep Pinned", selected or not. One whose page isn't open shows ×, "Remove Pin".
- **Closing one in the background.** − on a pinned tab that isn't selected closes its page, keeps the row in place, and leaves the window on the tab it shows.
- **The shortcut.** The button's tooltip shows Cmd+W only on the selected pinned tab, the one Cmd+W closes.
- **Pinned splits** follow the same rule: − while their pages are open, × once they're closed.

**Out of scope:** removing an open pinned tab in one click. It takes − and then ×, as it already did for the selected one. Favorites' tiles, which have no hover button, and a folder's − don't change.

## Capabilities

### Modified Capabilities

- `pinned-tabs`: "Closing a pinned tab keeps it pinned" covers every pinned tab whose page is open, and "Removing a pin" only those whose page isn't.
- `split-view`: "The pinned split row" shows − while the split's pages are open and × otherwise.
