# Tasks

## 1. The engine's tab keys

- [ ] 1.1 Add `engine/overlay/chrome/browser/clair/clair_space_shortcut.{h,mm}` with the preferences key and a function that says whether Spaces use Cmd, anything but `"command"` meaning Ctrl (design D1, D2), and list it in the overlay's build file; verify the patch check applies and the file is in the engine's sources
- [ ] 1.2 Add `engine/patches/clair/space-shortcut-modifier.patch`, listed in `engine/patches/series`, that adds the Ctrl digit rows after the Cmd rows and skips the Spaces' modifier's select-tab items in `CommandForKeyEvent` (design D2); verify it applies to the source in `/Volumes/My Shared Files/clair` with `patch --dry-run`, and that `space-shortcuts.patch` still applies before it
- [ ] 1.3 Add `kClairSpaceShortcutTag` to `native/ClairHost.h`, and in `ClairCommandDispatcherDelegate`'s `prePerformKeyEquivalent` run the enabled main menu item with that tag whose key equivalent fires for the event, after the keyboard-lock and Hide Sidebar checks; let `ExecuteCommand` run a select-tab command before the first responder when `ClairBrowserWindow` says the shown Space has that row (design D7); verify the overlay compiles in the engine build of 1.4
- [ ] 1.4 Push the branch and build its engine with `gh workflow run engine.yml -f ref=<branch>`; verify the run publishes `chromium-engine-<key>` for the branch's key

## 2. The preference and the Space's keys in ClairUI

- [ ] 2.1 Add `SpaceShortcutPreference` with the key, the two choices, the label, the choices' titles and the subtitle as catalog lookups with translators' comments (design D1, D6); verify with a unit test that pins the key and the two stored values, that a missing value and an unknown value read as Ctrl, and that each choice's subtitle interpolates the other choice's title
- [ ] 2.2 Add the function in `SpacesLogic` that answers a Space's keys for an index and a modifier, and use it in `switcherItems` and `SpacesMenu.rebuild()` in place of `⌃` and `.control` (design D3); verify with a `SpacesLogic` test of the first, ninth and tenth Space under each modifier, and a `SpacesMenu` test that the second Space's item has Cmd+2 with Cmd chosen
- [ ] 2.3 Put `kClairSpaceShortcutTag` on the first nine Spaces' menu items in `SpacesMenu.rebuild()` and on no other item (design D7); verify with a `SpacesMenu` test of ten Spaces that the first nine items have the tag and the tenth doesn't, and that the test pins the tag's value against `ClairHost.h`
- [ ] 2.4 Carry the modifier in the window model, refreshed in `BrowserWindowController`'s `UserDefaults` observer, read it where the footer builds the switcher's items, and rebuild `SpacesMenu` on the same change (design D4); verify with an observation test that changing the model's modifier changes an item's tooltip keys after a layout pass with nothing telling it, and a test that the menu's key equivalents change without the menu opening

## 3. The Settings row

- [ ] 3.1 Add the "Shortcut for Spaces" picker with its subtitle in a `Section` of its own above the auto-close picker's in `GeneralSettingsView`, with the identifier `clair.spaceShortcutPicker` (design D5); verify with `scripts/run-local.sh` that the row shows in a card of its own between the first card and the "Automatically close unpinned tabs" card, that the subtitle changes with the choice, and that VoiceOver reads the label, the value and the subtitle
- [ ] 3.2 Sync `Localizable.xcstrings` and run `scripts/check-localization.sh`; verify the check passes and the catalog holds the four new strings with their comments
- [ ] 3.3 Describe the preference in `docs/native-window.md` where it describes the Settings window's preferences or the Space switcher's tooltip; verify the section reads true against the code

## 4. The keys at runtime

- [ ] 4.1 Add runtime tests to `tests/runtime/ClairRuntimeTests/SpacesTests.swift` for the `spaces` scenarios: the default, Cmd for Spaces, Ctrl for tabs, the last tab, and a change while a window is open; verify they pass against the branch's engine, in the group `.github/scripts/quality/runtime-test-group.sh` gives the class
- [ ] 4.2 Add runtime tests for "Number shortcuts come before the page" with a test page that handles the key, prevents its default and records it: the Spaces' key, the tabs' key, both with Cmd chosen for Spaces, the last tab, a number past the last Space, a number past the last row, and an incognito window; verify they pass against the branch's engine
- [ ] 4.3 Add a runtime test that the Settings row shows the default, keeps a choice across a relaunch and shows Ctrl for a stored value that isn't a choice; verify it passes

## 5. Making room during a reorder drag

- [ ] 5.1 Record Arc's reorder drag in its switcher with `tests/probe/record.sh`, in a whole and in a compact strip, and note in this change's `arc-reference/README.md` when a passed item starts to move, how far and for how long; verify the notes name the frames they were read from, and correct design D8 and the `sidebar` delta where Arc differs
- [ ] 5.2 Add the function in `SpacesLogic` that answers each item's offset for a dragged index, a target and the items' widths (design D8); verify with a test of none passed, one passed, two passed in each direction, and a wide dragged item among narrow ones
- [ ] 5.3 Set the passed items' `dragOffset` in `SpaceSwitcherView.drag`, animated over `motion` and at once with Reduce Motion, settle the dragged item into the gap on the drop, and slide every item back on Esc (design D8); verify with `SidebarFooterTests` that dragging the third of three items past the second moves the second's layers by the third's width and leaves the first's, that dragging back clears it, that Esc clears every offset and leaves the order, that the items' frames on screen are the same just before and just after the drop's update, and that `reducesMotion` answering true adds no animation
- [ ] 5.4 Describe the drag's offsets in `docs/native-window.md` where it describes the switcher, and correct `SpaceSwitcherView`'s header comment; verify they read true against the code
- [ ] 5.5 Record a reorder drag in Clair with `tests/probe/record.sh`, in a whole and in a compact strip; verify frame by frame against `arc-reference/README.md` that the passed items make room and that nothing jumps on the drop

## 6. Checks

- [ ] 6.1 Run the `ClairUITests` suites that cover `SpacesLogic`, `SpacesMenu`, the sidebar footer and the Settings window; verify they pass
- [ ] 6.2 Run `tests/probe/compare.sh --states` with the switcher's tooltip state and `tests/probe/resize-walk.sh --states` with the states that show the switcher; verify the tooltip is unchanged with the default and no layout fault is reported
- [ ] 6.3 Add the Changie fragments with `changie new` and run `openspec validate --all --strict`; verify `changie` lists the fragment and validation passes

## Workflow follow-up

- Sync the delta specs into `openspec/specs/` and archive the change in the same pull request.
- Before queueing the pull request, check whether `main` changed an engine input since the branch was cut, and build the rebased branch's engine if it did.
