# Design

"`add-localization-support` D*n*" below is a decision in that change's archived `design.md`.

## Context

See proposal.md for why, and `specs/localization/spec.md` and `specs/build-pipeline/spec.md` for the behavior.

**Clair today:**
- **The check.** `scripts/check-localization.sh` (`add-localization-support` D12) masks comments and string contents, then matches SwiftUI's literal-taking forms (`Button("`, `.help("`, `NSMenuItem(title: "` and so on). It passes every `Text(verbatim:)`, and has no pattern for AppKit's own forms: `NSTextField(labelWithString:)`, `NSButton(title:)`, `addButton(withTitle:)`, or an assignment to `title`, `stringValue`, `toolTip`, `messageText`, `informativeText` or `placeholderString`.
- **What those forms hold now.** `ClairUI` has two `Text(verbatim:)` calls, the literal "/" and an interpolated " — \(domain)", and one AppKit literal, an empty label. So neither new check finds wording today.
- **English the engine holds**, found by reading every literal in `engine/overlay` and the added lines of `engine/patches/clair`:
  - `window/clair_native_window.mm`: "Bookmark This Page…" and "Edit Bookmark…", set on Chromium's Bookmarks item each time the menu validates.
  - `clair_space_store.h`: `kFirstSpaceName`, "Home", given to the one Space the store makes when Local State holds none.
  - `window/clair_browser_window.mm`: "Your cursor is hidden. Press |esc| to show cursor.", passed to `ClairUI`'s notice, which draws `|esc|` as a key.
  - `window/clair_extension_error_ui.mm`: "“<name>” contains malware and was turned off for your safety." and "These extensions contain malware and were turned off for your safety.", passed to `ClairUI`'s dialog.
  - `clair_native_layer.mm`: the couldn't-start alert, which stays as it is.
  - `clair_importer.mm`: "Imported" and "Folder", which `ClairUI`'s import plan already fills in before the engine sees an empty name (`add-localization-support` D8).
- **Order at start-up.** `StartNativeLayer` loads `ClairUI.framework` and sets the entry point before it calls `+startWithHost:`, and its own comment says profiles load after it. `ClairSpaceStore` is made on first use.
- **The contract.** `ClairUIEntryPoint` has two class methods, `+startWithHost:` and `+windowForBrowser:`. `add-localization-support` D14 moved Hide Sidebar into `ClairUI` rather than add a method for one string.

## Goals / Non-Goals

**Goals:**
- No English Clair wrote is left where a translation can't reach it, except the couldn't-start alert.
- One way for the engine to get such text, so the next one needs no new contract.
- The gate catches wording that bypasses the catalog in the forms the AppKit rewrite will use.

**Non-Goals:**
- Catching a plain `String` constant that is shown without a lookup. The check can't tell wording from an identifier in a constant; the doubled-strings pass (`docs/native-window.md`) is what finds those.
- Moving the logic of the Bookmarks item, the notice or the alert into `ClairUI`. Only their wording moves.

## Decisions

### D1. One method for the engine's text

`native/ClairHost.h` gains a list of texts and one class method on `ClairUIEntryPoint`:

```objc
typedef NS_ENUM(NSInteger, ClairEngineText) {
  ClairEngineTextBookmarkThisPage,
  ClairEngineTextEditBookmark,
  ClairEngineTextFirstSpaceName,
  ClairEngineTextPointerHidden,
  ClairEngineTextExtensionIsMalware,    // `name` is the extension's
  ClairEngineTextExtensionsAreMalware,
} NS_SWIFT_NAME(EngineText);

+ (NSString *)textFor:(ClairEngineText)text name:(nullable NSString *)name
    NS_SWIFT_NAME(text(for:name:));
```

`ClairUIMain` answers it from the catalog, each case a lookup with `bundle: #bundle` and a comment, as every other string is (`add-localization-support` D2, D3). It returns an empty string for a value it doesn't know.

The engine calls it through one function, `clair::EngineText(text, name)` in `clair_native_layer.{h,mm}`. That function returns the engine's own English, the same wording, when there is no entry point (a bare engine), when the entry point doesn't answer the selector (an older `ClairUI`), or when the answer is empty (a newer engine's text). So either side works with an older other side, and the English stays in one place in the engine.

*Alternative:* give `ClairUI` what it needs to word each thing itself: whether the active page is bookmarked, a notice kind in place of its text, the malware alert's extensions. Rejected: three contract changes where one does, and the engine's logic for each would be duplicated or moved for the sake of a string.

*Alternative:* read the catalog's table from the engine with `NSBundle`. Rejected: the strings would have no lookup in `ClairUI`'s source, so the catalog's sync check (`add-localization-support` D12) would drop them, and the sentence with a name would need its own formatting in the engine.

*Alternative:* Chromium's string tables. Rejected as in `add-localization-support` D14: a new string there needs a translation in each of Chromium's languages.

### D2. The first Space's name

`ClairSpaceStore` asks `clair::EngineText(ClairEngineTextFirstSpaceName)` when it makes the first Space, in place of `kFirstSpaceName`, which becomes the English that `EngineText` falls back to. The name is stored like any other and never changed afterwards, as `localization`'s "Names Clair gives" requires.

This depends on the store being made after the entry point is set: a store made earlier has already named and saved its first Space in English, and nothing renames it afterwards. `StartNativeLayer` sets the entry point before the first code that can use the store (`ClairWindowGroup::Start`, `StartTabAutoClose` and `+startWithHost:`), and profiles load after it. Task 2.3 confirms that no caller of `ClairSpaceStore::Get()` runs earlier, and the runtime test in D5 proves it. If one does, that caller moves, or waits, until the entry point is set.

As built: `StartNativeLayer` runs from `ChromeBrowserMainPartsMac::PreCreateThreads`, before any profile or session exists. Outside the overlay only `space-session.patch` uses the store, from the session service, which runs with a profile. So nothing reaches the store before the entry point is set, and no caller had to move.

### D3. The notice and the alert keep their paths

The engine still decides when the hidden-pointer notice shows and still builds the malware alert's lines. It takes the sentences from `clair::EngineText` and passes them on as it passes its English today, so `showExclusiveAccessNotice:` and the dialog's contract don't change. The notice's `|esc|` stays in the text as the mark `ClairUI` draws as a key, and the string's comment tells translators to keep it.

### D4. The gate's two new checks

In `scripts/check-localization.sh`, with fixtures in its test for each:

1. **Verbatim.** For each `Text(verbatim:` whose argument is a string literal, the literal's own characters are read, leaving out interpolations and escapes. If any is a letter, the check fails with the file and line. A value, a literal of signs or digits, and an interpolation with signs around it pass.
2. **AppKit.** A plain, non-empty literal fails in `NSTextField(labelWithString:`, `NSTextField(wrappingLabelWithString:`, `NSTextField(string:`, `NSButton(title:`, `NSButton(checkboxWithTitle:`, `NSButton(radioButtonWithTitle:`, `addButton(withTitle:`, `NSAttributedString(string:`, and an assignment to `title`, `stringValue`, `toolTip`, `messageText`, `informativeText`, `placeholderString`, `label` or `paletteLabel`. As in check 1, a literal without a letter passes, so `stringValue = "0"` and a separator do.

Both use the letter test, so that a sign or a number is never called wording. An accessibility identifier is assigned to `identifier` or set with `setAccessibilityIdentifier`, which neither check matches.

*Alternative:* fail every literal in those forms, and list exceptions. Rejected: signs and numbers are common in AppKit code, and an exception list is what the letter test makes unnecessary.

### D5. Proving the engine reads the catalog

No translation ships, so English can't show whether the engine's text came from the catalog or from the engine's fallback. Doubled strings can: with `NSDoubleLocalizedStrings` on, every lookup returns its text twice (`add-localization-support`, "Measured for this design"). A runtime test launches a new installation with that preference set and checks that the first Space is named "Home Home" and the Bookmarks menu's first item reads "Bookmark This Page… Bookmark This Page…". The harness already writes Clair's language preferences before a launch (`Harness.setEnglish`), and deletes them with the rest in `reset()`.

The notice and the malware alert are covered by `ClairUI`'s unit tests of the method and by the engine compiling against it; the runtime suite has no page that hides the pointer under a test's control, and no malware fixture.

## Risks / Trade-offs

- **The store may be made before the entry point is set.** → D2's check and fallback, and D5's test fails if the name is "Home".
- **The AppKit patterns may flag an identifier or a key assigned to `title` or `label`.** → The letter test still applies, so only a literal with a letter fails; task 1.2 runs the check over all of `ClairUI` and any false match there narrows the pattern before it merges.
- **The engine's English fallback can drift from the catalog's English.** → Both are in one pull request now, and a unit test compares `ClairUIMain`'s English answers with the six strings the specs give.
- **The contract grows.** → By one method that serves every later case.

## Migration Plan

Phase 1 merges first. Phase 2 follows with its engine build. Neither touches stored data: a first Space made before this change keeps its name. Each is undone by reverting its pull request.
