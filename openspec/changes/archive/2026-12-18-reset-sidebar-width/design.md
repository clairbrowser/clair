# Design

## Context

The sidebar is the first item of the window's split view (adopt-idiomatic-appkit-window D3). Its divider takes no room and has a 6-point grip across the sidebar's edge; `BrowserSplitView` tracks a drag in `mouseDown`, and the model's `sidebar.width` is the chosen width, which `SidebarPreferences` stores for new windows.

## Decisions

### D1. The default is Arc's reset width, 228 points

After a double-click on its sidebar's edge, Arc's `StorableWindows.json` records `"sidebarWidth" : 228`, which is already `SidebarState.defaultWidth`, the width a first window opens with. The reset chooses that width.

### D2. The split view reports the double-click

The split view gets a press only on the divider's grip, so `BrowserSplitView.mouseDown` takes a press whose `clickCount` is 2 as the reset, reports it through `onDoubleClick` and doesn't track it. The first press is tracked as any press, and chooses nothing when the pointer doesn't move. The controller writes the default to the model, whose `ModelEffect` moves the chosen-width constraint, and stores it with `SidebarPreferences`, as a drag's end does. It does nothing while the item is collapsed or moving, when there is no grip.

The reset isn't animated: Arc's moves the edge at once.

### D3. Pinned tiles draw a 16-point icon

Measured in a screenshot of Arc's sidebar at 2 px a point: 28-point tiles 8 points apart, as Clair's, and a 32-pixel, 16-point icon (1Password's), where `arc-site-control-center` D1 has 18. `PinnedExtensionsGrid.iconSize` becomes 16. The Site Control Center's tiles use the same constant, so their icons are 16 points too, the same as the toolbar's (`Metrics.IconButton.toolbarExtensionGlyph`): an extension's icon is one size wherever Clair shows it.
