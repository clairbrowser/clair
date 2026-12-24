# Arc: folders

## Folders

Seen on 2026-11-23 in Arc 1.170, in Light Mode, in a 963 × 976 pt window with a 228 pt sidebar. [The window](arc-window.md#context-menus) has the folder's menu.

- **New Folder** from the plus menu adds a folder "Untitled", open, last in the pinned section, its name in a field with the text selected and the placeholder "Folder Title". Return keeps the name.
- **Tabs › New Folder…** (menu item identifier `newListMenuItem`) shows a dialog titled "New Folder…", with a field whose placeholder is "What are you organizing?", Cancel (ESC) and Create (↩), which is disabled while the field is empty. The folder is added open, last in the pinned section, whichever tab is selected.
- **An empty folder's menu** has no Copy All Links.
- **A right click** on the empty sidebar below the tabs, or on the "New Tab" row, opens the Space header's menu.
- **A click** on an open folder closes it. A closed folder lists every tab whose page is open, selected or not, and its icon then shows "•••" (confirmed by the owner, 2026-11-25).
- **Close This Folder:** a − button on the folder's row, with that tooltip, while one of its tabs' pages is open. It closes those pages; the closed folder then lists nothing and its icon is plain again.
- **Delete** on a folder with a tab asks: "Delete your "Inbox" folder?", "Deleting this folder will archive the tabs inside it.", Cancel (ESC) and a red Delete Folder (↩). An empty folder is deleted without asking.
- **Drops.** A Today tab dropped on an open, empty folder's row becomes its tab, indented 16 pt, pinned and still selected. Dragged just below an open folder's last tab, with the pointer at the sidebar's leading edge, it becomes the folder's last tab, not a pinned tab after the folder. A folder's tab dragged above the folder becomes a pinned tab outside it, keeping its page.
- **Turn "Trip" into Space** asks nothing: a new Space "Trip" is last in the switcher, the window shows it, and the folder's tab is its pinned tab, with its page. The folder leaves its Space.

Not observed: the folder row's exact sizes, Dark Mode, and what Esc does in the inline name field.

## Nested folders

Seen on 2026-12-15 in Arc 1.177.0, in Light Mode, in a 1030 × 975 pt window with a 228 pt sidebar. The folders "N1" to "N7" were made for it.

| Picture | Shows |
|---|---|
| — | New Nested Folder… in the menu of "N1": an open folder "Untitled" in it, its name in a field with the text selected. |
| — | Seven folders, each in the one before, "N1" to "N7", each 16 pt further in. In the menu of "N7", the seventh counting the outermost, New Nested Folder… is disabled. It comes before Turn into Space, in the same group. |
| — | New Nested Folder… on "N1", which holds "N2": the new folder "M" is last in "N1". |
| [folder-narrowest-sidebar.jpg](pictures/folder-narrowest-sidebar.jpg) | The author's screenshot: seven nested folders, and two tabs in the seventh, with the sidebar at its narrowest, 164 pt. Every level keeps its 16 pt. The tabs show their icon alone, the selected one in a pill 36 pt wide. |
| [folder-narrowest-sidebar-hover.jpg](pictures/folder-narrowest-sidebar-hover.jpg) | The author's screenshot: the pointer on the second of those tabs. The × shows at the pill's trailing end and pushes the icon about 2 pt out of the pill's leading edge. |
| — | A Today tab dropped on the lower half of the row of the open folder "N3": its first item, before the folder "N4". |
| — | "N1" closed while that tab is selected: the tab is listed right under "N1", 16 pt in, without the folders between them, and the icon of "N1" shows "•••". |
| [folder-drops-over-open-empty-folder.jpg](pictures/folder-drops-over-open-empty-folder.jpg) | A tab dragged up over the row of "N2", open and empty (its centre is at 343). Within about 11 pt of the centre, the band covers the row. Further out, the line shows above or below it, as far in as "N2" itself. The last frame is a drop on the lower edge: the tab is after "N2", in "N1". |
| — | The same over "N1", open and holding "N2" (its centre is at 302). No band: the lower half shows the line inside "N1", the upper half above it. |
| — | "N1" closed while its tab is selected lists it, and still does once another tab is selected. Dragging over "N1" then shows no band: halves, as for an open folder. A click on "N1" leaves it closed and listing nothing; the next opens it. |
| — | "N1" listed two tabs, the second selected. A click leaves the second only. With another tab selected, a click leaves none, and the next opens it. An open folder's row shows no −, though its tabs had been opened. |
| — | "N1" closed while its only listed tab is selected: three more clicks change nothing. |
| — | Clicks on the icon of "N1" do the same as on its name. A drop just below the tab the closed "N1" lists goes into "N1", after that tab, and is listed. |
| — | The − on the closed "N1" while it lists a tab, and the folder after a click on it. |
| — | Duplicate on the open "N1": the copy follows it, closed, and the folder "N2" in it, open in the original, is closed too. |
| — | Tabs of a server that logs each load. "N1" closed with "pga" loaded and not selected, then opened: selecting "pga" loaded nothing, so its page had stayed. After Close This Folder, selecting "pga" loaded it again. "pgb", which the folder wasn't listing then, didn't load again. A loaded tab that isn't selected shows ×. |
| — | Delete on "N1", whose only tab is in "M": Arc asks first. |

Also seen:

- **Close This Folder** (−) on "N1" closed the page of the tab in "N3". The tab stayed in "N3".
- **Opening "N1" again** showed the folders in it open or closed as they were.
- **× and − on a pinned tab's row.** − shows only on the selected tab, and × on every other one, loaded or not, in a folder or outside. The author confirmed it.
- **Delete** on "N2", which held five nested folders and no tab, removed them all without asking.

### Checked by the author

By hand, on 2026-12-15:

- **A folder dropped on a closed folder** that holds items goes in first.
- **A folder dragged over a closed folder that can't take it**, at the limit, shows neither a band nor the insertion line, and a drop there does nothing. A little further up or down, the insertion line shows above or below that folder, and the drop goes there.
- **A drop just below the last tab of "Drafts"**, an open folder that ends the open folder "Docs", goes into "Drafts": the insertion line shows there.
- **A closed folder that holds folders** shows their tabs as one flat list.
- **Dia's limit** is seven folders too.
- **A click on a closed folder that lists the selected tab** does nothing.

### A tab that plays sound

With a page playing a tone: once another tab was selected and the folder closed, nothing in the sidebar showed the sound, though it went on.

### Not observed

- A video or music page, for which Arc may show its media player elsewhere, and a page using the camera or the microphone.
- Turn into Space with nested folders, and Restore.

## Opening and closing, and the icon

The author recorded Arc on 2026-12-19, in Light and Dark Mode: the folder "Wiki", holding "Dog", "Cat" and "Cabbit", opened and then closed with a click, "New Tab" below it. The recordings are at 60 fps and skip the frames in which nothing changed; they aren't kept.

### What they show

- **Opening.** The three tabs come down from under the folder's row as one block, a row's height apart throughout: "Cabbit", the last, shows first, right under the folder's row, with "New Tab" right under it. No tab is drawn over the folder's row. Titles show from the first frame.
- **How fast.** In the first frame that differs, the block has gone about a third of its way; it then moves about a tenth of the way per frame and slows over the last three, done about 10 frames (0.17 s) after the first. That first frame's lead isn't known, since the recording skips still frames, so the whole is about 0.2 s.
- **Closing.** The titles are gone in the first frame, and the favicons alone slide up under the folder's row as one block, "New Tab" following, over about 12 frames (0.2 to 0.25 s).
- **The icon.** Opening, the front leans out a little further in each frame and is fully open about 9 frames in, as the rows settle. Closing, it swings back over about as many frames, upright by the time the last favicon is half under the row. The back's top edge narrows a little as the front leans.
- **The icon's look.** Filled and tinted with the Space's theme colour, here a blue, T = (13, 23, 254). Light Mode: the outline is T, about 1.5 pt wide; the back's fill (105, 113, 252), T at about 60% over white; the front's (230, 230, 252), T at about 10% over white. Dark Mode: the outline (225, 229, 255), the back's fill (112, 112, 248) and the front's T. The name isn't visibly tinted.
- **The shapes.** The frames are doubled pixels, so they resolve a point, not half of one. Closed, between the outline's centre lines: about 17.1 pt wide and 17.3 pt high, 18.6 by 18.8 pt with the outline; the tab's top runs to about 9.3 pt from the leading side and slopes down 2 pt to the body's top by about 11.3; the front's top edge is about 4.2 pt below the tab's, across the whole width; the outer corners turn over about 3 pt, a radius of 2 to 2.5 pt at the centre line. Open: the back's leading edge leans about 2.6 pt towards the leading side at its top, its tab about 2.2 pt lower than closed and narrower; the front is a parallelogram about 6 pt below the closed tab's top, leaning about 3.7 pt, so it reaches about 3.5 pt past the closed icon's trailing edge.
- **Many tabs.** The author, 2026-12-19: a folder with many tabs opens and closes in the same time as one with few, its rows moving faster; the icon's animation is the same.

## A closed folder's popover

Seen on 2026-12-15 in Arc 1.177.0, in Light Mode, in a 1030 × 975 pt window with its sidebar at the narrowest, 164 pt. "N1" held seven splits of two pages each. "1" is the author's: seven nested folders, with two tabs in the seventh.

| Picture | Shows |
|---|---|
| [folder-popover.jpg](pictures/folder-popover.jpg) | The pointer on the closed folder "N1": a field, "Search N1…", with the caret in it, over the folder's tabs, the first one highlighted. Each has its icon, title and the time since it was last used. The two pages of a split have a row each. |
| [folder-popover-nested-folders.jpg](pictures/folder-popover-nested-folders.jpg) | "1", whose tabs are seven folders deep: they are listed flat. Hacker News comes first, used a minute after Wikipedia, though the sidebar lists it second. |
| — | Down once: the second row is highlighted. |
| — | "i" typed: the titles that hold it, the first highlighted. The popover keeps its size. |
| — | The same with the pointer far from it: it stays. |
| — | "No tabs matching that search" and an emoji. |
| — | A right click on a row: Copy URL, alone. The row under the pointer is highlighted too. |
| [folder-popover-short-window.jpg](pictures/folder-popover-short-window.jpg) | In a window 382 pt tall: the popover moved up to stay inside the window. |

### Measurements

In points.

| What | Value |
|---|---|
| The sidebar's edge to the popover | 5 |
| Its width | 239 |
| Its height | 99 with one tab, 318 with six or more |
| The field's part | 48 |
| A row to the next | 45 |
| Its vertical place | centred on the folder's row, when the window has room |
| The row's hover to the popover's first frame | about 500 ms (one recording) |
| The pointer leaving to the fade's start | about 150 ms, and 50 ms to fade |

### What it does

- **Which folders.** Closed ones, also while they list a tab, and one just closed with the pointer still on its row. An open folder and an empty one show only the name's tooltip.
- **Order.** The most recently used first.
- **Search.** The text anywhere in the title or the URL: "8791", the port, found every tab. Case doesn't count ("WAL" finds "walnut"), and the letters have to be together ("ir" found nothing).
- **Keys.** The field takes the keyboard as the popover shows. Up and Down move the highlight and go round the ends. Return shows the tab. Esc closes the popover, also with text in the field.
- **Choosing.** Return or a click shows the tab, or the split that holds it. The folder stays closed and lists it.
- **The pointer.** With nothing typed, the popover stays while the pointer is on the row, in the popover or between them, and goes when it leaves. On another closed folder, that folder's popover shows. With text typed, it stays until Esc, a click outside or a choice.
- **No buttons** show on a row under the pointer.

### Not observed

- Whether the keyboard goes back to the page's field it was taken from.
- Another folder's row with text typed, Dark Mode, and the corner radius and shadow, which weren't measured.
- A drag, a rename and the folder's own menu while the popover shows.

## The popover's motion

Recorded on 2026-12-20 in Arc 1.177.0, in Light Mode, in a 1030 × 975 pt window with a 228 pt sidebar, with real pointer moves. The closed folder "1" is the author's, with two tabs. The page under the popover is a plain blue, (122, 185, 240), which shows how much of the page comes through. Time zero is the frame where the folder's row first shows its hover. The frames come about every 33 to 50 ms where the screen changes. These timings replace the two in [the popover's first measurements](#measurements).

| Picture | Shows |
|---|---|
| [folder-popover-motion.jpg](pictures/folder-popover-motion.jpg) | Top: the last frame before the popover, its first frame (smaller and about 70% opaque) and the popover grown. Bottom: the popover at rest, shrinking away after the pointer left, and gone. |
| — | The popover at rest over the blue page. |

### Measurements

| What | Value |
|---|---|
| The row's hover to the popover's first frame | 416, 466, 450 and 483 ms over four recordings, about 450 |
| Its first frames | 14% opaque at 416 ms, 87% 50 ms later, whole 100 ms later; or 44%, 92%, whole, 50 ms apart |
| Its size as it grows | 86% of its width and 83% of its height at 44% opacity, 98% at 92%: from about three quarters, with its scale following its opacity |
| Where it grows from | its leading edge, beside the sidebar, about level with the row: its leading edge moved 3 pt while its trailing edge moved 31 |
| The pointer leaving the row to the fade's start | 83 to 133 ms |
| The fade | 81%, 29% and gone, about 35 ms apart: about 0.1 s, shrinking as it fades |
| The surface over the blue page | (231, 246, 251): about 70% white over the material's (175, 225, 242), or 85% white over the page |
| The line under the field to the first row's pill | 4 pt; the last pill to the bottom edge, 2.5 to 4 pt |

### Not observed

- Dark Mode.
- The motion when the popover moves straight from one folder to another.
