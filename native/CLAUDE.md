# ClairUI

The native interface. `docs/native-window.md` has these rules in full, with the traps: read its section for what you're changing ("AppKit and SwiftUI", "Localization", "Adding a hook").

## Text

- **Lookups.** Every piece of text `ClairUI` shows is a lookup in its string catalog, `native/ClairUI/Localizable.xcstrings`, with the English as the key, ClairUI's bundle and a comment for translators: `String(localized: "Close Tab", bundle: #bundle, comment: "…")`, or `Text("…", bundle: #bundle, comment: "…")`.
- **Counts and names.** A sentence with a count or a name is one lookup with the value interpolated, never joined from pieces, and English's plural forms go in the catalog.
- **Text that isn't Clair's.** Text from the user, a website, an extension or Chromium is shown as it comes, through `Text(verbatim:)` or a plain `String`. A literal with words in it there, or in an AppKit label, button, alert, title, tooltip or placeholder, is Clair's wording and needs a lookup.
- **Chromium's menus.** Find Chromium's menu items by their command tags, never by their titles, which are in Chromium's language.
- **Check.** Sync the catalog after changing a string, then run `scripts/check-localization.sh`. It can't see a sentence joined from pieces or a menu item found by its title.
- **Translations** are made in Crowdin and arrive through the `l10n_crowdin` pull request. Never write them into the catalog by hand. A language ships only by "Shipping a language".

## Layout and observation in the browser window

- **Containers and anchors.** Lay out with `NSStackView` and `NSGridView`, and write constraints with layout anchors only for what a container can't say (an overlap, a centre, a ratio), made once and turned on with `NSLayoutConstraint.activate`. Add a view with `addSubview(constrained:)`. Don't set frames by hand, but for the engine's views, layers or drawing in a view's own bounds, and animation transforms.
- **Sizes and priorities.** A view's size is its `intrinsicContentSize`, never a size function or `fittingSize`. Text (`NSTextField.label`) truncates first; controls (`IconButton`, `NSImageView.symbol`) resist at `.control`, above a stack view's edge insets. No required constraint may fail at 500 × 300 or at a 164 pt sidebar.
- **Reading the model.** Read `@Observable` state in `layout()`, `updateConstraints()`, `updateLayer()` or `draw(_:)`, or a view controller's `viewWillLayout()` or `updateViewConstraints()`; AppKit runs them again when what they read changes. Read narrowly. Popovers, focus, animations, split view collapses and calls to the engine go in a `ModelEffect`, never in a layout pass; a view has no observation code of its own.
- **Checks for each view you add or convert.** A unit test with `expectSoundLayout(of:sizes:)` at its smallest and largest sizes, in a suite with the `.readsTheLayoutLogAfterEachTest` trait, and an observation test that changes the model and finds the view updated after a layout pass with nothing telling it. Then `tests/probe/resize-walk.sh --states` and `tests/probe/compare.sh --states … --modes …`, with only the states and modes the change touches (`--list` gives each state's group).

## Unit tests

The merge group runs every test in `native/ClairUITests` on a hosted Mac, so run only the suites the change touches: `xcodebuild … test -only-testing:ClairUITests/<Suite>`. `docs/testing.md` says when a test is worth adding ("When to add a test") and what each change to one owes ("Maintaining tests"). Read the whole suite before adding to it.

- **Write one for** a spec scenario no test covers, a regression (name the bug in its comment), a real edge case, and the one layout test and one observation test each view needs.
- **Not for** a constant, a pass-through, what AppKit, SwiftUI or Foundation do by themselves, a variant that takes the same branch as an existing test, or how a view looks. A test that pins a preferences key, a stored format or an identifier stays.
- **Test the decision, not the view.** A test that opens a window or runs the run loop needs a reason a test of the logic can't serve. Put the decision in a function that needs no view.
- **Fast and safe in parallel.** Wait on a condition, never for a fixed time; no `UserDefaults.standard` and no fixed path under `/tmp`; close every popover and window; `@MainActor` only on what needs it; don't assume a window as wide as the test asked for.
- **The pointer and the keyboard are the test's own.** `view.takePointer()`, `window.takeKeyboard()` and `window.showOffScreen()`, never the Mac's: "Keeping a test cheap" in `docs/testing.md`. So `ClairUI` asks `SystemInput` where the pointer is and which window is key, never `NSEvent` or `isKeyWindow`.
- **Removing one.** Delete it with the helpers only it used; never disable it.
