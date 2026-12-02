# Design

## Context

See proposal.md for why, and `specs/localization/spec.md` and `specs/build-pipeline/spec.md` for the behavior.

**Clair today:**
- **Two bundles.** `ClairUI.framework` is loaded by Chromium's app, so `Bundle.main` is `Clair.app`. Its `Contents/Resources` holds Chromium's 82 `.lproj` folders, each with only `InfoPlist.strings`. `ClairUI.framework` has no localized resources, and `project.xcproj` lists `"development": "en"` and `"supported": ["Base"]`.
- **Where the text is.** About 100 sites are SwiftUI literals (`Text("…")`, `Button("…")`, `Label("…")`, `.help`, accessibility labels). About 180 are plain `String` constants and functions, mostly in the logic files (`PinsLogic`, `SpacesLogic`, `SplitLogic`, `LinkRulesLogic`, `ImportFlow`) and the menus, shown later through `Text(value)`, `NSMenuItem(title:)` and accessibility labels. No lookup API is used anywhere.
- **Sentences built from parts.** `SpacesLogic.deletionMessage` joins "its 2 folders" and "3 tabs" into a sentence. `ImportFlow.summaryRows` picks a singular or plural noun and joins the counts with commas. `ManageSpacesDialog` builds a row's accessibility label the same way.
- **English read as an identifier.** `SpacesMenu.install` finds the View menu by the title "View". `MainMenuTitles` matches by Chromium's command tag instead, as `add-settings-window`'s design chose because titles are localized.
- **Text the engine holds.** `clair_window_hooks.mm` makes View › Hide Sidebar and titles it "Hide Sidebar" or "Show Sidebar" each time the menu validates. `clair_native_window.mm` finds that item by `kClairHideSidebarTag` to fire Cmd+S early. `clair_importer.mm` names a Space "Imported" and a folder "Folder" when the plan gives no name. `clair_native_layer.mm`'s couldn't-start alert is English.
- **Tests read English.** `ClairUITests` asserts English text on about 450 lines. The runtime suite finds controls by English label about 150 times (`menuItems["Edit Pinned Page"]`). Neither sets a language.
- **In flight.** `migrate-sidebar-to-appkit` rewrites the sidebar's views in AppKit, phase by phase, and the owner plans the same for the rest of the window.

**Measured for this design**, with throwaway bundles outside the repository (a fake app with Chromium's folder names and a fake framework with Xcode's) and Xcode 27.2's `xcstringstool`:
- A framework's bundle follows the main bundle's language. `fr_CA` gives the framework's `fr`, `zh_CN` its `zh-Hans`, `pt_BR` its `pt-BR`, `es_419` its `es`.
- When the framework lacks the main bundle's language it uses English, also when the user's second language is one it has. `pt_PT` with only `pt-BR`, and `zh_TW` with only `zh-Hans`, give English.
- A lookup through the default bundle never finds the framework's table and returns the key.
- With the English text as the key, a string missing from a language's table shows in English. With generated symbols it shows the raw key.
- A translation in the catalog's `needs_review` state is compiled and shown.
- The Swift compiler extracts a string passed through a helper function, but without its comment.
- `xcstringstool sync` adds the strings a build's `.stringsdata` lists and drops the ones it doesn't.
- `-NSDoubleLocalizedStrings YES` doubles every string that goes through a lookup, and leaves hard-coded text single.

**Measured in the real app**, with the test copy from `tests/probe/launch-clair.sh` during phase 1:
- Chromium opens `-AppleLanguages (en)` and `-AppleLocale en_US` as tabs: a launch with them showed `http://(en)/` and `http://en_us/` beside its own tab. Written into Clair's preferences instead, `AppleLanguages` and `AppleLocale` set both Chromium's language and `ClairUI`'s, and a launch opens its own tab alone (D13).
- Chromium and `ClairUI` choose the same language. With French in the catalog, `fr` and `fr-CA` showed Chromium's menus and `ClairUI` in French; `it` showed Chromium's in Italian and `ClairUI` in English; `it` then `fr` showed Chromium's in Italian and `ClairUI` in English, not French (D10).
- Nothing in `ClairUI` mirrors under Arabic: the window, the sidebar's rows, the toolbar, Settings and the dialogs lay out as in English, and an Arabic page title reads right to left within its row (D11).
- `xcstringstool sync` and Xcode's IDE build write the catalog byte for byte the same, plural variations and substitutions included. Neither rewrites a catalog whose entries it doesn't change, so a catalog edited by hand keeps its layout until the next change; the check compares entries, not bytes (D12).
- Xcode compiles none of English's strings that read as their keys: `en.lproj` holds only `Localizable.stringsdict`, with English's plural forms. A lookup that finds nothing shows its key, which is the English.
- The region's number format applies to interpolated counts: the find bar read "1 of 1,234" in English with the United States region, and "1 of 1 234" with French's.

## Goals / Non-Goals

**Goals:**
- After this change, a language is its translations and one entry in the project. No source change.
- The same recipe as the owner's FrontRow app, plus what a framework inside Chromium's app needs.
- A forgotten step fails the merge gate, not a user's screen.
- English users see no difference.

**Non-Goals:**
- Translations, and choosing languages and variants. The catalog takes any left-to-right language.
- A translation service. The catalog is one file at a stable path, which is all one needs.
- Right-to-left layouts.
- Translating the couldn't-start alert. It shows because `ClairUI` didn't load, so it can't read `ClairUI`'s catalog, and Chromium's own string tables would need 82 translations for one alert.
- Requiring complete translations. A gap shows English and stays visible in the catalog.

## Decisions

### D1. One catalog in ClairUI

`native/ClairUI/Localizable.xcstrings`, picked up by the `ClairUI` folder's target membership and compiled by the target's resources phase into `ClairUI.framework/Resources/<language>.lproj` (for English, only the plural forms, in `Localizable.stringsdict`). `project.xcproj` gets `LOCALIZATION_PREFERS_STRING_CATALOGS = YES` for the project, `SWIFT_EMIT_LOC_STRINGS = YES` for `ClairUI` and `NO` for `ClairUITests`, and `STRING_CATALOG_GENERATE_SYMBOLS = NO`. `"development"` stays `"en"` and `"supported"` stays `["Base"]`, as FrontRow's project has them. Adding a language later adds its identifier to `"supported"` and its translations to the catalog.

*Alternative:* a catalog for each area (pins, Spaces, import). Rejected: about 280 strings fit one file, and one file is one thing for a translator or a service to open.

### D2. The English text is the key

```swift
String(localized: "Close Tab", bundle: #bundle, comment: "Tab menu item. Closes that tab.")
```

As in FrontRow, the English text in the source is the catalog's key and its English value. A language that lacks the string shows it in English with nothing to build.

Two strings with the same English and different meanings would share an entry. Where that happens, one of them takes an explicit key with the English as its default value (`String(localized:defaultValue:bundle:comment:)`), which behaves the same when a translation is missing.

*Alternative:* generated symbols (`String(localized: .closeTab)`). They carry the bundle and fail the build on a missing key, but a missing translation shows the raw key, so every language would have to be complete in every pull request. That invites copying the English in to pass the check, which hides the gap from translators. Rejected.

*Alternative:* an explicit key for every string. It keeps translations when the English is reworded. Rejected as more to write and read than FrontRow's form, for a cost the owner already accepts there.

### D3. Every lookup names ClairUI's bundle

Each lookup passes `bundle: #bundle`, which resolves to `ClairUI.framework`. In SwiftUI, `Text("…", bundle: #bundle, comment: "…")`. Controls whose literal initializers take no bundle (`Button`, `Label`, `Toggle`, `TextField`, `.help`, `.accessibilityLabel`) take a `Text` built that way or a looked-up `String`.

*Alternative:* a one-line helper that fills in the bundle. Rejected: the compiler drops the comment (measured), and comments are what machine translation works from.

*Alternative:* copy `ClairUI`'s compiled tables into `Clair.app/Contents/Resources` so the default bundle works. Rejected: `package.sh` would have to rename each language to Chromium's folder name and keep that table current across engine updates, and the unit tests would never see a translation.

### D4. Constants stay strings

The logic files keep their `static let` constants and functions returning `String`; only the right-hand side becomes a lookup. Callers, the menu builders and the unit tests don't change. A `static let` is read once per launch, which is right: the language can't change while Clair runs.

*Alternative:* type the constants as `LocalizedStringResource` and resolve at the view. Rejected: it changes every consumer, AppKit needs a `String` anyway, and a literal resource defaults to the main bundle.

### D5. Every string has a comment

The comment says where the string shows and what each placeholder stands for, in the lookup's `comment:` so it travels with the code. The merge gate requires one (D12). FrontRow has them on about two thirds of its strings; machine translation of short menu titles is poor without them.

### D6. Counts and names

Each sentence with a count is one lookup with the number interpolated, and the catalog carries the plural variations, English's included (`one`: "Its tab will close.", `other`: "Its %lld tabs will close."):
- `SpacesLogic.deletionMessage`: three sentences, for tabs only, folders only, and both. The both-counts sentence varies by each count through the catalog's substitutions.
- `ImportFlow.summaryRows`: one "%lld bookmarks"-style sentence per kind. "Already in Clair:" joins those with `ListFormatStyle`, which gives each language its own separator.
- `ManageSpacesDialog`'s row label: one "%@, %lld tabs" sentence.

A sentence with a name is one lookup with the name interpolated ("Delete your “\(name)” folder?"). The curly quotation marks are part of the English text, and each translation uses its language's own.

Interpolated numbers are written in the region's format, as the spec asks. Where Clair formatted a count with plain interpolation before (the find bar's "1 of 3", the deletion message, the Manage Spaces row's label), English now reads "1,234" for a count of a thousand or more, where it read "1234".

The Link Rules row reads "Open [match menu] [field] in [Space menu]", words around controls, which one lookup can't hold. "Open" and "in" are two lookups whose comments give the whole row, so a translation can choose its words but not their order. Two uses of the same English with different meanings get an explicit key with the English as its default value (D2): the row's "Open" (a verb, beside a folder's "Open" state) and the downloads button's "New" (an adjective, beside the + button's "New").

### D7. What isn't looked up

Log messages, accessibility identifiers, `UserDefaults` keys, the import's phase identifiers, symbol names and URLs stay plain. Text from the user or from Chromium is shown as it comes: `Text(verbatim:)` in SwiftUI, a plain `String` in AppKit.

### D8. Names Clair gives

`ManageSpacesDialog.newSpaceName` and `PinsLogic.newFolderName` become lookups, read when the Space or folder is made; the name is then stored like any the user typed. For imports, `ImportPlan.namingTheUnnamed()` fills in "Imported" and "Folder" from the catalog wherever the source had no name, before the plan goes to the engine, so the engine's own English fallbacks are never reached. `clair_importer.mm` has three: "Imported" for a profile the plan names with an empty name (`new_name`), "Imported" for a Space without a name, and "Folder" for a folder without one; the plan fills in all three, the favorites' folders included. The Arc and Dia readers also name a Space or folder that had none, "Space" and "Folder", and those are lookups too. The engine's other English names, the skipped items it reports ("History", "Icons", "Import"), never show: the summary doesn't list skipped items.

*Alternative:* translate in the engine. Rejected: it has no access to the catalog.

### D9. Menus by command, not title

`SpacesMenu.install` finds the View menu by its top-level item's command tag, `IDC_VIEW_MENU`, as `PinsMenu` and `SplitMenu` already do (`PinsMenu.viewMenuTag`). It doesn't depend on the Hide Sidebar item, which phase 2 moves from the engine to `ClairUI` (D14). Phase 1 found three more places that read Chromium's English titles, and they find their items by command tag too:
- `AboutWindowController.install`, which points About Clair at Clair's window: `IDC_ABOUT`. In another language, About Clair opened Chromium's settings page.
- `ExtensionsMenu.install`, which goes before Window: `IDC_WINDOW_MENU` (`TabsMenu.windowMenuTag`) when `NSApp.windowsMenu` isn't set.
- `ImportMenu.insertionIndex`, which goes after Import Bookmarks and Settings… or Clear Browsing Data… or Settings…: `IDC_IMPORT_SETTINGS`, `IDC_CLEAR_BROWSING_DATA` and `IDC_OPTIONS`.

`PinMenus.pinnedItems` found its Move to Space item by its English title; it finds it by its command. The titles `MainMenuTitles` gives Chromium's items ("Open Location Bar", "Manage Bookmarks") become lookups. In a language the catalog lacks they stay English, as now.

### D10. The language is the main bundle's

Nothing is built for choosing the language: Foundation gives the framework the main bundle's language when it has it, and English otherwise (measured). Chromium takes its own language from the main bundle's choice too, so the two agree (measured in task 4.3).

When languages are added, their identifiers are Xcode's, which Foundation matches to Chromium's folder names: `zh-Hans` for `zh_CN`, `zh-Hant` for `zh_TW`, `pt-BR` for `pt_BR`. `fr` and `es` also serve `fr_CA` and `es_419`.

### D11. Left to right

Task 4.2 launches the test copy under Arabic and looks. If any `ClairUI` window or view mirrors, `ClairUI` pins itself left to right at its roots: `userInterfaceLayoutDirection = .leftToRight` on each window's content view and the `\.layoutDirection` environment on each hosting view. Text keeps its natural direction, so an Arabic page title still reads right to left inside its row. If nothing mirrors, no code is added and the spec's requirement already holds.

Task 4.2 found nothing mirrored (see "Measured in the real app"), so phase 1 adds no code for it.

Chromium's own menus and pages stay in Chromium's direction.

*Alternative:* remove the right-to-left `.lproj` folders from the main bundle in `package.sh`, so Clair runs in English on those systems. Rejected: it takes Chromium's translation away from those users to fix a layout `ClairUI` can fix itself.

### D12. The merge gate's checks

`scripts/check-localization.sh`, with its `*.test.sh`, run by `ci.yml`'s native layer job after the build:
1. **Bundle.** Every `String(localized:`, `AttributedString(localized:`, `LocalizedStringResource(` and `Text("` in `native/ClairUI` has `bundle: #bundle` among its arguments, also when the call spans lines.
2. **Literals.** No `Button("`, `Label("`, `Toggle("`, `TextField("`, `SecureField("`, `Picker("`, `Section("`, `Menu("`, `Link("`, `LabeledContent("`, `.help("`, `.accessibilityLabel("`, `.accessibilityHint("`, `.accessibilityValue("`, `.navigationTitle("`, Clair's `.tooltip("`, `.setAccessibilityLabel("`, `.setAccessibilityHelp("`, `NSMenuItem(title: "` or `NSMenu(title: "` takes a plain literal. `Text(verbatim:)` and an empty literal pass. The list adds the forms Clair's views use beyond the first list's.
3. **Sync.** It copies the catalog, runs `xcstringstool sync` on the copy with the build's `.stringsdata`, and compares the copy's entries with the committed catalog's. It names each string the source uses that the catalog lacks, each string the catalog has that the source doesn't use (which sync removes, or marks `stale` when it has localizations), and each entry that differs, such as a comment changed in the source. It compares entries, not bytes, so a catalog laid out by hand passes. `--write` syncs the committed catalog itself first, as an Xcode build in the IDE does.
4. **Comments.** Every entry in the catalog has a comment.

A missing translation fails none of them. While phase 1 converted the files, `scripts/check-localization.allow` listed the ones not converted yet, which checks 1 and 2 skipped; phase 1 deleted it with its handling once every file was converted. It couldn't keep checks 3 and 4 green on its own, because the build extracts an unconverted view's `Text("…")` literals too, with no comment. Phase 1's project also turns on `CLANG_ANALYZER_LOCALIZABILITY_NONLOCALIZED`, as FrontRow does.

The script is `/bin/bash` 3.2 with the BSD userland, as the repository's scripts are. It reads the catalog's JSON with what macOS and the hosted runner already have, adding no package: `plutil` lists the keys, but its key paths split on the periods many keys contain, so reading an entry's comment needs the system's Python, which `tests/runtime` already uses.

*Alternative:* require every language to be complete. Rejected with D2's first alternative.

### D13. Tests in English

- **Unit tests.** `ClairUI.xcscheme`'s test action sets the language to English and the region to the United States.
- **Runtime suite and probe.** English and the United States region for every launch, through Clair's preferences, `AppleLanguages (en)` and `AppleLocale en_US`. Chromium reads its language from the same preference, so its menus are English too, which the suite's menu lookups already assume. The probe's `tests/probe/launch-clair.sh` takes `--language <id>[,<id>]…` for other languages, in order, with the first one's region.

The first plan passed them as launch arguments, `-AppleLanguages (en)` and `-AppleLocale en_US`. Chromium opens a command-line argument it doesn't know as a URL, and task 1.5 found that it does open `(en)` and `en_US` as tabs, so both launch paths use the preferences, which fix the region as well as the language:
- The runtime suite's `Harness.setEnglish()` writes them before each launch, in `Browser.start`. Not `run.sh` before the suite, as planned: `Harness.reset()` deletes Clair's preferences before and after each test, so a value written once wouldn't last. The suite already owns those preferences on the machine it runs on. `AppTests.testFirstLaunchOpensOnlyItsOwnTabInEnglish` checks that a first launch has one page and English menus.
- The probe's test copy has Clair's bundle identifier, so its preferences are the owner's own Clair's. `launch-clair.sh` therefore saves the values that were there, writes the launch's language and region, waits until the test copy has started, and puts the saved values back, or removes them when there were none, so only that launch reads them. Its `--double-strings` sets `NSDoubleLocalizedStrings` the same way, for task 4.1's pass, since `-NSDoubleLocalizedStrings YES` would open `YES` as a tab.

### D14. Phase 2: ClairUI makes the Hide Sidebar item

`ClairUI` adds View › Hide Sidebar at the top of the View menu with its separator, Cmd+S and `kClairHideSidebarTag`, and titles it from the catalog when the menu validates, as `ToolbarMenuTarget` does for Hide Toolbar. The tag moves from `clair_native_window.h` into `native/ClairHost.h`, so both sides share it. The engine drops `ClairSidebarMenuTarget` and the item's creation, and keeps finding the item by tag to fire Cmd+S early and moving Save Page As… to Shift+Cmd+S. Until phase 2's engine is the one packaged, `ClairUI` leaves an item that already has the tag alone, so phase 2's `ClairUI` works with either engine.

As built: `MainMenuTitles.addSidebarItem` makes the item while `NativeLayer` starts, once the pins' and split view's items are in, and Hide Toolbar goes after it at once rather than on the next run-loop turn. `SidebarMenuTarget` acts on the key browser window (`BrowserWindowController.key`), as the engine's target did, and turns the item off when none is key. The engine calls `InstallNativeWindowMenus` after `+startWithHost:` returns, so an engine from before phase 2 finds the tag and adds no item of its own; its Cmd+S then fires `ClairUI`'s. `ClairWindow` loses `isSidebarHidden` and `toggleSidebar`, which only the engine's item called. Phase 2's engine with an earlier `ClairUI` has no Hide Sidebar, a pairing nothing packages, since an app's `ClairUI` and engine key come from the same commit.

*Alternative:* a contract method the engine calls for the title. Rejected: it grows the contract for one string, while `ClairUI` already makes the item beside it.

*Alternative:* Chromium's string tables. Rejected: a new string there needs a translation in each of Chromium's languages.

### D15. Order of conversion

Phase 1 converts by area, logic files and menus first (group 2), then views (group 3). A sidebar view that `migrate-sidebar-to-appkit` hasn't rewritten yet is converted as it stands; whichever of the two changes' pull requests lands second rebases over the other. Phase 1 landed as one pull request, with every file converted, so no allowlist remains (D12). The catalog is one JSON file, so two pull requests that both add strings conflict in it. Resolve by keeping both sides' entries, with their comments and plural variations, then running the sync from D12 to drop what neither side's source uses. Taking one side alone would lose what the other wrote only in the catalog, such as English's plural forms, which the sync can't bring back.

## Risks / Trade-offs

- **Rewording English drops its translations.** → Accepted with D2. Once languages exist, the sync check shows a reworded string as one removed and one added, so the loss is visible in the pull request.
- **The bundle check is pattern matching and may miss a form.** → The analyzer setting catches some; task 4.1's doubled-strings pass catches the rest before any language ships, and is worth repeating before the first one does.
- **Longer text clips.** German runs about 30% longer than English, and the sidebar, the toolbar and the dialogs' buttons have fixed sizes in places. → Task 4.1 fixes what clips at double length or records it in `docs/native-window.md`.
- **`xcstringstool sync` may format the catalog differently from Xcode's editor**, making the sync check fail on formatting alone. → Measured the same, byte for byte (task 1.3), and the check compares entries anyway.
- **`-AppleLanguages` may open a stray tab.** → It does (task 1.5); D13's fallback is the route.
- **A plural string under `NSDoubleLocalizedStrings`** reads as its format, `#@value@ %#@value@`, in the doubled-strings pass. → Expected: Foundation doubles the format, not the result. The same string reads normally without it.
- **Under a right-to-left system language Chromium's menus and pages are mirrored and `ClairUI` isn't.** → Accepted: it is the consequence of not supporting right to left, and is no worse than today.
- **A repeat import after the language changes doesn't find what an earlier one named.** The engine merges a repeat import into the profile and Space of the same name (browser-import's "Importing again"), and D8's names for what a source left unnamed are in the language shown, so "Imported" from an English import and its translation from a later one are two profiles or Spaces, and link rules stay with the first. → Accepted: it touches only what the source left unnamed, the spec keeps a given name as the user's whatever the language, and English is the only language until one is added.
- **Two changes edit the same views.** → D15.

## Migration Plan

Phase 1 merges first and ships with the next release; English users see nothing new. Phase 2 follows with its engine build. Neither touches stored data, and each is undone by reverting its pull request.

## Open Questions

- Which languages and variants to add first, and whether Traditional Chinese and the Portuguese of Portugal are among them. Nothing here depends on the answer.
- Whether `scripts/release-preflight.sh` should report each language's untranslated count once a language exists. It has nothing to report until then.
- The engine holds more English than this design listed, found in task 4.1: Bookmarks › "Bookmark This Page…" and "Edit Bookmark…", which `clair_native_window.mm` sets on Chromium's item, and the first Space's name "Home" (`ClairSpaceStore::kFirstSpaceName`). Like Hide Sidebar, they need an engine change. Phase 2 left both for a follow-up change, since each also needs a wider contract than D14's shared tag: `ClairUI` would need to know whether the active page is bookmarked, which only the engine's menu validation reads now, and the engine names the first Space in its store, without asking `ClairUI`.
