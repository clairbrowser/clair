# Tasks

## 1. The contract and the engine's storage

- [x] 1.1 Add `customIcon` to `ClairTab` and `ClairPin`, and `setIcon(_:forTab:)` and `setIcon(_:forPin:)` to `native/ClairHost.h`, and correct its comments on the calls that copy or pin a tab, or duplicate a split. Add them to `FakeHost.swift`, the fake tab and pin, and `ClairHostObjCxxTests.mm`. Verify that `ClairUITests` builds and `ClairHostObjCxxTests` passes.
- [x] 1.2 Share `CleanIcon` between the Space store, the pin store and the tabs, and store `Pin::custom_icon` as `"icon"` in its `clair.pins` record, with `SetCustomIcon` and the header's format comment updated. Verify in the runtime test of 5.1 that a pin's icon comes back after a relaunch.
- [x] 1.3 Put the name and the icon in `TabLook`, and carry it wherever the name goes: `SpaceTag`, `NewPin`, `Create`, binding and unbinding, `OpenTabInSpace`, `kReplaced`, and pinning a split. Verify that a search for the name alone (`tag->name`, `->name`) in `clair_space_tabs.mm` finds no path that leaves the icon behind.
- [x] 1.4 Save and restore a Today tab's icon in the session tag `clair_icon`, written even when empty, as the name is. Verify in the runtime test of 5.1 that a Today tab's icon comes back after a relaunch.
- [x] 1.5 Implement the two host calls and the two snapshot properties in `clair_native_layer.mm` and `clair_space_tabs.mm`, ignoring tabs of incognito, guest and blank windows. Verify that the engine build of 2.3 compiles them.

## 2. Copies in the engine

- [x] 2.1 Give the copy its source's `TabLook` in `ClairBrowserWindow::DuplicateTab` and `ClairSplits::CopyOfPin`. Verify in the runtime test of 5.2 for an open and a closed pinned tab.
- [x] 2.2 Pass the split's name to `ClairSplits::MakeDuplicate` from `Duplicate` and `DuplicatePinned`, and set it once the split is made. Verify in the runtime test of 5.2.
- [x] 2.3 Push the branch and start its engine build (`gh workflow run engine.yml -f ref=<branch>`). Verify that the run succeeds and `scripts/engine/engine-published.sh` finds an engine for the key `scripts/engine/engine-key.sh` prints.

## 3. Showing a custom icon in ClairUI

- [x] 3.1 Add `TabIcon`, `EmojiImage` and `PageIconView.Icon.emoji`, drawn whole without `FaviconDrawing`. Verify with unit tests that ⚫️ keeps its colour in Dark Mode, that a menu's image of it isn't a template, and that `IconColor` gives 🍏 a green tint.
- [x] 3.2 Return `TabIcon` from `PinsLogic.icon(of:tab:)` and `rowIcon(of:tab:)`, the custom icon first, and add `PinsLogic.icon(of:)` for a tab. Verify with unit tests for a tab, an open pin, a closed pin and a pin away from its pinned URL.
- [x] 3.3 Use them in the Today and pinned rows, split chips, favorite tiles with their ring and fill, the folder popover, drags, the tab switcher, media cards, and the menus that list tabs. Verify that a search for `.favicon` in `native/ClairUI` leaves only the command bar, history, the import, Peek badges and the new functions, and that the suites of those views pass.
- [x] 3.4 Show the custom icon under Back to Pinned URL's hover and while a page loads without a favicon. Verify with a unit test of the row's icon in both states.

## 4. Choosing an icon, and Duplicate, in ClairUI

- [x] 4.1 Add Change Icon… and Remove Icon to `todayMenu`, `pinnedMenu` and `favoriteMenu`, with a flag for a custom icon and none without `canPin`, and run them from `TabMenus` and `PinMenus`. Verify with the menu tests in `PinsTests` for each menu, with and without an icon, and in incognito.
- [x] 4.2 Rename `SpaceIcon` to `EmojiIcon` and let the owner of an `IconPickerView` set its accessibility label. Verify that the Space icon tests pass.
- [x] 4.3 Add `model.iconEdit`, keyed by tab or pin, in `sidebarHold` and exclusive with `renaming`, with the actions that begin and end it. Verify with unit tests that each clears the other, that a revealed sidebar stays out, and in `KeyboardAfterRenameTests` that the keyboard goes back to the page.
- [x] 4.4 Show the picker with its dashed square over the icon of a row and of a tile, and cancel it when the cell is reused. Verify with a layout test and an observation test for the row and the tile, and a test that a list change during an edit gives the emoji to the right tab.
- [x] 4.5 Make `duplicate(pin:)` of a closed pin call `openCopy(ofPin:)` and activate the copy. Verify with a unit test on `FakeBrowser` that it opens one tab, activates it and leaves the pin closed.
- [x] 4.6 Sync the string catalog with the new text and its comments. Verify that `scripts/check-localization.sh` passes.
- [x] 4.7 Add the `New` Changie fragment for custom icons and the `Changed` one for Duplicate. Verify that `changie batch auto --dry-run` shows both.
- [x] 4.8 Say in `docs/product.md` where Clair differs from Arc: emoji only, and no icon for a folder or a whole split. Verify that its entries read as the ones beside them.

## 5. In the packaged app

- [x] 5.1 Extend a relaunch test in `RestoreTests` whose launch fits: with Clair quit, write an icon into a pin's record and a Today tab's session tag, relaunch, and check that both rows show it. Verify that it passes locally with `tests/runtime/run.sh test -only-testing:…`, under the screen lock.
- [x] 5.2 In the same or another existing launch, check that Duplicate copies the name and icon of a Today tab and of a pinned tab, open and closed, and a split's name. Verify that it passes locally the same way.
- [x] 5.3 Try it by hand with `tests/probe/launch-clair.sh` in Light and Dark Mode: pick an icon on a Today tab, a pinned tab in a folder and a favorite, remove one, and compare rows and tiles with `tests/probe/compare.sh`. Verify that the emoji is centred where the favicon was and isn't clipped. (The comparison ran in Light Mode only: Dark Mode's waits for a tab's sound, which the development VM can't play. Dark Mode was checked by eye.)

## Workflow follow-up

- Sync the delta specs into `openspec/specs/`, then delete this change's folder, in the same pull request (`docs/CONTRIBUTING.md`, "Planning: OpenSpec").
