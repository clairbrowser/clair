# Arc's nested folders: reference screenshots

Probed on 2026-12-15 in Arc 1.177.0 with `tests/probe/`, at 2 px per point, Light Mode, in a 1030 × 975 pt window with a 228 pt sidebar. Several show a drag frame by frame, with the pointer's place in screen points above each. The folders were made for the probe and deleted afterwards. The page is a local server's error page.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| new-nested-folder.jpg | New Nested Folder… in the menu of "N1": an open folder "Untitled" in it, its name in a field with the text selected. |
| menu-at-limit.jpg | Seven folders, each in the one before, "N1" to "N7", each 16 pt further in. In the menu of "N7", the seventh counting the outermost, New Nested Folder… is disabled. It comes before Turn into Space, in the same group. |
| nested-folder-added-last.jpg | New Nested Folder… on "N1", which holds "N2": the new folder "M" is last in "N1". |
| tab-in-nested-folder.jpg | A Today tab dropped on the lower half of the row of the open folder "N3": its first item, before the folder "N4". |
| outer-folder-closed.jpg | "N1" closed while that tab is selected: the tab is listed right under "N1", 16 pt in, without the folders between them, and the icon of "N1" shows "•••". |
| drops-over-open-empty-folder.jpg | A tab dragged up over the row of "N2", open and empty (its centre is at 343). Within about 11 pt of the centre, the band covers the row. Further out, the line shows above or below it, as far in as "N2" itself. The last frame is a drop on the lower edge: the tab is after "N2", in "N1". |
| drops-over-open-folder.jpg | The same over "N1", open and holding "N2" (its centre is at 302). No band: the lower half shows the line inside "N1", the upper half above it. The file names give the pointer's place. |
| closed-folder-lists-and-drops.jpg | "N1" closed while its tab is selected lists it, and still does once another tab is selected. Dragging over "N1" then shows no band: halves, as for an open folder. A click on "N1" leaves it closed and listing nothing; the next opens it. |
| closed-folder-clicked.jpg | "N1" listed two tabs, the second selected. A click leaves the second only. With another tab selected, a click leaves none, and the next opens it. An open folder's row shows no −, though its tabs had been opened. |
| closed-folder-clicked-selected.jpg | "N1" closed while its only listed tab is selected: three more clicks change nothing. |
| drop-below-listed-tab.jpg | Clicks on the icon of "N1" do the same as on its name. A drop just below the tab the closed "N1" lists goes into "N1", after that tab, and is listed. |
| close-this-folder.jpg | The − on the closed "N1" while it lists a tab, and the folder after a click on it. |
| duplicate.jpg | Duplicate on the open "N1": the copy follows it, closed, and the folder "N2" in it, open in the original, is closed too. |
| delete-nested-tab.jpg | Delete on "N1", whose only tab is in "M": Arc asks first. |

Also seen, without a screenshot:

- **Close This Folder** (−) on "N1" closed the page of the tab in "N3". The tab stayed in "N3".
- **Opening "N1" again** showed the folders in it open or closed as they were.
- **Delete** on "N2", which held five nested folders and no tab, removed them all without asking.

## Checked by the author

By hand, on 2026-12-15, since Arc doesn't start a drag of a folder from synthetic mouse events:

- **A folder dropped on a closed folder** that holds items goes in first.
- **A folder dragged over a closed folder that can't take it**, at the limit, shows neither a band nor the insertion line, and a drop there does nothing. A little further up or down, the insertion line shows above or below that folder, and the drop goes there.
- **A drop just below the last tab of "Drafts"**, an open folder that ends the open folder "Docs", goes into "Drafts": the insertion line shows there.
- **A closed folder that holds folders** shows their tabs as one flat list.
- **Dia's limit** is seven folders too.

## Not observed

- Whether the pages of tabs a closed folder stops listing stay open. The × or − on a row doesn't tell: Arc shows × on any pinned tab that isn't selected.
- How to open a folder in Arc while the window shows a tab in it, other than by selecting another tab first.
- Seven levels in a sidebar narrower than 228 pt, Turn into Space with nested folders, and Restore.
- Dia, other than its limit.
