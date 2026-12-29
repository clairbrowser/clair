# Dia

What was measured in Dia (`company.thebrowser.dia`) for the parts of Clair that follow it. Dia still runs, so any of it can be measured again with [the probe](../../tests/probe/README.md). Sizes are in points.

## The toolbar

Seen on 2026-11-15 in Dia 1.57.1 on macOS 27.2.1, in Light Mode, in a 963 × 976 pt window with a 190 pt sidebar. Dia always shows its toolbar.

- **Sidebar shown.** The sidebar's top row holds only the window controls and the Space name. The toolbar inside the card holds the sidebar toggle, back, forward, reload and the host, left-aligned, then Chat at the trailing end.
- **Sidebar hidden.** The toggle stays in the same place relative to the card's leading edge, and the window controls are hidden.
- **Sidebar revealed.** With the pointer on the window's leading edge, the floating sidebar slides in over the card and covers the toolbar's leading end, toggle included. It has no toggle of its own: only the window controls and the Space name.

Not checked: whether Cmd+S docks the floating sidebar while it's out.

### Toolbar colour

Dia's toolbar takes the page's colour, where [Arc's](arc-toolbar.md#layout) keeps a fixed grey on the same pages, except iana.org. Read from the top of a 960 × 976 pt window:

| Page | Toolbar | Line below it | Page's top row |
|---|---|---|---|
| example.com | 238 238 238 | 230 230 230 | 238 238 238 |
| iana.org | 235 239 241 | 226 232 235 | 235 239 241 |
| github.com (also apple.com, wikipedia.org, news.ycombinator.com) | 255 255 255 | 242 242 242 | 255 255 255 |
| spacex.com | 0 0 0 | 25 25 25 | 0 0 0 |
| arstechnica.com, at the top | 35 36 40 | 42 43 48 | 35 36 40 |
| arstechnica.com, scrolled down | 233 234 237 | — | photos |

- **Colour:** the toolbar always takes the colour at the top of the page. None of these pages declares a `theme-color`.
- **Scrolling:** the toolbar follows the page as it scrolls. Scrolled past Ars Technica's dark header, it turned to the page's light background (233, 234, 237), not the colour of the photo under it. It looks like the page's background colour rather than a pixel sample.
- **Glyphs and buttons** switch to light on dark colours (white glyphs on SpaceX's black).
- **The line** below the toolbar contrasts slightly with the colour: darker on light pages, lighter on black.

## The bookmark editor

Seen on 2026-11-15 in Dia 1.57.1, in Light Mode, in a 960 × 976 pt window.

- **One editor for adding and editing.** ⌘D on a page that isn't bookmarked adds the bookmark at once and shows the popover titled "Bookmark added", with the name selected in its field. On a bookmarked page it is the same popover, titled "Edit bookmark".
- **The bookmark is added before the editor shows**, into the folder last used. Remove deletes it.
- **Esc keeps the edits.** After renaming and pressing Esc, the Bookmarks menu listed the new name. Done and Return do the same.
- **The Folder popup:** Bookmarks Bar, its subfolders indented under it, then "New Folder…" indented under it too, Other Bookmarks, a divider, and Manage Bookmarks, with a checkmark on the current folder.
- **New Folder…** turns the popup into a text field with the placeholder "New folder name…" and a × button at its trailing end. Return creates the folder inside Bookmarks Bar, selects it, and leaves the popover open with focus back in Name.
- **The Bookmarks menu's first item** is "Bookmark This Page" on a page that isn't bookmarked and "Edit Bookmark" on one that is, both on ⌘D. The menu also has a "Recent Bookmarks" section between Manage Bookmarks and the folders.

| Part | Dia |
|---|---|
| Card | 380 × 214, 16 pt padding on every side |
| Title | Bold, about 17 pt; the icon is 26 pt (its frame) at the title row's trailing end |
| Labels | "Name" and "Folder", secondary grey, in a column 68 pt wide before the fields |
| Fields | 36 pt tall, filling the rest of the row (280 pt); 12 pt between Name and Folder; rounded rectangle, a light fill, and the accent focus ring on Name |
| Folder popup | The same box as the field, with the folder's name and a chevron at the trailing end |
| Buttons | 80 × 36, 20 pt below the Folder row; Remove at the leading edge, Done ↵ at the trailing edge |

## Split view

Seen on 2026-11-25 in the owner's Dia, in Light Mode.

- **A split** gives each pane its own toolbar: back, forward, reload and the host, and × at its trailing end, which closes only that pane's tab. The focused pane has a grey border. The sidebar shows the split as one row with a chip per page.
- **The split button** shows on hover, between the bookmark and link icons in the pane's URL field. In a split its menu is Move Left, Move Right, a divider, Separate All Tabs, Close This Tab, a divider, the "Split with Tab" heading and New Tab. On a page that isn't split: the "Split with Tab" heading, the Today tabs, a divider and New Tab.
- **"Split with Tab"** lists every Today tab, with no cap seen at eight tabs, and never pinned tabs or favorites, whichever tab's menu it is in.
- **A split's context menu,** from its row in the sidebar, seen on 2026-12-25: Pin (⇧⌘D) / Chat With These Tabs, Separate Tabs, Duplicate / New Group with Tab (⌃⌘N), Move to Profile ›, Move to Window › / Rename…, Add Icon… / the "Tabs" heading and a submenu per page / Close (⌘W), Close Other Tabs, Close Tabs Below, with `/` for a divider.
- **The "Tabs" heading** there is macOS's own section heading (`NSMenuItem.sectionHeader`): in Light Mode, 11 pt and heavier than the items, about (194 194 195) on a menu of (246 247 248), where the page titles are 13 pt regular at (49 49 50). Its leading edge is on the icons' column, not the titles', which start 22 pt further in, and its baseline is 23 pt above the first title's; rows are 24 pt apart. Clair's measures the same. Each page has its favicon, its title and the submenu's chevron, and "Test Page With Really Long Content and Title" is cut after 25 characters with an ellipsis.
- **Option+click** on a link opens a new pane, which takes focus. While split, Dia adds another pane at the far right.
- **Minimum width:** a pane's page stops at 210 px wide (CSS pixels, so 210 pt at 100% zoom), measured with DevTools.
- **Panes:** Dia allows up to four side by side, and shows "Cannot Add New Pane" past that. A tab dropped on a split page adds a pane where it's dropped.

## Folders

Dia's limit is seven folders, each in the one before, as [Arc's](arc-folders.md#nested-folders) is (the author, 2026-12-15).

## The hidden sidebar, resized while revealed

Seen on 2026-12-22 in the owner's Dia 1.63.0, in Light Mode. The window was 1168 × 976 pt at the screen's leading edge, with one profile, two favorites and one tab. Arc could no longer be run, so nothing here is checked against it.

In points from the window's leading edge. "The list" is the sidebar's scroll view in the accessibility tree, which is as wide as the docked sidebar.

| What | Value |
|---|---|
| The revealed panel | from 3 to 245 with a list 248 wide: the list's width less 3 |
| The grip on the revealed panel | a press at 244 resizes; at 243 it moves the window, as a press on the sidebar's empty room does; at 246 to 254 it does nothing |
| The grip on the docked sidebar, its edge at 248 | a press at 246 resizes; at 248 it does nothing; at 244, 250 and 252 it moves the window or does nothing |
| A drag's slack | a drag of 40 widens the sidebar by 33.5 to 37, and one of 4 by nothing |
| The widest, revealed | 480, from a drag to 1100 |
| The widest, docked | 480, from a drag to 1100 |
| The narrowest | 190: what the sidebar came back at after a drag inwards closed it |

- **It resizes where it is.** A drag from the revealed panel's grip changes its width as the pointer moves, and the page under it keeps its size.
- **It stays.** After a drag that ended with the pointer on the new edge, the sidebar was still revealed 1.5 s later. After the drag to 1100, with the pointer some 620 pt past the sidebar's edge, it was still revealed 1.5 s later too: Dia hides it only once the pointer next moves.
- **The width is kept.** Dragged to 309 while revealed, the sidebar was 309 at the next reveal and 309 docked with Cmd+S.
- **A drag far inwards closes it.** A drag of the revealed edge to 30 took the sidebar away, and a drag of the docked edge to 30 hid the sidebar, the page starting at 5. Revealed again, it was 190 wide.

Not measured: a window too narrow for the revealed sidebar at its widest beside the page, and a double-click on the revealed edge.

## Settings › Privacy

Seen on 2026-12-12 in Dia 1.60.1. The page is third in Settings' sidebar, after General and Tabs, with a half-filled shield. Under the heading "Content blocking", one rounded card has three rows, each a 20 pt rounded-square icon, a label and a switch at the trailing edge: "Block ads" (a white hand on red), "Block cookie banners" (a cookie on orange) and "Block trackers" (sunglasses on yellow). Below the card, at its trailing edge, is a button, "Advanced Settings". A "Data" section follows, with one switch, "Share content data to help improve Dia".
