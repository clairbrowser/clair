# Proposal

## Why

`add-localization-support` made `ClairUI`'s text translatable, and left two gaps that its specs record as exceptions. The engine still holds English that Clair wrote, which no translation can reach. And the merge gate passes any text shown through `Text(verbatim:)` unexamined, and doesn't look at AppKit's ways of showing a literal at all, which matters more with each view `migrate-sidebar-to-appkit` moves to AppKit. Closing both now keeps the promise that adding a language takes only its translations.

## What Changes

The change lands in two phases, one pull request each. Phase 1 is the merge gate and needs no engine build. Phase 2 changes the contract and the engine.

### Phase 1: the merge gate

- **Wording marked verbatim fails.** `Text(verbatim:)` stays the form for text that isn't Clair's: a value, such as a page's title, or a literal sign, such as "/". A literal with a word in it fails the gate.
- **AppKit literals fail.** The gate also rejects a plain literal given to AppKit's text-showing forms: a label, a button, an alert's text, a title, a tooltip or a placeholder.
- Any wording these find in `ClairUI` today becomes a catalog lookup.

### Phase 2: the engine's text

- **The engine asks `ClairUI` for the text Clair wrote**, through one new method in the contract, and so shows it in the language `ClairUI` shows:
  - Bookmarks › "Bookmark This Page…" and "Edit Bookmark…";
  - the notice while a page hides the pointer, "Your cursor is hidden. Press esc to show cursor.";
  - the alert that names extensions turned off as malware.
- **The first Space of a new installation is named in the language shown**, as every other name Clair gives is. It is "Home" in English, and stays the user's from then on.
- Nothing an English user reads changes.

### Not in this change

- The alert shown when `ClairUI` can't be loaded stays English: it shows because `ClairUI`, and with it the catalog, didn't load.
- Translations.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `localization`: the Bookmarks titles and the first Space's name stop being English-only exceptions, and the pointer notice and the malware alert are named as translatable.
- `build-pipeline`: the merge gate fails for Clair's wording marked verbatim and for literals given to AppKit's text-showing forms.

## Impact

- `scripts/check-localization.sh` and its test: the two new checks. `docs/native-window.md` and `CLAUDE.md`: what the check enforces.
- `native/ClairUI/`: lookups for whatever the new checks find, and for the engine's six strings, in `Localizable.xcstrings`.
- `native/ClairHost.h`: one method on `ClairUIEntryPoint` and the list of texts it serves. The engine key changes, so phase 2 needs an engine build.
- `engine/overlay/chrome/browser/clair/`: `clair_native_layer.{h,mm}` (the engine's side of the method), `window/clair_native_window.mm`, `window/clair_browser_window.mm`, `window/clair_extension_error_ui.mm` and `clair_space_store.{h,mm}` (its callers).
- `native/ClairUITests/` and `tests/runtime/ClairRuntimeTests/`: tests for the method, and a runtime test that the engine's text comes from the catalog.
- No Changie fragment: nothing a user reads in English changes, and no translation ships.
