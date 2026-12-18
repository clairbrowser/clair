# Proposal

## Why

In Arc, a double-click on the sidebar's edge puts the sidebar back at its default width; in Clair it does nothing, so a user who has dragged the sidebar wide or narrow has no exact way back. And the icons of the sidebar's pinned extensions are drawn at 18 points where Arc draws them at 16, so they look heavy in their tiles.

## What Changes

- A double-click on the sidebar's trailing edge, where the resize pointer shows, sets the sidebar to its default width, 228 points, as Arc's reset does. The width is remembered for new windows, as a drag's is. The window's size and the page's minimum still win over it.
- A pinned extension's tile in the sidebar draws its icon at 16 points, as in Arc, in the same 28-point tile. So does a tile in the Site Control Center, the same size as in the toolbar.

Not in this change: an animation of the reset, and a double-click on a split's divider.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: a double-click on the edge resets the width; the pinned extensions' icons are 16 points.
- `site-control-center`: an extension's tile draws its icon at 16 points.

## Impact

- `native/ClairUI`: `BrowserSplitView` and `BrowserSplitViewController` (`BrowserSplitViewController.swift`), `PinnedExtensionsGrid` and `ExtensionButtonView` (`PinnedExtensions.swift`).
- `native/ClairUITests`: `SidebarPaneTests`.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
