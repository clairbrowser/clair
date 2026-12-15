# Arc's nested folders: reference screenshots

Probed on 2026-12-15 in Arc 1.177.0 with `tests/probe/`, at 2 px per point, Light Mode, in a 1030 × 975 pt window with a 228 pt sidebar. The folders were made for the probe and deleted afterwards. The page is a local server's error page.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| new-nested-folder.jpg | New Nested Folder… in the menu of "N1": an open folder "Untitled" in it, its name in a field with the text selected. |
| menu-at-limit.jpg | Seven folders, each in the one before, "N1" to "N7", each 16 pt further in. In the menu of "N7", the seventh counting the outermost, New Nested Folder… is disabled. It comes before Turn into Space, in the same group. |
| nested-folder-added-last.jpg | New Nested Folder… on "N1", which holds "N2": the new folder "M" is last in "N1". |
| tab-in-nested-folder.jpg | A Today tab dropped on the lower half of the row of the open folder "N3": its first item, before the folder "N4". |
| outer-folder-closed.jpg | "N1" closed while that tab's page is open: the tab is listed right under "N1", 16 pt in, without the folders between them, and the icon of "N1" shows "•••". |
| drop-on-open-empty-folder.jpg | A Today tab held over the row of "M", open and empty: the accent band covers the row, and the drop goes into "M". |
| duplicate.jpg | Duplicate on "N1": the copy follows it, closed. |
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

## Where Clair differs

- A duplicate is open, as `tab-folders` already says.
- An open folder's row shows no band; the lower half of its row takes the drop, with the insertion line, as `tab-folders` already says.

## Not observed

- Seven levels in a sidebar narrower than 228 pt, Turn into Space with nested folders, and Restore.
- Dia, other than its limit.
