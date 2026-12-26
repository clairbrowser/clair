# Tasks

## 1. The menus' logic

- [ ] 1.1 Reorder `todayMenu`, `pinnedMenu` and `favoriteMenu` in `PinsLogic.swift`, with Move to › and Remove Pin, and drop the parameters they no longer read. Verify with `PinsTests` updated to each spec scenario's items, failing first.
- [ ] 1.2 Reorder `splitMenu` for the three kinds, with the "Tabs" heading and page titles cut at 25 characters. Verify with tests of each kind, of incognito, and of titles of 25 and 26 characters.
- [ ] 1.3 Reorder `selectionMenu`, with Remove Pins and Remove, and rename Move to Space in `folderMenu`. Verify with `SelectionTests` and `FoldersTests` for each spec scenario, with and without an open page and a second Space.

## 2. Building and running them

- [ ] 2.1 Add a heading, and an icon on a submenu and on a symbol's action, to `MenuBuilder`. Verify with a test that a heading can't be chosen and that a page without a favicon shows the globe, and by measuring the heading on screen against Dia's numbers in `docs/reference/dia.md`.
- [ ] 2.2 Build Move to › in one place and use it for Today tabs, pinned tabs, splits, selections and folders. Verify with tests of what it lists with one Space, with several, and for a folder.
- [ ] 2.3 Wire Move to › Favorites and Remove Pin for tabs and splits. Verify with tests against the fake host that each calls it with the right pin or tab.
- [ ] 2.4 Add the `remove` selection command and its dialog, and drop `unpin`. Verify with tests of the rows removed, no dialog for empty folders, one dialog for several folders, and Cancel leaving the rows selected.
- [ ] 2.5 In `TabsMenu.swift`, make Move to Space › Move to › with Favorites first, and drop Pin to Favorites from the top level. Verify with `TabsMenuTests` for each spec scenario: one Space, several, a favorite, and an incognito window.
- [ ] 2.6 Sync the string catalog, with plurals for "Remove N items?", and remove the strings nothing uses. Verify with `scripts/check-localization.sh`.

## 3. Tests that drive the app

- [ ] 3.1 Update the runtime tests that choose the moved, renamed or removed items, with one helper for Move to ›, and add one for Remove on a folder and a tab and restoring them. Verify by running each changed test locally with `-only-testing:`.
- [ ] 3.2 Update `tests/probe/compare.sh`, which chooses Move to Space. Verify with `shellcheck -S warning` and by running that state.

## 4. Documents

- [ ] 4.1 Put Arc's Today tab and favorite menu screenshots, cropped to the menu, back in `docs/reference/pictures/` and link them from "Context menus" in `docs/reference/arc-window.md`. Verify that both links open.
- [ ] 4.2 Record in `docs/product.md` where the menus differ from Arc's on purpose: Favorites in Move to ›, and no Close Tab on a pinned tab. Verify by reading it against the specs.
- [ ] 4.3 Add a Changie fragment for the new menus. Verify that its text follows `.changes/README.md`.

## 5. The whole

- [ ] 5.1 Launch Clair with `scripts/run-local.sh`, open every menu in the proposal's table and compare it item by item, in light and dark, with the star and the Spaces' titles lined up. Verify with a screenshot of each in the pull request.

## Workflow follow-up

- Sync the delta specs into `openspec/specs/`, then delete this folder, as `docs/CONTRIBUTING.md` says.
