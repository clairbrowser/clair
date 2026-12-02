# Proposal

## Why

Chromium's half of Clair already follows the system language: its menus, context menus and internal pages are translated, and the app bundle carries 82 localizations. Everything `ClairUI` draws is English, written as plain strings that nothing can translate. A French user gets French File and Edit menus beside an English sidebar, Spaces menu and dialogs.

The owner wants to add languages after the MVP by adding translations alone. This change builds what that needs now, while `ClairUI` is small enough to convert in one pass and before more of the window is rewritten in AppKit.

## What Changes

The change lands in two phases, one pull request each. Phase 1 is `ClairUI` only and needs no engine build. Phase 2 changes the engine.

### Phase 1: the string catalog

- **`ClairUI` gets an Xcode String Catalog.** Every piece of text Clair wrote lives in it: menu items, buttons, labels, messages, placeholders, tooltips and accessibility labels. English is the source language, and the only language this change ships.
- **Nothing a user reads in English changes.** The wording stays what the capability specs give.
- **`ClairUI` shows Clair's language when it has it, and English otherwise.** It follows the language Chromium's interface runs in for that launch, never a third one. A string without a translation shows in English.
- **Sentences with counts become whole sentences**, so each language can give its plural forms: the Space deletion message, the import summary's counts and the Manage Spaces rows' accessibility labels.
- **Names Clair gives are in the language shown when they're made**: "New Space", a new folder's "Untitled", and the names an import gives a Space or folder that had none. They're the user's from then on.
- **Clair's menus are in place in every language.** The Spaces menu takes its place after Chromium's View menu without reading that menu's title, which only matches in English.
- **`ClairUI` lays out left to right in every language**, including under a right-to-left system language. Right-to-left languages aren't planned.
- **The merge gate checks that text stays translatable**: every lookup names `ClairUI`'s own bundle, no view shows literal text that bypasses the catalog, every string has a comment for translators, and the catalog lists exactly the strings the source uses. A missing translation never fails it.
- **Tests run in English**, whatever the machine's language: `ClairUI`'s unit tests, the runtime suite and the probe.
- **`docs/` says how to add a string and how to add a language.**

### Phase 2: the engine's Hide Sidebar item

- **View › Hide Sidebar and Show Sidebar read from the catalog.** `ClairUI` makes and titles the item the engine makes today. Its place, Cmd+S and what it does stay the same.

### Not in this change

- Translations, and the choice of languages and their variants.
- Setting up a translation service such as Crowdin.
- Right-to-left support.
- Chromium's own text, which Chromium already translates.
- The alert shown when `ClairUI` can't be loaded, which can't read `ClairUI`'s catalog and stays English.
- The website, release notes and `CHANGELOG.md`.

## Capabilities

### New Capabilities

- `localization`: the language of Clair's native interface: where its text comes from, which language it shows beside Chromium's translated interface, what shows when a translation is missing, how counts and names are worded, and its layout direction.

### Modified Capabilities

- `build-pipeline`: the merge gate also checks that the native layer's text stays translatable, and the native layer's tests run in English on any machine.

## Impact

- `native/ClairUI/Localizable.xcstrings` (new) and `native/ClairUI.xcodeproj/project.xcproj`: the catalog and the build settings that fill and compile it.
- `native/ClairUI/*.swift` and `native/ClairUI/Import/*.swift`: about 280 strings become catalog lookups, most of them in the logic files (`PinsLogic`, `SpacesLogic`, `SplitLogic`, `LinkRulesLogic`, `ImportFlow`) and the menus. `SpacesMenu` finds the View menu by a command tag. It overlaps `migrate-sidebar-to-appkit`, which rewrites the sidebar's views.
- `native/ClairUITests/`: the tests keep asserting the English text. New tests cover the plural sentences and the names Clair gives.
- `scripts/check-localization.sh` and its test (new), run by `ci.yml`'s native layer job.
- `native/ClairUI.xcodeproj` and `tests/runtime/ClairRuntimeTests.xcodeproj` schemes, `tests/runtime/ClairRuntimeTests/Harness.swift` and `tests/probe/launch-clair.sh`: English for every test run, and a language option for the probe.
- Phase 2: `engine/overlay/chrome/browser/clair/window/clair_window_hooks.mm`, `clair_native_window.{h,mm}` and `native/ClairHost.h`. The engine key changes, so it needs an engine build.
- `docs/native-window.md` and `CLAUDE.md`: the localization section and the rule for new strings.
- A Changie fragment only if a user sees a difference: the Spaces menu's place, or the layout direction, under a system language where they were wrong.
