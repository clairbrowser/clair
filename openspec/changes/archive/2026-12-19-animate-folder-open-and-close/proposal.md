# Proposal

## Why

Arc opens a folder by sliding its tabs down from under the folder's row while the folder's icon leans open, and closes it the other way round. `tab-folders` already asks for that slide ("Folder open and close animation"), but Clair doesn't do it: recorded at 60 fps on 2026-12-19, a folder's tabs show at once in their final places, drawn over the rows below while those slide down, and vanish at once on closing while the rows below slide up into the gap. The icon changes at once, as the spec says it should. Beside Arc, a folder in Clair snaps.

The author recorded Arc doing both, in Light and Dark Mode; `arc-reference/README.md` describes the recordings, which aren't kept in the repository.

## What Changes

- **The tabs slide from under the folder's row.** Opening a folder slides the rows it shows down from under its row as one block, each hidden until it has passed the row's lower edge, and the rows below move down with them. Closing slides them back up under it. This is what the spec already describes; the requirement now says "as one block" and "hidden until they pass its lower edge", which is what Clair got wrong.
- **Titles stay while closing.** Arc hides the tabs' titles the moment a folder starts to close and slides the favicons alone. Clair keeps the titles showing, as its spec has said since `add-tab-folders`: the author's decision, 2026-12-19.
- **The folder's icon animates.** Its front leans out as the folder opens and swings back as it closes, in step with the rows, in place of changing at once. The "•••" of a closed folder that lists a tab fades with it.
- **The slide takes as long for any number of tabs.** A folder with thirty tabs opens and closes in the time one with two does, its rows moving faster, as in Arc (the author, 2026-12-19). The icon's animation doesn't depend on the number either.
- **The folder's icon is Arc's, filled and tinted:** its closed and open shapes are redrawn from Arc's, with a tinted outline, a tinted back and a pale front in Light Mode, and a pale outline over a saturated front in Dark Mode. Arc takes the tint from the Space's theme colour; Clair's Spaces have none, so it takes the Mac's accent colour, as Clair's dialogs do. Until now it was an outline in the sidebar's text colour (`add-tab-folders` D4).
- **The pinned section's collapse** uses the same slide as a folder (`pinned-tabs`, "Pinned section collapse animation"), so its rows slide from under the Space's header the same way. Its requirement already says so and doesn't change.
- **Reduce Motion** keeps both at once, as now.

**Out of scope:**
- A theme colour for each Space, and tinting the folder's name.
- Arc's vanishing titles on closing.
- The fade of a tab's row that opens or closes (`sidebar`), and the slide of a row's indent, which stay as they are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`: "Folder open and close animation" says the rows slide as one block from under the folder's row, in the same time for any number, and no longer says the icon changes at once; "The folder row" says the icon is filled and tinted; adds "Folder icon animation".

## Impact

- **`ClairUI` only**: `TabListTable.swift` (the slide), `TabListChange.swift` (which rows move, how far, and under which row), `FolderCell.swift` (`FolderIconView`), their unit tests, and `docs/native-window.md`. No `ClairHost.h` or engine change, so the engine key stays.
- **The runtime suite** finds the folder's icon by `clair.folderIcon` and reads its label, neither of which changes.
- A Changie fragment, since the change shows.
