# Arc's tab list: measurements

Probed on 2026-12-01 in Arc 1.174.2 with `tests/probe/`, in Light Mode, in a 971 × 976 pt window with a 228 pt sidebar. Recordings are at 60 fps and 2 px per point (`record.sh`); drags and presses use the mouse's own events (`build/probe/bin/drag`), and the drop feedback at each place comes from its `shots:` option. Positions are in points.

Keep these screenshots. They move with the change when it's archived.

The list is an `NSOutlineView` as wide as the sidebar (228 pt), in a scroll view that reaches from the Space header down to the footer, whatever the number of rows.

## A folder opening and closing

Measured on the row below the folder's tabs, a folder of four tabs (164 pt), as the share of the way moved after each frame.

| After | Opening | Closing |
|---|---|---|
| 17 ms | 22% | 6% |
| 50 ms | 45% | |
| 67 ms | 55% | 46% |
| 83 ms | 65% | |
| 100 ms | | 70% |
| 117 ms | 82% | 78% |
| 133 ms | | 85% |
| 150 ms | 94% | |
| 183 ms | 99.7% | 96% |
| 217 ms | 100% | 99% |
| 267 ms | | 100% |

- **Opening** takes about 200 ms and fits a quadratic ease-out, `1 - (1 - t/0.2)²`, within 2%. The tabs slide down from under the folder's row with their titles showing, and the rows below move with them (folder-open-frames.jpg).
- **Closing** takes about 250 ms: one slow frame, then an ease-out with a longer tail. The tabs' titles vanish on the first frame and only their icons slide up under the folder's row (folder-close-frames.jpg).
- The folder's icon opens on the first frame, and closes about 50 ms into the slide.
- A folder whose tabs were just dropped into it while closed opened in two steps the first time. A second open was a single slide; the two steps weren't seen again.

## Pressing a row

A press held without moving, on a row the pointer rests on.

| Row | While the button is down |
|---|---|
| Today tab | The tab is selected at once, on the press, not the release. Two frames later its pill is 2 px narrower each side (424 → 420 px), a scale of 0.99 about its centre; the title moves 1 px with it. |
| Pinned tab | The same, already at 0.99 on the first selected frame. |
| Folder | No change in size. The folder opens or closes on release. |
| "New Tab" | Its hover pill is about 1 pt narrower each side while the button is down, as a tab's. The command bar opens on release, and the row turns white then. |

On release the pill returns to its size within one to three frames (424 px again 17 to 50 ms later).

A drag of a row therefore selects its tab first, on the press.

## Where a dragged tab would land

A Today tab dragged down each row in 2 pt steps (rows are 41 pt).

| Over | Top | Middle | Bottom |
|---|---|---|---|
| A closed folder (drop-closed-folder.jpg) | The first 10 pt: a line above the folder. | 22 pt: a band over the folder's row; the drop makes the tab the folder's first. | The last 9 pt: a line below the folder, not indented. |
| An open folder (drop-open-folder.jpg) | The upper half: a line above the folder. | No middle zone and no band. | The lower half: a line below the folder's row, indented 16 pt, the folder's first place. |
| A pinned or Today tab (drop-on-tab.jpg) | The first 11 pt: a line above. | 20 pt: the split preview (below). | The last 9 pt: a line below. |
| A split's row (drop-on-split-row.jpg) | The first 12 pt: a line above. | A band over the row: the drop adds a pane to the split. | A line below. |
| The Space header (header-band.jpg) | | A band over the header. | |

- **The line** is AppKit's own: 2 pt, the Space's accent color (measured 32, 39, 225), from 23 pt to 217 pt, with a hollow ring about 7 pt across at its leading end. In a folder it starts 16 pt further in.
- **The band** spans the sidebar's width with square corners, as tall as the row (41 pt) or the header (36 pt, from the header's top). It measured 122, 127, 241 over a background of 222, 219, 240: the accent color at about 50%.
- **The lifted row** is a copy of the row as a pill with a shadow. The row itself stays in place until the drop.
- An open folder showed no band, though the 2026-10-27 screenshot `drag-into-folder.jpg` (Arc 1.170) shows one over a folder's tabs.

## Dropping a tab on a tab

- **The preview** (drop-on-tab.jpg, drop-side.jpg): while the pointer is in the row's middle zone, the lifted pill sits over the row and the row becomes two chips. The chip on the pointer's side is filled with the accent color, where the dragged tab will go; the other chip is the row's tab, faint. The side follows the pointer: left of the sidebar's middle (114 pt) is the leading chip, right of it the trailing one.
- **Today on Today** (drop-result-today.jpg): dropped on the trailing half of "Counter arc", "Counter b" became the trailing pane, focused, and the two are one split row in Today, where "Counter arc" was.
- **Today on pinned** (drop-result-pinned.jpg): dropped on the leading half of the pinned "Counter c", "Counter g" became the leading pane, focused, and the two are one pinned split row where "Counter c" was. The dropped tab left Today.
- **Pinned on Today** (drop-pinned-on-today.jpg, task 4.1): the pinned "Counter j" dropped on the trailing half of the Today "Counter h" showed the preview, and made a Today split of the two where "Counter h" was, "Counter j" trailing. The pinned tab left the pinned section.
- **Favorite on Today** (drop-favorite-on-today.jpg): the favorite "Wiktionary" dropped on the leading half of the Today "Counter f" showed the preview with the accent chip leading, and made a Today split, "Wiktionary" leading. The favorite left the grid.
- **Pinned on pinned** (drop-pinned-on-pinned.jpg): the pinned "Counter g" dropped on the middle of the pinned "Counter i" showed the preview, and made a pinned split in the pinned section where "Counter i" was.
- **Today on a tab in a folder** (drop-today-in-folder.jpg): the Today "Counter k" dropped on the middle of "Counter d", inside an open folder, showed the preview, and made a pinned split in the folder where "Counter d" was. The dropped tab left Today. Dragged over a split's row in the folder, the band showed, as over a split's row elsewhere.

## Overshooting the favorites drop zone

In a Space whose profile has no favorites and whose "Drag to add Favorites" box was dismissed, a Today tab dragged up in 2 pt steps (favorites-overshoot.jpg). The header's top is at about 119 pt, the zone's box spans 121 to 217 pt once open, and the URL field ends at about 114 pt.

| Pointer | Shows |
|---|---|
| 122, 120 pt | The band over the Space header. |
| 118 pt | The zone opens, already targeted: a solid border, the lighter fill, the faded star and words, and the drag as its square tile. The pointer is 3 pt above the box. |
| 116, 114, 112 pt | Still targeted, up to 9 pt above the box. |
| 110, 108 pt and above | Not targeted: the dashed border, and the drag is the row's pill again. |
| Back down to 112 pt | Targeted again. |

So a drag counts as over the zone up to about 10 pt above its box, which is why the zone is targeted the moment it opens.

## The spike (tasks 1.2 to 1.4)

On the branch `spike/tab-list-table` (local, not pushed), `TabList`'s rows in an `NSTableView` with one `NSHostingView` per row, run as the probe's test copy.

- **Drags:** `.onDrag` on the SwiftUI row starts the drag from a hosting cell. The table's `validateDrop` reads the item from the drag pasteboard, shows its insertion line and its highlight on a folder's row, and `acceptDrop` moves the row (spike-drag.jpg). The same drag still morphs over the favorites and highlights the Space header.
- **Clicks:** a click selects, a double-click opens the rename field, a right-click opens the row's menu, the close and − buttons work, and hover shows the pill.
- **The slide:** `removeRows(at:withAnimation: .slideUp)` and `insertRows(at:withAnimation: .slideDown)` in an animation group of 0.2 s (0.22 s closing), ease-out, with SwiftUI rows: the tabs slide under the folder's row and the rows below follow, with no flash of the scroll bar (spike-folder-frames.jpg). Clair's frames came about 50 ms apart in the recording, so the curve is known only roughly: 40% at the first frame, about 70% at 67 ms, 91 to 93% at 117 to 150 ms, done by 185 to 200 ms. That is within two frames of Arc's.
- **The empty area:** with the table filling the room down to the footer, a drag from below the last row moved the window.
- **The press:** one local event monitor on the table, for the left button's down, drag and up, finds the row under the press and the row draws at 0.99. Clicks, double-clicks, drags and the row's buttons weren't affected, and the pill measured 422 → 418 px while held.

## Clair against these (tasks 2.2 to 7.2)

Captured the same way in Clair's test copy, on the branch of phase 1.

- **At rest** (`window.jpg`, `folder-closed.jpg`, `folder-expanded-hover.jpg` and the other rows of D10): every row sits where `main`'s does, by the accessibility tree's frames and by screenshot, in Light and Dark Mode.
- **The slide:** see D3's notes in `design.md`. Clair keeps the tabs' titles while a folder closes, as D3 decided.
- **The press:** a pressed row's pill measured 422 → 418 px, as Arc's 424 → 420 px; a folder kept its size and acted on release; "New Tab" opened the command bar on release.
- **Drops** (`drop-closed-folder.jpg`, `drop-open-folder.jpg`, `drop-on-tab.jpg`, `drop-side.jpg`, `header-band.jpg`): the same zones in 3 pt sweeps, the line with its ring, indented in a folder, and the band across the sidebar. Clair's band and line take the system accent color, where Arc's take the Space's theme color; the band measured the accent at about 50%, as Arc's.
- **The lifted row** (`drag-row-lifted.jpg`): the row as a white pill with a shadow and its ×, the row staying in place.
- **A drop on a tab:** as Arc, but a pinned tab or favorite keeps its place and a Today tab dropped on a pinned tab makes a Today split, and two pinned tabs make no split (D9).
- **The favorites zone** (`favorites-overshoot.jpg`): in Clair it opened with the pointer about 1 pt above its box, targeted at once, and stayed targeted up to 10 pt above it.
