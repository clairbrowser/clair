# Arc's sidebar multi-selection: reference screenshots and findings

Probed on 2026-12-20 in Arc 1.174.1 with `tests/probe/`, at 2 px per point, Light Mode, in a Space made for the probe, "probe", with tabs titled "Tab A" to "Tab M". Clicks with Cmd or Shift held and right clicks came from `build/probe/bin/mouse click|rightclick <x> <y> [cmd|shift]`, drags from `build/probe/bin/drag`, and the tabs' order and sections after each step from Arc's AppleScript dictionary (`title` and `location` of the Space's tabs).

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| selection.jpg | "Tab A" active, with its white pill; "Tab B" and "Tab C" Cmd+clicked, with a grey fill. |
| shift-range.jpg | "Tab B" clicked, then "Tab E" Shift+clicked: B to E. |
| press-held-on-selected-row.jpg | The button held down on "Tab B", selected but not active: "Tab A" is still active and the selection is as it was. On release "Tab B" became active, alone. |
| drag-between-today-tabs.jpg | A, C and E dragged by C's row: one pill with the active tab's title, a second pill's edge under it, and a red count, 3, at its top-leading corner. The rows stay in place, and the insertion line shows between F and G. |
| drag-over-space-header.jpg | The same kind of drag over the Space header: the accent band covers it. |
| dropped-in-pinned-section.jpg | C, A and E, in that order in the list, dropped above the divider: pinned in that order. |
| menu-today-tabs.jpg | The menu of two Today tabs. |
| menu-pinned-tabs.jpg | The menu of two pinned tabs: it ends with Remove Pins. |
| menu-with-folder.jpg | The menu of a folder, a pinned tab and a Today tab. |
| drag-with-folder-over-today.jpg | That selection dragged below the last Today tab: no insertion line. Dropped there, nothing moved. |

## Selecting

- **Cmd+click** adds a row to the selection, or takes it out. The active tab stays active.
- **The active tab** counts as selected: with two rows Cmd+clicked, the menu says "Share 3 Items…" and a drag counts 3.
- **Shift+click** selects from an anchor to the row clicked. The anchor is the active tab's row at first, and then the row last added with Cmd+click. A second Shift+click replaces the first one's range, and rows picked with Cmd stay.
- **Cmd+click on the active tab's row,** as the author reports it, not probed here: with one other row selected, the active tab leaves the selection and the other row's tab becomes active; with more than one other selected, nothing happens. Clair does nothing in both cases.
- **Favorites** can't be selected with others, as the author reports it, not probed here.
- **A folder** can be Cmd+clicked into a selection with pinned tabs and Today tabs.
- **A selected row** has a grey fill. Whether it's exactly the hover's wasn't measured.
- **A press on a selected row that isn't active** does nothing while the button is down. On release, the row's tab is active and nothing else is selected.
- **A press on a row outside the selection** makes its tab active on the press, and nothing else is selected.
- **A click on the sidebar's empty space** clears the selection. Esc doesn't.
- **Cmd+click on "New Tab"** opens the command bar, as a click does.

## Dragging

- **A press on a row outside the selection, dragged,** drags that row alone.
- **Dropped among Today tabs,** the selection lands together, in the reverse of its order in the list: A, C, E became E, C, A, and D, F, E, picked in the order D, E, F, became E, F, D. Clair keeps the list's order instead.
- **Dropped in the pinned section,** above the divider of a Space with no pinned tabs, the tabs were pinned in the list's order.
- **A selection with a folder in it** dropped below the last Today tab moved nothing, not even its tabs.
- **After a drop** nothing is selected but the active tab.

## Menus

A right click on a selected row opens the selection's menu. A right click on a row outside the selection opens that row's own menu.

| Selection | Items |
|---|---|
| Today tabs | Copy Links, Share N Items… / Change Icon… and Mute, both disabled / Open in Split View, Duplicate, Move to ›, New Folder with N Items / Archive Tabs, Archive Tabs Below (disabled) |
| Pinned tabs | The same, ending with Remove Pins in place of the two Archive items |
| With a folder | Copy Links, Share N Items… / Open in Split View (disabled), Move to ›, New Folder with N Items / Delete |

- **Open in Split View** was enabled with four Today tabs selected too. It wasn't chosen.
- **Move to ›** lists every Space, with a tick on the one shown.
- **New Folder with 2 Items,** on two Today tabs, made an open folder "Untitled" at the end of the pinned section, its name selected for editing, with the two tabs in it in the list's order. Nothing was selected afterwards but the active tab.

## Closing

- **Cmd+W** with two rows selected closed both.
- **The × of a selected row** under the pointer closed that tab alone. The others stayed selected.

## Not probed

- **A middle click on a selected row.** The author's middle button is taken by macOS.
- **Archive Tabs, Remove Pins, Delete, Duplicate and Open in Split View** on a selection.
- **A drop on the favorites, on the page, or on a tab's row to make a split.**
- **A selection as the active tab changes from the keyboard,** or the Space does.
