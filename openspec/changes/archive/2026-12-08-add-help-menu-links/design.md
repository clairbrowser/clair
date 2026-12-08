# Design

## Context

Chromium builds the menu bar in `main_menu_builder.mm`: App, File, Edit, View, History, Bookmarks, Profiles, Tab, Window, Help. At start-up, `ClairUI` inserts its own menus (`NativeLayer.startInApp()`), then the engine's `clair::InstallNativeWindowMenus()` (`clair_window_hooks.mm`) deletes the Profiles and Tab menus and hides the items of features the native window doesn't host. Today `SpacesMenu` goes after View, found by its tag, and `ExtensionsMenu` and then `TabsMenu` go before Window, so the bar reads Clair, File, Edit, View, Spaces, History, Bookmarks, Extensions, Tabs, Window, Help.

Outside Google Chrome's branding, Chromium's Help menu holds one item, "Clair Help" (`IDS_HELP_MAC`, command `IDC_HELP_PAGE_VIA_MENU`, Shift+Cmd+/ from `accelerators_cocoa.mm`). Its title is in Chromium's language and the Help menu item has no tag; Chromium sets `NSApp.helpMenu` to its submenu.

## Goals / Non-Goals

**Goals:**
- Tabs right after Spaces.
- No Clair Help, and no shortcut that opens Chromium's help page.
- Visit Website, Improve Translation and Send Feedback in the Help menu, opening Clair's website, its Crowdin project and GitHub's issue chooser.

**Non-Goals:**
- Chromium's `chrome://help` links outside the menu bar.
- A feedback form inside Clair.

## Decisions

### D1. Tabs is installed after the Spaces menu
`TabsMenu.install(in:after:)` takes the Spaces menu and inserts Tabs just after the item whose submenu it is. If that item is missing, it goes after View, found by `PinsMenu.viewMenuTag`, and failing that before Window, as now. `NativeLayer` passes its `SpacesMenu`'s menu. Finding Spaces by its menu, not its title, keeps it working in every language, as View and Window are found by their tags (add-localization-support D9).

*Alternative:* insert Tabs at a fixed index after View. Rejected: it breaks as soon as another menu is inserted after View before Tabs.

### D2. The engine deletes Clair Help
`InstallNativeWindowMenus()` removes the item tagged `IDC_HELP_PAGE_VIA_MENU` from `NSApp.helpMenu`, as it deletes the Tab and Profiles menus: the engine takes away Chromium's menu items, and `ClairUI` adds Clair's. Deleting it, rather than hiding it, also takes away its key equivalent, which a hidden item would still fire, and keeps it out of the Help menu's search results.

*Alternatives:* adding the command to `ClairIsRemovedCommand()`, which hides the item and clears its key: rejected, as a hidden item stays in the menu, and the command list is for features the native window doesn't host. Removing the item from `ClairUI`: rejected to keep one place that removes Chromium's items. A patch to `BuildHelpMenu()`: rejected, as the overlay hook does the same without a patch to rebase.

### D3. A `HelpMenu` in `ClairUI` adds the three links
`HelpMenu` appends Visit Website, Improve Translation and Send Feedback to `NSApp.helpMenu`, once, each with its own target and an action that calls `ClairHost.open(_:)`. That opens the URL in a new foreground tab of the most recently active browser window, or a new window if none is open (as the About window's links do), so the items are always enabled and need no window. The URLs are constants on `HelpMenu`. The items carry tags from a base of Clair's own, clear of Chromium's command IDs and the other menus', so a test can find them.

If `NSApp.helpMenu` is nil, `NativeLayer` logs an error and adds nothing.

## Risks / Trade-offs

- [Chromium adds items to its Help menu in a later version] → they would show beside Clair's. The runtime test that lists the Help menu's items fails, and the engine update removes them.
- [The engine change rebuilds the engine] → an incremental build on the self-hosted Mac; the patch check runs once for the key.
