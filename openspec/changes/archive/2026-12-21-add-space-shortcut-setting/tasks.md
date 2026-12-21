# Tasks

## 1. The engine's tab keys

- [x] 1.1 Add `engine/patches/clair/space-shortcut-modifier.patch`, listed in `engine/patches/series`, that adds the Ctrl digit rows after the Cmd rows, reads the preferences key with anything but `"command"` meaning Ctrl, and skips the Spaces' modifier's select-tab items in `CommandForKeyEvent` (design D1, D2); verify it applies to the source in `/Volumes/My Shared Files/clair` with `patch --fuzz=0 --dry-run`
- [x] 1.2 Add `kClairSpaceItemTag` to `native/ClairHost.h`, and in `ClairCommandDispatcherDelegate`'s `prePerformKeyEquivalent` run the main menu item with that tag whose key equivalent fires for the event and whose target says it's enabled, after the keyboard-lock and Hide Sidebar checks (design D7); verify the overlay compiles in the engine build of 1.4
- [x] 1.3 Let `ExecuteCommand` run a select-tab command before the first responder when `ClairBrowserWindow::HasRowForTabCommand` says the shown Space has that row, from the rows `ExecuteTabCommand` steps through (design D7); verify the overlay compiles in the engine build of 1.4
- [x] 1.4 Push the branch and build its engine with `gh workflow run engine.yml -f ref=<branch>`; verify the run publishes `chromium-engine-<key>` for the branch's key

## 2. The preference and the Space's keys in ClairUI

- [x] 2.1 Add `SpaceShortcutPreference` with the key, the two choices, the label, the choices' titles and the subtitle as catalog lookups with translators' comments (design D1, D6); verify with a unit test that pins the key and the two stored values, that a missing value and an unknown value read as Ctrl, and that each choice's subtitle interpolates the other choice's title
- [x] 2.2 Add the function in `SpacesLogic` that answers a Space's keys for an index and a modifier, and use it in `switcherItems` and `SpacesMenu.rebuild()` in place of `⌃` and `.control` (design D3); verify with a `SpacesLogic` test of the first, ninth and tenth Space under each modifier, and a `SpacesMenu` test that the second Space's item has Cmd+2 with Cmd chosen
- [x] 2.3 Put `kClairSpaceItemTag` on the Spaces' menu items in `SpacesMenu.rebuild()` and on no other item (design D7); verify with a `SpacesMenu` test of ten Spaces that every Space's item has the tag, that only the first nine have a key equivalent, and that the tag's value is `ClairHost.h`'s
- [x] 2.4 Carry the modifier in the window model, refreshed in `BrowserWindowController`'s `UserDefaults` observer, read it where the footer builds the switcher's items, and rebuild `SpacesMenu` on the same change (design D4); verify with an observation test that changing the model's modifier changes an item's tooltip keys after a layout pass with nothing telling it, and a test that the menu's key equivalents change without the menu opening

## 3. The Settings row

- [x] 3.1 Add the "Shortcut for Spaces" picker with its subtitle in a `Section` of its own above the auto-close picker's in `GeneralSettingsView`, with the identifier `clair.spaceShortcutPicker` (design D5); verify with the runtime test of 4.3 that the row shows between the first card and the "Automatically close unpinned tabs" menu, that its label and subtitle read through the accessibility tree, and that the subtitle changes with the choice
- [x] 3.2 Sync `Localizable.xcstrings` and run `scripts/check-localization.sh`; verify the check passes and the catalog holds the four new strings with their comments
- [x] 3.3 Describe the preference in `docs/native-window.md` where it describes the Settings window's preferences or the Space switcher's tooltip; verify the section reads true against the code

## 4. The keys at runtime

- [x] 4.1 Add `tests/runtime/pages/keys.html`, a page that takes Ctrl and Cmd with a number for itself and keeps what it gets, and `SpaceShortcutTests` with a test of the `spaces` scenarios: the default, Cmd for Spaces, Ctrl for tabs, the last tab, and a change while a window is open; verify it passes against the branch's engine
- [x] 4.2 Cover "Number shortcuts come before the page" in the same tests: the Spaces' key, the tabs' key, both with Cmd chosen for Spaces, the last tab, a number past the last Space, a number past the last row, and an incognito window; verify they pass against the branch's engine
- [x] 4.3 Cover the Settings row in the same tests: the default, its place and its subtitle, a choice kept across a relaunch, and Ctrl for a stored value that isn't a choice; verify they pass

## 5. Making room during a reorder drag

- [x] 5.1 Add the function in `SpacesLogic` that answers each item's offset for a dragged index, a target and the items' widths (design D8); verify with a test of none passed, one passed, two passed in each direction, and a wide dragged item among narrow ones
- [x] 5.2 Set the passed items' `dragOffset` in `SpaceSwitcherView.drag`, animated over `motion` and at once with Reduce Motion, settle the dragged item into the gap on the drop, and slide every item back on Esc (design D8); verify with `SidebarFooterTests` that dragging the third of three items past the second moves the second's layers by the third's width and leaves the first's, that dragging back clears it, that Esc clears every offset and leaves the order, that the items' frames on screen are the same just before and just after the drop's update, and that `reducesMotion` answering true adds no animation
- [x] 5.3 Describe the drag's offsets in `docs/native-window.md` where it describes the switcher, and correct `SpaceSwitcherView`'s header comment; verify they read true against the code

## 6. Checks

- [x] 6.1 Run the `ClairUITests` suites that cover `SpacesLogic`, `SpacesMenu`, the sidebar footer and the Settings window; verify they pass
- [x] 6.2 Add the Changie fragments with `changie new` and run `openspec validate --all --strict`; verify `changie` lists the fragment and validation passes

## Workflow follow-up

- Not done here, at the author's word to keep to the tests the change needs: recording Arc's reorder drag with the probe to compare its timing and threshold (design D8), and probe runs of the switcher's states. No view was added or converted, and no constraint changed.
- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request.
- Before queueing the pull request, check whether `main` changed an engine input since the branch was cut, and build the rebased branch's engine if it did.
