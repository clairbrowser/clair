# Proposal

## Why

The Help menu offers only Chromium's "Clair Help", which opens a help page Clair doesn't have, and nothing that points people to Clair's website or to where they can actually help: translating Clair in Crowdin, or reporting a problem on GitHub. The Tabs menu sits at the far right, just before Window, away from Spaces, the menu it belongs with.

## What Changes

- **Tabs moves after Spaces.** The menu bar reads Clair, File, Edit, View, Spaces, Tabs, History, Bookmarks, Extensions, Window, Help. Its items stay as they are.
- **Help › Clair Help goes**, with its shortcut, Shift+Cmd+/. The Help menu keeps the search field macOS adds to it.
- **Help › Visit Website**, first, opens `https://clairbrowser.com/`, Clair's website.
- **Help › Improve Translation** opens `https://crowdin.com/project/clairbrowser`, Clair's Crowdin project.
- **Help › Send Feedback** opens `https://github.com/clairbrowser/clair/issues/new/choose`, the repository's issue templates.
- All three open in a new tab of the most recently active browser window, or a new window if none is open, and work without a window.

**Out of scope:**
- A help page or documentation of Clair's own.
- Chromium's `chrome://help` links elsewhere, such as in Settings.
- Sending feedback from inside the app, with screenshots or logs attached.

## Capabilities

### New Capabilities

- `help-menu`: the menu bar's Help menu: what it offers and where its items lead.

### Modified Capabilities

- `tabs-menu`: "Tabs menu items" places the menu just after Spaces, where it said just before Window.

## Impact

- **`ClairUI`:** a new `HelpMenu.swift`; `TabsMenu.swift` installs after the Spaces menu; `NativeLayer.swift` installs both. New strings in `Localizable.xcstrings`.
- **Engine:** `clair_window_hooks.mm` deletes Chromium's Clair Help item from the Help menu, as it deletes the Tab and Profiles menus. The engine key changes, so the engine is rebuilt.
- **Tests:** `TabsMenuTests` and a new `HelpMenuTests`; the runtime suite checks the menu bar's order and the Help menu's items.
