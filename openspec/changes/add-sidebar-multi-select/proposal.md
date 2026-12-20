# Proposal

## Why

Clair's sidebar acts on one row at a time: moving five tabs into a folder takes five drags, and closing them five clicks. Arc selects several rows with Cmd+click and Shift+click, drags them together and gives the selection its own menu. Arc was probed on 2026-12-20 (`arc-reference/`), and this change follows it, but for the order of a drop among Today tabs, which Arc reverses.

## What Changes

- **Selecting several rows.** Cmd+click adds a row of the tab list to the selection or takes it out, and Shift+click selects a range. Today tabs, pinned tabs, split rows and folders can be selected. The active tab stays active and counts as selected.
- **A selected row's look:** a fill of its own, darker than that of a row under the pointer, as in Arc, while the active tab keeps its own.
- **A press on a selected row** waits for the release before it makes the row's tab active, so that the press can start a drag of the whole selection.
- **Dragging the selection.** A drag from a selected row carries every selected row, as one pill with a count. Dropped between rows, into a folder, on the Space header or on the favorites, they land together in the list's order: pinned, unpinned or made favorites as a single row dropped there would be.
- **Places that take one row only.** A selection makes no split, on a tab's row or on the page, and a selection with a folder in it drops only where a folder can go.
- **The selection's menu.** A right click on a selected row offers Copy Links, Duplicate, Pin Tabs or Unpin Tabs, Pin to Favorites, Move to Space ›, New Folder with N Items, Mute or Unmute and Close Tabs, as far as each applies to what's selected. A row outside the selection keeps its own menu.
- **Closing.** Cmd+W closes every selected tab. A row's × and a middle click still act on that row alone.
- **Clearing.** A click on another row or on the sidebar's empty space, a drop, a command from the selection's menu, another active tab and another Space each leave nothing selected but the active tab.

**Out of scope:**
- Selecting favorites, and the rows of a closed folder's popover.
- Open in Split View for a selection. Split with Tab › stays on a single row's menu.
- Arc's Share N Items…, Change Icon… and Archive Tabs Below for a selection.
- Selecting from the keyboard alone (Shift+arrows, Cmd+A in the sidebar).
- Dragging a selection to another window.
- Keeping the selection across launches, or sharing it between windows.

## Capabilities

### New Capabilities

- `tab-selection`: selecting several rows of the sidebar's tab list, how the selection looks and ends, dragging it, its menu and closing it.

### Modified Capabilities

- `sidebar`: "Selecting on the press" gains its exceptions: a press with Cmd or Shift held, and a press on a selected row.

## Impact

- **`ClairHost.h` gains one call,** so the engine key changes and the branch needs an engine build: Cmd+W is Chromium's command, dispatched in the engine, which now asks the window first whether it closes a selection (`design.md`, D7). Nothing else in the contract changes.
- **The rest is `ClairUI`.** The selection is the window's own state, and a drop or a menu command on it is the existing calls for each row, made in one turn (`design.md`, D5). Task 1.1 checks that before anything is built on it.
- **Changed:** `TabListPress` and `TabListTable` (the modifiers, the deferred press, the drag of several rows and its image), `SidebarDragItem` and its drop targets, the favorites' and the Space header's drops, the page's drop zones, `BrowserWindowModel`, the rows' cells and their menus, and, in the engine's overlay, Close Tab's command.
- **Text:** Copy Links, Pin Tabs, Unpin Tabs, Close Tabs and "New Folder with N Items", with English's plural forms.
- **The probe:** `tests/probe/tools/mouse.swift` clicks with modifiers held and right-clicks, and reports where the pointer is.
- **Tests:** unit tests for the selection's rules, the press, the drop plans and the menus; runtime tests for a drag of several rows and for the menu's commands; `compare.sh` states.
- **Release notes:** a Changie fragment (New).
