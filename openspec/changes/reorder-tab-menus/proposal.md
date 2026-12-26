# Proposal

## Why

The context menus of tabs, favorites, splits and selections group their items unlike Arc's: Duplicate sits with Copy Link, Rename… and Mute come fourth, and what removes a favorite is in the middle. The author arranged each menu against Arc's captured ones, item by item, and this change makes Clair's match that arrangement.

## What Changes

The menus, with `/` for a divider:

| Kind | Menu |
|---|---|
| Today tab | Copy Link, Pin Tab / Rename…, Mute / Split with Tab ›, Duplicate, Move to › / Close Tab, Close Tabs Below |
| Pinned tab | Copy Link / Rename…, Mute, Edit Pinned Page › / Split with Tab ›, Duplicate, Move to › / Remove Pin |
| Favorite | Copy Link / Rename…, Mute, Edit Pinned Page › / Split with Tab ›, Duplicate / Remove Favorite |
| Today split | Separate Tabs, Pin Tab, Rename… / **Tabs**, a submenu per page / Duplicate, Move to › / Close Split View, Close Tabs Below |
| Pinned split | Separate Tabs, Rename… / **Tabs**, a submenu per page / Duplicate, Move to › / Remove Pin |
| Favorited split | Separate Tabs, Rename… / **Tabs**, a submenu per page / Duplicate / Remove Favorite |
| Several Today tabs | Copy Links, Pin Tabs / Mute, Duplicate, Move to ›, New Folder with N Items / Close Tabs |
| Several pinned tabs | Copy Links / Mute, Duplicate, Move to ›, New Folder with N Items / Remove Pins |
| Pinned and Today tabs | Copy Links / Mute, Duplicate, Move to ›, New Folder with N Items / Close Tabs |
| Several, with a folder | Copy Links / Move to ›, New Folder with N Items / Remove |

- **Move to › takes in Pin to Favorites.** It lists Favorites, beside a star, then a divider and the other Spaces, and replaces both Move to Space › and Pin to Favorites. With one Space it lists Favorites alone. With a folder selected it lists only Spaces, since favorites hold no folders.
- **Remove always deletes.** Remove Pin, Remove Pins and Remove take the item out of the sidebar and close its page, as Remove Favorite and the × called "Remove Pin" do. Restore Last Closed Tab brings it back.
- **Remove with a folder selected** removes the folders and the tabs, where Close Tabs only closed pages. It shows with no page open too, and asks once when a selected folder has tabs in it.
- **A split's pages** are under a disabled "Tabs" heading in Dia's style, small, bold and light grey, each with its icon, and a title longer than 25 characters is cut there with an ellipsis.
- **The Tabs menu follows.** Its Move to Space › becomes Move to ›, with Favorites first in it, and Pin to Favorites leaves the menu's top level. With one Space, Move to › is now enabled there, for Favorites.
- **A folder's own menu** says Move to › in place of Move to Space ›.

What leaves the menus, and where it still is:

- **Unpin Tab and Unpin Tabs:** Cmd+D, Tabs › Unpin Tab and dragging below the divider. For several tabs, dragging only.
- **Close Tab on a pinned tab or favorite, and Close Split View on a pinned or favorited split:** Cmd+W and, on a pinned row, the − button, both only on the selected one. So a pinned tab or favorite whose page is open but not shown has to be selected before its page can be closed. A pinned split's row still closes with a middle-click.

Not changed: the Tabs menu keeps Pin Tab, which reads Unpin Tab on a pinned tab. Close Tabs on pinned and Today tabs together still keeps the pins. Arc's Share, Change Icon… and Customize Page… aren't added.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: the Today tab's menu.
- `pinned-tabs`: the pinned tab's menu, Remove Pin in it, and no Close Tab in it.
- `favorites`: the favorite's menu, Move to › Favorites, and no Close Tab in it.
- `split-view`: the menus of a Today, pinned and favorited split, and the heading, icons and shortened titles of their pages.
- `tab-selection`: the menus of selected rows, and Remove with its dialog.
- `spaces`: Move to › in place of Move to Space, with Favorites first.
- `tab-folders`: Move to › in a folder's menu.
- `profiles`: the renamed menu item.
- `tabs-menu`: Move to › in place of Move to Space › and Pin to Favorites.

## Impact

- **`ClairUI`:** the menu logic in `PinsLogic.swift`; what builds the menus, in `TabListMenus.swift`, `PinsViews.swift`, `SplitViews.swift`, `SelectionMenus.swift`, `MenuBuilder.swift` and `TabsMenu.swift`; the selection's commands in `BrowserWindowController+Selection.swift`; a dialog page in `PinDialogs.swift`; and new strings in the catalog.
- **Tests:** the menu tests in `ClairUITests`, the runtime tests that choose the moved or renamed items, and `tests/probe/compare.sh`, which chooses Move to Space.
- **Reference notes:** Dia's "Tabs" heading is measured in `docs/reference/dia.md`, in words and numbers only. The two Arc screenshots of a Today tab's and a favorite's menu go back into `docs/reference/pictures/`, since Arc can't be captured again.
- **`ClairHost.h` and the engine:** no change, so no engine build.
