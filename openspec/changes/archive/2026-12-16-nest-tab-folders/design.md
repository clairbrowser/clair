# Design

## Context

See `proposal.md` for the motivation and `arc-reference/README.md` for Arc's behavior. `add-tab-folders` D1 left room for this: a folder's record could name a folder of its own, but the store refuses to write it and ignores it on load.

- **The store** (`clair_pin_store`) keeps flat records. A pin or split names its Space and, in a folder, its `group`. `PinContainer` is a Space's section, a folder or a profile's favorites; `children_` indexes each container's children by sort key. A `Folder` has only a `space`.
- **One level is assumed** in `AllPinsIn`, `FoldersIn`, `Move`, `DuplicateFolder`, `RemoveFolder`, `Restore` and `Removal` (store); `MoveFolder`, `DeleteFolder`, `CloseTabsInFolder`, `TurnFolderIntoSpace` and the snapshots (`clair_space_tabs`); `RowPins` (browser window); and `WritePinned` (importer).
- **`ClairUI`:** `allPins` and `split(containing:)` already recurse. `pinnedRows`, `pinnedDrop`, `SpacesModel.folder(_:)` and `folders(inSpace:)`, `isListed`, `TabListRow`, `TabListDropPlace`, `TabList.Item.indent` and the insertion line assume one level.

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`.
- One place that knows the limit, and one that enforces it.

**Non-Goals:**
- Converting saved data, or folders an earlier import flattened.
- A general tree for Today tabs or favorites.

## Decisions

### D1. A folder's record names the folder it's in

```
"<uuid>": { "kind": "group", "space": "<space uuid>", "group": "<outer group uuid>", "order": "a0", "name": "Drafts" }
```

- `Folder` trades its `space` for a `PinContainer container`, as a pin has. `group` is written only for a nested folder, so a store without nesting is saved as before, and `version` stays 1.
- A move rewrites the folder's own record. To another Space it also rewrites `space` on everything in it, at every depth, as it does for pins now.
- **On load**, folders are placed before splits and pins. A folder goes to its Space's top level when its outer folder is missing, when following `group` comes back to itself, or when it would be more than seventh deep. A nested folder's Space is its outermost folder's. Loading only places records; it saves nothing.
- **Alternative: a list of children on each folder.** Rejected in `add-tab-folders` D1, for the same reasons.

### D2. The store enforces the limit

`ClairHost.h` declares `ClairMaxFolderDepth = 7`, counting the outermost. The store's `DepthOf(folder)` and `HeightOf(folder)` (1 for a folder that holds none) decide every write:

- `CreateFolder` takes a `PinContainer`, and refuses one that is seventh deep.
- `Move` refuses a folder into itself or into one it holds, and any place where the container's depth plus the folder's height passes 7.
- `Restore` puts a folder back in its outer folder while that exists and has room, and otherwise at the end of the Space's section.

`ClairUI` uses the same constant to disable New Nested Folder… and to refuse a drop before it's made, so no band or line shows for one. The store's check is the one that counts.

- **Alternative: only `ClairUI` checks.** The importer and a later sync write to the store without it. Rejected.

### D3. The contract

- `ClairFolder` gains `parentFolderID`, nil at the top level, and its `items` may hold folders.
- `createFolderNamed:inSpace:atIndex:` becomes `createFolderNamed:inSpace:folder:atIndex:`, and `moveFolder:toSpace:atIndex:` becomes `moveFolder:toSpace:folder:atIndex:`, with a nullable folder, as `movePin:toSpace:folder:atIndex:` has.
- The other folder calls keep their signatures and act on everything in the folder.
- An index still counts a container's own items, so a nested folder counts as one.

### D4. Walking a folder

The store gains `PinsUnder(folder)`, every pin at any depth in the sidebar's order, `FoldersUnder(folder)`, and `ClosedFolderAround(container)`, the outermost closed folder, which lists what's in that container. `AllPinsIn` and the calls in `clair_space_tabs` that move or delete bound tabs use them in place of `PinsIn(OfFolder(…))`.

- **Rows** (`RowPins` in the engine, `PinsLogic.pinnedRows` in `ClairUI`) follow one rule: walk the items in order; in an open folder, list each item and walk each folder; in a closed one, list only the pins and splits under it that D10 marks as listed, at any depth. Both sides get the same test cases, since Cmd+number is wrong where they differ.
- **`Removal`** holds a list of folders, outermost first, each with whether it was closed, in place of one folder. Its pins and splits keep their own containers, so Restore puts the records back as they were.
- **Duplicate** gives every record in the tree a new ID, maps the containers, and closes the copy and every folder in it, as Arc does. `add-tab-folders` left the copy open; that changes.
- **Turn into Space** moves the folder's own children to the new Space's top level with `Move`, which brings along what each holds. Every folder rises one level, so the limit can't be passed.

### D5. Rows and their indent

`PinnedRow`'s `folder:` becomes the row's place in the list (`PinsLogic.RowPlace`): the folders it's listed under, and the one that holds it. The two differ for a tab listed under a closed outer folder:

- **Listed under** (`under`, outermost first) ends with the outermost closed folder around it. It sets the indent and which folders' clicks slide the row.
- **Held by** (`parent`) is its own folder. It sets where a drop beside it goes.

The indent is `depth × Metrics.Folder.indent`, at every width, as in Arc (`narrowest-sidebar.jpg`). At the narrowest sidebar, 164 pt, a tab under seven folders has a box 36 pt wide (164, less 8 pt at each side and 112 pt of indent), which is exactly its 18 pt icon and 9 pt of padding on either side. So the icon always fits, and nothing needs a cap. The title's end is optional, so its width may go to 0. The button a hover shows keeps its place at the trailing end and moves the icon, which then reaches a few points past the pill's leading edge (`narrowest-sidebar-hover.jpg`), over the button's leading end but not its glyph. There the press and the hover are the icon's. The icon's leading inset is therefore optional, below the `.control` constraints that keep it off the button and in the row, so no required constraint fails, and neither the box nor its pill clips the icon. `TabListPress` takes the button's place as laid out, so the rest of the row still selects the tab. A split's chips shrink to what's left.

- **Alternative: cap the indent so a title always shows, or use a smaller step in a narrow sidebar.** Rows at different depths would line up, or every nested row would shift as the sidebar is resized, and neither is Arc's. Rejected.
- **Alternative: a wider minimum sidebar.** It would cost everyone width for a rare case. Rejected.

### D6. Drops

`pinnedDrop` keeps its rules and applies them to the row above and the row below the gap, at any depth:

| Above the gap | The drop goes |
|---|---|
| the row of a folder that lists something | an open one: first in that folder; a closed one: before its first listed tab, in that tab's own folder |
| the row of a folder that lists nothing, closed or open and empty | right after it, in the folder that holds it |
| an item listed under a folder, open or closed | right after it, in its own folder, the innermost where several end |

- **The pointer's horizontal place doesn't count,** as in Arc for a folder's last tab (`add-tab-folders`, `drop-below-last-tab.jpg`, dropped from the sidebar's leading edge), and the innermost folder takes the drop, as the author checked. To drop after an open folder that ends its outer one, close it first.
- **A dragged folder** leaves the list with all the rows under it before the gap is worked out. A gap among them would be in itself, so it gives no target. Just below a row dragged on its own, the gap is the row's own place and moves nothing.
- **The insertion line** starts as far in as the row above the gap, or as the row below it where the folder above lists that one.
- **A folder's middle** takes a drop, with the band, only while the folder lists nothing under it, closed or open and empty. One that lists something has two halves, as an open folder has now. `Row.Kind.folder(isOpen:)` becomes `folder(listsItems:)`.
- **A dragged folder in the middle:** `TabListDropPlace` allows it when the folder fits. When it doesn't, the row's middle is no place at all (a new `TabListDropPlace` case, `.nowhere`): no band, no line, and a drop does nothing, as in Arc. The row's edges are still the gaps above and below it. `Dragged.folder` carries the dragged folder's height, and `Row.Kind.folder` the row's depth.
- **A gap that can't take the folder** gives no target, so no line shows and the drop does nothing.
- **Alternative: the pointer's horizontal place picks the level,** as `NSOutlineView` does. It reaches every place directly, but it's neither Arc's behavior nor what Clair's folders do now. Rejected.

### D7. Sliding

`TabListRow.Kind` carries the folders a row is listed under, outermost first, for tabs and for folders. A row slides when any of them was opened or closed. A tab that stays listed when an outer folder closes keeps its row, and its indent changes with the slide.

### D8. New Nested Folder…

The menu item is first, before Turn into Space, as in Arc. It opens the folder with `setFolder:open:`, creates the folder at its end with `createFolderNamed:inSpace:folder:atIndex:`, and then uses the same wait and rename as New Folder (`pendingNewFolder`). `isListed` looks at the listed rows rather than the top-level items, so the rename starts once the row is there.

### D9. Import

- **`ImportShape.pinned`** keeps folders as they are down to the seventh. A deeper one becomes a folder in the sixth, right after the seventh, named with its path from the seventh. It keeps the one-level pass's rule there: a folder deeper than the seventh that holds only folders doesn't come over itself. Splits are shaped at every depth as now.
- **`WritePinned`** in the importer recurses with the container. A folder merges into one of the same name in the same container, and a new one is closed. `WritePins` already skips a URL that's in the same container.
- **Folders from a flat import** aren't matched. A folder named "A / B" may be the user's own, and moving it would change what they arranged since. The cost is a second copy of those tabs when they import again.
- **Alternative: match "A / B" by its path and nest it.** Rejected for that reason; it can be offered later without changing what is saved.

### D10. What a closed folder lists

Clair lists every open tab under a closed folder. Arc lists those shown since it closed (`arc-reference/README.md`).

- **`ClairPinStore` keeps when a window last came to show each pin, and when each folder closed** (`SetShown`, `WasShown`), by a count, in memory only, beside `closed_`. A pin counts as shown when that's later than the closing of the outermost closed folder around it, so each closed folder has a list of its own, and one that closes around another leaves the other's alone. A pin's time is set when a window shows its tab (the browser window's activation, and a tab bound, or a split made, while it's shown) and forgotten when its page closes or the pin is removed. Either pin of a split lists the split. `ClairSpaceTabs::IsPinListed` adds the tabs that play or record, themselves or in their Peek.
- **`SetOpen(folder, false)`** sets the folder's time, and then that of the pins in it a window shows, which the caller names. A move that puts a pin or a folder under a closed folder it wasn't under sets the time of those a window shows, and forgets the others'. A window its group ordered out counts as showing its tab, which comes back with it, and so does a still.
- **A click still toggles the folder** through `setFolder:open:`. In Arc, a click on a closed folder that lists tabs only drops those the window doesn't show, so a folder can't be opened while the window shows a tab in it. The author confirmed that and takes it for a bug: Clair doesn't copy it.
- **The contract:** `ClairPin` gains `isListed`, which means something only under a closed folder. `closeTabsInFolder:` closes the listed tabs only, as Arc does, and an open pinned split as one, since a pane that closes alone leaves its split.
- **`ClairUI`:** `hasOpenTabs` becomes `listsTabs` for the icon's "•••" and the − button, which an open folder no longer shows.
- **A tab that plays or records** is listed too, whatever the set holds: `isListed` is true while the pin counts as shown, or its page is audible (muted or not) or captures the camera or the microphone. The store hears the changes the sidebar's rows already show. It doesn't count as shown, so it goes when the sound ends. Chromium keeps a page audible for about two seconds after its last sound, so a short gap doesn't move the list. Arc hides such a tab (probed with a tone on 2026-12-15: no sign of it was left in the sidebar); the author chose to differ.
- **After a relaunch** no pin counts as shown, until the restored windows show their tabs. Chromium makes the first tab of each window active for a moment as it restores it, so once the session is restored only what a window shows counts.
- **Every window agrees**, as with a folder's open state (`add-tab-folders` D3), so a tab another window shows stays listed.
- **The pages it stops listing stay open,** as in Arc, where the page didn't load again when its tab was next selected. They still show in the tab switcher and the command bar.
- **Alternative: keep every open tab listed.** Simpler, but not Arc's, and a folder closed to tidy the sidebar stays as long as its open tabs.

### D11. The speaker on a pinned tab's row

The tab a closed folder keeps listed while it plays needs a way to be muted, and pinned rows had no speaker button. The button moves from the Today tab's cell to the class both cells share (`TabListTitleCell`), so the two look and animate alike, and `TabListPress` gives it its place in either. It hides where a deep row in a narrow sidebar has no room for it. The author asked for this while the change was being implemented.

## Risks / Trade-offs

- **[`RowPins` and `pinnedRows` disagree]** → D4's shared cases, and a runtime test that presses Cmd+number in nested folders.
- **[An open page is out of sight in a closed folder that doesn't list it]** → it's in the tab switcher and the command bar, and back in view when the folder opens.
- **[A loop in saved or, later, synced records hangs a walk]** → load breaks every loop (D1) and `Move` refuses to make one, so walks never meet one. A runtime test loads a store with a loop.
- **[Going back to an older Clair flattens the folders, and its next save drops the nesting]** → no tab is lost. Accepted, and stated in the proposal.
- **[Importing again after a flat import duplicates tabs]** → specified ("Folders from an import before nesting"), and named in the release note.

## Migration Plan

Nothing is converted. The engine and `ClairUI` change together with the contract, so the branch's engine is built before its app jobs can pass.
