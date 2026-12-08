# Tasks

## 1. Tabs after Spaces

- [ ] 1.1 Give `TabsMenu.install` the Spaces menu (design D1): insert Tabs just after the item whose submenu it is, else after View (`PinsMenu.viewMenuTag`), else before Window. Update the Tabs title's translator comment ("after Spaces"). Pass `SpacesMenu.menu` from `NativeLayer.startInApp()`. Verify with `TabsMenuTests`: Tabs lands after Spaces in a menu bar with Spaces, after View without it, and isn't installed twice; `ClairUI`'s unit tests pass in CI.

## 2. The Help menu

- [ ] 2.1 Delete Chromium's Clair Help in `clair::InstallNativeWindowMenus()` (`clair_window_hooks.mm`): remove the item tagged `IDC_HELP_PAGE_VIA_MENU` from `NSApp.helpMenu` (design D2). Verify by the engine building in `engine.yml` and the runtime check in 3.1.
- [ ] 2.2 Add `native/ClairUI/HelpMenu.swift` (design D3): Visit Website, Improve Translation and Send Feedback, appended to the Help menu once, each opening its URL through `ClairHost.open(_:)`, always enabled, with string catalog lookups and translator comments. Install it from `NativeLayer.startInApp()`, logging an error when `NSApp.helpMenu` is nil. Verify with a new `HelpMenuTests`: the three items in order with their titles, installing twice adds nothing, and choosing each asks the host to open its URL; `ClairUI`'s unit tests pass in CI.
- [ ] 2.3 Sync `Localizable.xcstrings` with the new strings and the changed comment. Verify by `scripts/check-localization.sh` passing in the merge gate.

## 3. Runtime checks, docs and release notes

- [ ] 3.1 Add a runtime test: the menu bar's Spaces, Tabs and History come in that order; the Help menu has Visit Website, Improve Translation and Send Feedback, in that order, and no Clair Help; choosing Send Feedback opens a tab whose URL is the issue chooser. Verify by the suite passing in `quality.yml`.
- [ ] 3.2 Update `docs/native-window.md`'s "Chromium's menus by tag, not title" (Tabs is found after the Spaces menu, the Help menu through `NSApp.helpMenu`). Verify by reading the page.
- [ ] 3.3 Add a Changie fragment (`changie new`) for the Help menu's links and the Tabs menu's new place. Verify that `.changes/unreleased/` holds it.
- [ ] 3.4 Run CI and `quality.yml` on the last push, with the engine for its key published. Verify that both pass.

## Workflow follow-up

- After the implementation PR merges, one docs-only PR ticks the tasks the last checks verified, syncs the delta specs and archives the change.
