# Design

## Context

`PinsLogic` decides each menu as groups of items (`todayMenu`, `pinnedMenu`, `favoriteMenu`, `splitMenu`, `selectionMenu`, `folderMenu`), and five builders turn those into `MenuBuilder` entries with their actions. The order is data in one place, so moving items is small. What isn't: Move to Space's submenu is built separately in each builder that has it, `MenuBuilder` has neither a heading nor an icon on a submenu, and a selection has no command that removes.

The host already does everything needed: `removePin` removes a pin or a pinned split and closes its pages, `deleteFolder` deletes a folder with its contents, and `movePin(_:toFavoritesAt:)` and `favorite(tab:at:)` make favorites. See `proposal.md` for the menus and the reasons.

## Goals / Non-Goals

**Goals:**

- One place that builds Move to ›, so its order and icon can't differ between menus.
- Every order testable without a view, as now.

**Non-Goals:**

- Changing the page's own context menu or the split button's menu.
- Letting the user arrange the menus.

## Decisions

**Move to › is one builder.** It takes an action for Favorites, or none for a folder and a selection with one, and the Spaces to list, and returns the submenu's entries: Favorites, a divider when there are Spaces, then the Spaces. `PinsLogic` leaves the item out when both are missing. The Tabs menu's submenu is filled as it opens and validated by AppKit, so it keeps its own items, but takes what to list, and in what order, from the same function. The alternative, adding Favorites to each of the copies, is less code to touch now but lets them drift.

**Favorites' star is an SF Symbol, `star`,** set as the menu item's image and marked visible on macOS 27, which hides menu images unless they ask, as favicons in menus already are. The Spaces keep their emoji in their titles, as in every other menu that lists them. If the star's column pushes only Favorites' title in, the Spaces' titles are lined up with it. That is checked on screen, not assumed.

**The "Tabs" heading copies Dia's.** `docs/reference/dia.md` ("Split view") has its measurements: 11 pt, bold or semibold, light grey, its leading edge on the icons' column. That is how `NSMenuItem.sectionHeader` is meant to look, and the split button's "Split with Tab" heading already is one, so that is tried first and measured beside Dia's numbers. If macOS draws it differently, the heading is a disabled item with an attributed title in Dia's font and colour. A plain disabled item won't do: it is drawn at 13 pt, as a command that could be chosen at another time.

**A page's title is cut by characters, in the logic.** The first 25 user-visible characters, without a space left at the end, then "…". The limit is the author's. It applies to the page submenus of a split's menu only, not to Split with Tab ›, which wasn't asked for. AppKit's own truncation works by width, so it can't give 25 characters.

**Remove is one selection command.** `SelectionCommand` gets `remove`, which both Remove Pins and Remove send, and loses `unpin`. It runs over the rows in the list's order: `deleteFolder` for a folder, `removePin` for a pin or a pinned split, and close for a Today tab or split. A row inside a selected folder goes with its folder, as in a drag.

**The dialog comes before the selection ends.** Every other command ends the selection as it runs. Remove, when a selected folder holds a tab, first shows the dialog and ends the selection only on Remove, so that Cancel leaves the rows selected. It keeps the rows' identifiers from when the dialog opened and skips any that have gone since, so a tab selected meanwhile is never removed.

**Pinned menus don't depend on whether a page is open,** except that Mute is disabled. Without Close Tab and Close Split View there is nothing left to hide, so `isOpen` and `isShown` leave the functions that no longer read them.

## Risks / Trade-offs

- **[Remove Pin sits where Close Tab was, last in a pinned tab's menu]** → A pin removed by habit comes back with Restore Last Closed Tab, in its place and folder. No dialog is added, since the × has none.
- **[A pinned page that's open but not shown has no close item]** → Named in the proposal. Close Tab can come back beside Remove Pin without changing anything else here.
- **[Unpinning several tabs is by dragging only]** → As above: Unpin Tabs could return to the last group.
- **[Runtime tests choose items by title]** → Those that choose Pin to Favorites or Move to Space in a row's menu go through one helper that opens Move to ›. Those that choose Tabs › Pin to Favorites go through the same submenu in the menu bar.
