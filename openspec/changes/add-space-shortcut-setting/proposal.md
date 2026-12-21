# Proposal

## Why

Clair switches Spaces with Ctrl+1 to Ctrl+9 and tabs with Cmd+1 to Cmd+9, as Arc does. Someone who moves between Spaces more often than between tabs by number wants the easier Cmd keys for Spaces, and today can't have them. Also, a website that uses Ctrl with a number takes the key before Clair does, so on such a site the Spaces' shortcut does nothing.

## What Changes

- Settings › General gets a row, "Shortcut for Spaces", in a card of its own just above the "Automatically close unpinned tabs" card. Its pop-up menu offers "⌃1, ⌃2, ⌃3…" (the default) and "⌘1, ⌘2, ⌘3…".
- Under the row's label, a subtitle names the keys the tabs then use: "Tabs use ⌘1, ⌘2, ⌘3…", or "Tabs use ⌃1, ⌃2, ⌃3…" with the other choice.
- Whichever modifier the user picks shows the first nine Spaces; the other one selects tabs by number, with 9 selecting the last tab as it does today.
- The Spaces menu's key equivalents and the Space switcher's tooltip show the chosen keys.
- A change applies at once to every open window, without a relaunch, and is kept across launches.
- The Spaces' number shortcut, with whichever modifier is chosen, always goes to Clair and never to the page. Today the page gets it first and can keep it. The tabs' number shortcut stays as it is: the page may use it first.
- The label and the subtitle each stand alone as text, so no language has to fit its word order around the menu.

Customizable shortcuts in general are not part of this change. `design.md` says what this change does to leave that open.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spaces`: the number shortcuts for Spaces and for tabs follow the preference instead of being fixed to Ctrl and Cmd, and the Spaces' one comes before the page.
- `settings-window`: the General page gains the "Shortcut for Spaces" card and its preference, between the first card and the "Automatically close unpinned tabs" card.
- `sidebar`: the Space switcher's tooltip shows the chosen modifier's keys.

## Impact

- **Engine:** one new patch to `chrome/browser/global_keyboard_shortcuts_mac.mm`, a small overlay file that reads the preference, a check in `clair_native_window.mm` that runs a Space's menu item before the page sees the key, and a new menu item tag in `native/ClairHost.h`, which is additive. This changes the engine key, so the branch needs an engine build.
- **ClairUI:** `SettingsWindow.swift`, `SpacesMenu.swift`, `SpacesLogic.swift`, the window controller's observation of preferences, and four new strings in `Localizable.xcstrings`.
- **Data:** one new preferences key, `ClairSpaceShortcutModifier`.
- **Tests:** `ClairUI` unit tests for the preference, the menu and the tooltip, and runtime tests for the keys.
- **Release notes:** a Changie fragment, since the change is user-facing.
