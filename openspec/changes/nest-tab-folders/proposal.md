# Proposal

## Why

Arc and Dia nest folders (Dia's tab groups) up to 7 deep. Clair's folders hold no folders, so an import flattens them into folders named with their path, such as "Parent / Child", and people lose the structure they built. With the same limit, whatever either browser holds comes over as it is. Arc's users have to move their data within days.

## What Changes

- **Folders in folders.** A folder holds pinned tabs, pinned splits and folders, up to 7 deep counting the outermost, as in Arc (`arc-reference/`).
- **New Nested Folder…** in a folder's menu adds one at the end of that folder, with its name in a field. It's disabled on a folder that is seventh deep.
- **Dragging folders** into, within and out of folders, by the same places as tabs. A drop that would pass the limit, or put a folder inside itself, does nothing.
- **A closed folder lists what Arc's lists:** the tabs in it, at any depth, that a window shows or has shown since it closed, instead of every open one. The pages of the others stay open. A tab that plays sound or uses the camera or the microphone stays listed too, unlike Arc's. Its icon shows "•••", and its row "Close This Folder", only while it lists a tab, and that button closes the listed tabs only. A click still opens or closes the folder.
- **Drops on a folder's row follow Arc's:** an open, empty folder takes a drop on its middle with the band, as a closed one does, and a closed folder that lists a tab takes it on its lower half with the line, as an open one does.
- **Duplicate, Move to Space, Turn into Space, Delete, Restore and relaunch** take everything in the folder, at every depth. A duplicate is closed, as Arc's is, not open.
- **Import keeps the nesting** from Arc and Dia, and a folder that holds only folders comes over. Folders are no longer renamed with their path, except any deeper than 7.
- **× and − follow the selection, as in Arc.** A pinned tab or pinned split shows −, "Close and Keep Pinned", only while it's selected, and ×, "Remove Pin", otherwise, also while its page is open. This takes back #456, which no release has shipped. Close Tab in the menu still closes the page of a tab that isn't selected and keeps its pin.
- **Deep rows in a narrow sidebar** keep their indent and shrink to their icon, as in Arc.
- **BREAKING** (`ClairHost.h`): a `ClairFolder` can hold folders, and the calls that create and move a folder take the folder to put it in.

**Out of scope:**
- Nesting folders that an earlier import flattened. They stay as they are, and importing again brings the nested ones beside them.
- Folders in Today or the favorites. Groups there still come over without their group.
- New Folder and Tabs › New Folder… keep adding at the top level.
- Arc's Change Icon…, Copy All Links and Share Folder….

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`: folders hold folders, up to 7 deep. Adds the limit, New Nested Folder…, drops where nested folders end, and deep rows in a narrow sidebar, and what a closed folder lists; changes what each folder command and drag does with nested folders.
- `browser-import`: nested folders come over nested, and merge by name at every depth on a second import.
- `sidebar`: the insertion line starts as far in as the items of the folder it's in, at any depth.
- `spaces`: the tab commands count the tabs of open folders at every depth, and those a closed folder lists.
- `pinned-tabs`: − shows only on the selected pinned tab, and × on every other one.
- `split-view`: the same for a pinned split's row; leaves drops on a folder's row to `tab-folders`.

## Impact

- **Engine** (`ClairPinStore`, `ClairSpaceTabs`, the browser window's rows, the importer) and `ClairHost.h`. The engine key changes, so the branch needs an engine build.
- **`ClairUI`:** `PinsLogic`, the tab list's rows, drops and slides, the folder menu, and `ImportShape`.
- **Saved data:** a folder's record may name the folder it's in. Records saved before load unchanged. An older Clair ignores the new field and lists every folder at the top level.
- **`add-folder-hover-list`**, not yet implemented, is planned again in this pull request after Arc's popover. It lists the tabs of nested folders flat. Either change can land first.
- **Text:** one new menu item, "New Nested Folder…".
- **Release notes:** a Changie fragment (New). The unreleased one of #456 goes.
