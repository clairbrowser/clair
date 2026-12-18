# Tasks

## 1. Resetting the width

- [x] 1.1 Report a double-click on the divider from `BrowserSplitView.mouseDown` without tracking it, and have `BrowserSplitViewController.resetSidebarWidth()` choose `SidebarState.defaultWidth` and store it (design D1, D2); verify with a `SidebarPaneTests` test that a double-click from 400 points gives 228 points in the model, the item and the preferences, and that a drag afterwards still moves the edge
- [x] 1.2 Describe the double-click in `docs/native-window.md`

## 2. The pinned extensions' icons

- [x] 2.1 Draw a pinned tile's icon at 16 points, and keep the Site Control Center's at 18 in a constant of its own (design D3); verify `SidebarTopTests`, `PinnedExtensionsGridTests` and `SiteControlCenterViewTests` pass

## 3. Checks

- [x] 3.1 Run `tests/probe/resize-walk.sh --states shown,widest`; verify it reports no layout fault
- [x] 3.2 Run `tests/probe/compare.sh --states extensions,extensions-hover,extensions-press,extensions-inactive,popover-controls-three` in every mode; verify only the sidebar's extension icons changed, and put the report in the pull request
- [x] 3.3 Add the Changie fragments
