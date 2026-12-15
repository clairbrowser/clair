# Proposal

## Why

A closed folder lists only its tabs whose page is open, so reaching any other tab takes a click to open the folder, a click on the tab, and often a third to close the folder again. Dia shows the tabs of a collapsed tab group in a list beside the sidebar while the pointer is over the group, and a click there opens the tab. Clair's folders are Arc's, which has nothing like it, so a closed folder with many tabs is slower to use than Dia's group.

## What Changes

- **A list beside a closed folder.** While the pointer rests on a closed folder's row, a list of the folder's pinned tabs and pinned splits shows beside the sidebar, over the page, as Dia's does for a collapsed tab group (`dia-reference/`). It lists every tab of the folder in order, those already listed under the closed folder too, and marks the active one.
- **Opening a tab from it.** A click on a row shows that tab, loading its page if it isn't open, and closes the list. The folder stays closed, and the tab then lists under it, as any open tab of a closed folder does.
- **Removing a tab from it.** A row under the pointer shows the pinned row's own button, as Dia's rows show a ×: × ("Remove Pin") on a tab whose page isn't open, − ("Close and Keep Pinned") on one whose page is. The list stays open.
- **Staying and going.** The list stays while the pointer moves from the folder's row into it, and goes once the pointer has left both.
- **When it doesn't show:** for an open folder, an empty folder, while a row is dragged, while the folder is renamed, while a menu is open, and when the window isn't key.
- **A revealed sidebar stays.** With the sidebar hidden and revealed beside the window, it stays revealed while the list shows.

**Out of scope:**
- Dia's "New Tab" row at the end of the list: a folder holds pinned tabs only.
- Context menus on the list's rows, and dragging rows out of or into the list. The folder's own row and the sidebar do both.
- Opening the list from the keyboard. The folder still opens with a click or VoiceOver's press.
- A list for an open folder, which Dia doesn't show either.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`: adds "The list beside a closed folder", "Opening a tab from the folder's list", "Buttons on the rows of the folder's list" and "When the folder's list shows and goes".
- `sidebar`: the requirement for a hidden sidebar revealed beside the window keeps it revealed while a folder's list shows.

## Impact

- **`ClairUI` only.** No `ClairHost.h` or engine change, so the engine key stays: the list reads the folder's pins from the `ClairFolder` snapshot and selects a pin through the existing `WindowActions`.
- **New:** a child panel of the browser window with the list, a hover that spans the folder's row and the panel, and the panel's place and size.
- **Changed:** `FolderCell` reports its hover; `BrowserWindowModel.isSidebarPopoverOpen` counts the list, so `SidebarRevealController` keeps the sidebar.
- **Tests:** unit tests for when the list shows, its rows, its place and its layout; a runtime test for hovering a closed folder and opening a tab from the list; a `compare.sh` state.
- **Dia references:** probed on 2026-12-12 in Dia 1.61.0, in `dia-reference/`.
- **Release notes:** a Changie fragment (New).
