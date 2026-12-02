# Proposal

## Why

The sidebar's tab list is a SwiftUI `List`, which can't animate a folder opening: it adds the rows at once, its height jumps and the scroll bar flashes. `add-tab-folders` tried three ways around it and reverted them all, so folders open and close without animation. The same limit is why the pinned section's collapse slides the whole list, and only while the list doesn't scroll, and why a drop on a folder's row needs a drop view of its own.

Arc's tab list is an AppKit `NSOutlineView`, and its folder animation is AppKit's own row insertion and removal. Moving Clair's list to AppKit gives the same animation and puts drops in Clair's hands, before more of the sidebar is built on the `List`.

The same friction runs through the rest of the sidebar: three ways of taking a drop, helper views that reach AppKit from inside SwiftUI for menus, the title bar and popover anchors, and an event monitor to read a press. The owner plans to write the whole main browser window in AppKit in time. The sidebar is its first part, done in full: after this change no SwiftUI is left in it.

## What Changes

The change lands in phases, one pull request each. The first is the tab list, with every change of behavior below. The others move the rest of the sidebar to AppKit without changing what it shows or does.

### Phase 1: the tab list

- **The list becomes an AppKit table.** The pinned rows, the divider and "New Tab" row and the Today rows are the rows of one `NSTableView` in a scroll view, in place of the `List`. The rows themselves stay the SwiftUI views they are (`PinRow`, `FolderRow`, `TabRow`, the split rows), each in a hosting view, so they look and behave as now.
- **Folders animate, as in Arc.** Opening a folder slides its tabs down from under its row, and the rows below move down with them. Closing slides them up under the row, and the rows below follow. Each takes about 200 ms. With Reduce Motion the rows change at once.
- **The pinned section collapses and expands with the same slide**, also while the list scrolls. It replaces the slide of the whole list.
- **Dragging a row looks as in Arc.** The lifted row is a floating pill with a shadow, the row stays where it was until the drop, and a line in the accent color, with a ring at its leading end, shows where it will land, indented when that's in a folder.
- **Drops on a folder follow Arc.** The middle of a closed folder's row takes the drop into the folder and shows an accent band across the sidebar, in place of the hover pill, which is hard to see during a drag. An open folder's row has no such middle: its upper half is the place above the folder and its lower half the folder's first place, each with the line.
- **A drop on the Space header shows the same accent band**, as in Arc, in place of its hover pill.
- **A tab dropped on the middle of another tab's row makes a split of the two**, as in Arc. While the drag is there, the row shows the split it would become: two chips, the one on the pointer's side filled with the accent color. The dropped tab takes that side. The row's edges still reorder. It uses the split the tab menus' Split with Tab › already makes.
- **A tab is selected when the mouse button goes down on its row**, as in Arc, not when it's released. Folders and "New Tab" still act on release.
- **A tab's row and "New Tab" shrink a little while the mouse button is down on them**, and return when it's released, as in Arc.
- **The favorites drop zone forgives an overshoot**, as in Arc: a drag up to 10 pt above the zone counts as over it, so the zone is ready for the drop the moment it opens.
- **The list reaches down to the footer.** The space below the last tab still moves the window and opens the sidebar's own menu, and a row dropped there becomes the last Today tab.
- **Nothing else changes in this phase.** Tabs opening, closing, reordering, pinning and unpinning change the list at once, as now. The menus, renaming and the tab commands are untouched.

### Phases 2 to 8: the rest of the sidebar

- **Every view in the sidebar becomes an AppKit view,** with the look, the behavior and the accessibility identifiers it has now:
  - the rows of the list (tabs, pinned tabs, folders, splits, the divider and "New Tab");
  - the Space header, the slide between Spaces and the New Space form;
  - the favorites grid, its "Drag to add Favorites" box and its drop zone;
  - the top row, the URL field, the pinned extensions and the incognito badge;
  - the footer (downloads, the Space switcher, the plus button) and the update banner;
  - the sidebar's root, which lays these out.
- **One way to drag and drop.** The table, the favorites grid and the Space header are AppKit drag sources and destinations. The overlays that catch drags over SwiftUI views go.
- **Controls the page toolbar shares** (the icon buttons, the URL field, the split button, the extension buttons) are written once, in AppKit, for the whole window. The toolbar, still SwiftUI, shows them through thin wrappers until it's rewritten too.
- **Tooling to prove nothing moved:** a probe script that puts a test copy in a fixed state and compares its sidebar, pixel by pixel and identifier by identifier, with `main`'s.

**Out of scope:**
- Animating tabs that open, close, move, pin or unpin. Arc's animations for these aren't recorded yet. The table makes them a small follow-up.
- The rest of the main window: the page toolbar and pane headers, the command bar, find, the overlays over the page, Peek's controls and the tab switcher. They stay SwiftUI until their own changes, and `design.md` lists what's left.
- What opens from the sidebar in a window of its own: the downloads list, the icon picker, the Site Control Center, menus' contents and dialogs.
- Folders inside folders, and opening a closed folder by holding a drag over it.
- A pinned split made by dropping a tab on a pinned tab, as Arc makes. Clair keeps the pin in its place and shows a Today split (`split-view`, "A split with a pinned tab or favorite"); Arc's way needs a host call Clair doesn't have.
- Adding a pane by dropping a tab on a split's row. A split has two panes.
- Hiding the tabs' titles while a folder closes, as Arc does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`:
  - "Folder open and close animation" is added: the slide, its length, and Reduce Motion.
  - "Dragging tabs into a folder" tells a closed folder's row, which takes the drop and shows the accent band, from an open one's, whose halves are the places above it and first in it.
- `pinned-tabs`:
  - "Pinned section collapse animation" is added: the slide of the pinned rows, also while the list scrolls.
  - "Dropping on the Space header" shows the accent band in place of the hover pill.
- `split-view`: "Dropping a tab on a tab's row", "The split preview while dragging" and "Rows that take no split drop" are added.
- `favorites`: "Overshooting the drop zone" is added.
- `sidebar`:
  - "Dragging a row" is added: the lifted pill, the row staying in place, and the insertion line.
  - "Dropping below the last tab" is added: it lands at the end of Today.
  - "Selecting on the press" is added: a tab's row selects its tab when the mouse button goes down.
  - "Pressing a row" is added: a tab's row and "New Tab" shrink while the mouse button is down.

## Impact

- **Size.** The sidebar's SwiftUI views are about 5,000 lines across `SidebarView.swift`, `PinsViews.swift`, `FolderViews.swift`, `SpaceHeaderView.swift`, `SpaceSwitcher.swift`, `NewSpaceForm.swift`, `UpdateBannerView.swift`, `FavoritesDropArea.swift`, `IconButton.swift`, `PinnedExtensions.swift` and the rows in `SplitViews.swift`. Phases 2 to 8 rewrite them.
- **`ClairUI` only.** `ClairHost.h` and the engine don't change, so the engine key stays and no engine build is needed.
- **`native/ClairUI/SidebarView.swift`:** `TabList` keeps working out its rows and hands them to a new table view. `PinnedSectionReveal`, `ScrollerControlSize` and the list-height plumbing between `SidebarView`, `SpacePager`, `SpacePage` and `TabList` go.
- **`native/ClairUI/FolderViews.swift`:** `FolderDropArea`, `FolderDropView` and `TableMenuInstaller` go; the table takes those drops and that menu.
- **`native/ClairUI/SpaceHeaderView.swift`:** the band while a drag is over it. The rows (`TabRow`, `PinRow`, the split rows, `NewTabRow`) gain the pressed size and the split preview, and the tab rows lose their own click, which the table's press replaces.
- **`native/ClairUI/FavoritesDropArea.swift`:** the drop zone's area reaches 10 pt above its box.
- **`PinsLogic.listDrop` and `PinsLogic.pinnedRows`** are reused as they are.
- **Unit tests:** new tests for the row differences the table animates and for the table's drop places.
- **`native/ClairUI/PinsViews.swift` and `BrowserWindowController+Pins.swift`:** `SidebarDropTarget` gains the drop on a tab's row, which calls the existing `split(tab:with:side:)`.
- **`BrowserWindowController`:** the sidebar is a view controller's view in place of `NSHostingView<SidebarView>`, and the controls' frames for popovers come from the views themselves.
- **`PageToolbar.swift` and `SiteControlCenter.swift`:** unchanged but for the wrappers they use for the shared controls.
- **Runtime suite:** every phase alters views it drives, so each runs the quality checks on its branch. The rows keep their accessibility identifiers. `SplitViewTests` gains the drop on a row, and `FoldersTests`' drags onto an open folder's row aim at its lower half. `FoldersTests` and `NativeWindowTests` drag rows, so they cover the table's drops. Views the suite drives change, so the quality checks run on the branch before merging.
- **Arc references:** probed on 2026-12-01 in Arc 1.174.2, in this change's `arc-reference/`, with the spike that tried the table. The list is also compared with the screenshots in `ship-plain-ungoogled-build`'s, `add-tab-folders`' and `add-split-view`'s `arc-reference/`.
- **Probe tooling:** `tests/probe/tools/drag.swift` captures a screenshot at each point of a path (`shots:`), and `record.sh` records while a command runs (`--run`).
- **Release notes:** a Changie fragment, as folders now animate and rows respond to a press.
