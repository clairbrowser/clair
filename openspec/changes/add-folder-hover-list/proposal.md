# Proposal

## Why

A closed folder lists only a few of its tabs (`tab-folders`, "What a closed folder lists"), so reaching another takes a click to open the folder, a click on the tab, and often a third to close the folder again. Arc shows a popover beside a closed folder under the pointer, with a search field over the folder's tabs, and a click there shows the tab. Clair's folders are Arc's but lack it, so a closed folder with many tabs, or with folders in it, is slower to use than Arc's.

This change was first planned from Dia's list for a collapsed tab group, on the belief that Arc had nothing like it. Arc was probed on 2026-12-15, and the plan now follows it (`arc-reference/`).

## What Changes

- **A popover beside a closed folder.** While the pointer rests on a closed folder's row, a popover shows beside the sidebar, over the page: a field, "Search Docs…", over the folder's tabs. It lists every tab in the folder, at any depth, with no rows for the folders in it and a row for each page of a split. The most recently shown come first, each with the time since.
- **Searching.** The field has the keyboard as the popover shows. Typing keeps the tabs whose name, title or URL holds the text.
- **Choosing a tab.** Up, Down and Return, or a click, show the tab, loading its page if it isn't open, and close the popover. The folder stays closed and lists the tab.
- **Staying and going.** The popover goes once the pointer has left the row and the popover, unless something is typed: then it stays until Esc, a click outside it or a choice.
- **Copy Link** in a row's menu.
- **When it doesn't show:** for an open folder, one without tabs, while a row is dragged, while the folder is renamed, while a menu is open, and when the window isn't key.
- **A revealed sidebar stays** while the popover shows.
- **When a pinned tab was last shown** is kept across launches, for the order and the times.

**Out of scope:**
- Buttons on the popover's rows (the first plan had × and −), and dragging rows: Arc has neither.
- Opening the popover from the keyboard. The folder still opens with a click or VoiceOver's press.
- A popover for an open folder.
- Arc's emoji in "No tabs matching that search".

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`: adds "The popover beside a closed folder", "The popover's tabs", "The popover's place and size", "Searching a folder", "Choosing a tab in the popover", "When the popover shows" and "When the popover goes".
- `sidebar`: the requirement for a hidden sidebar revealed beside the window keeps it revealed while a folder's popover shows.

## Impact

- **Engine and `ClairHost.h`:** when a pinned tab was last shown is saved, and `ClairPin` gains it. The engine key changes, so the branch needs an engine build. Building this with `nest-tab-folders` would need only one.
- **`ClairUI`:** a new child panel with the field and the list, and a controller for when it shows. `FolderCell` reports its hover, and `BrowserWindowModel.isSidebarPopoverOpen` counts the popover.
- **`nest-tab-folders`:** either can land first. The popover reads a folder at any depth, so without nested folders it lists the folder's own tabs.
- **Text:** "Search <folder>…" and "No tabs matching that search". The times come from macOS, in Clair's language.
- **Tests:** unit tests for the list, the search, the times, the place and when it shows; runtime tests for searching, choosing and the saved times; a `compare.sh` state.
- **Release notes:** a Changie fragment (New).
