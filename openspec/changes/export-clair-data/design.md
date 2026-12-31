# Design

## Context

See proposal.md for why, and `specs/` for the behavior. This plan was checked against Clair's code and Chromium's patched source on 2026-12-31.

**The import is half of this already.** A source's reader in `native/ClairUI/Import/` makes an `ImportPlan`, which crosses `ClairHost.h` as JSON and is written by `clair_importer.mm`. Large data, a history or favicon database, crosses as a file in the import's private folder, which the plan names. `SafariExportSource` already takes a .zip or its folder, and the engine already reads history from Safari's `History.json` (`ReadSafariHistory`).

**Where Clair keeps its data:**

| Data | Place |
|---|---|
| Spaces, pins, favorites, folders, splits, link rules, profile IDs, ad-blocking lists and excluded sites | Local State |
| Today tabs | the tab strips, and each profile's session files |
| Bookmarks, extensions | each profile's folder, as JSON |
| History, icons | each profile's folder, as SQLite databases |
| Most of Clair's settings, and the sites with developer mode or the Safari suggestion changed | `UserDefaults`, read through the preference types in `native/ClairUI/` |

**What stops `ClairUI` from reading its own files,** as it reads Arc's: Chromium opens its history and favicon databases with exclusive locking, which is why the import asks to quit Arc first, and Clair can't quit to export itself. Local State and the session files also lag behind what's on screen.

## Goals / Non-Goals

**Goals:**
- One export format, written and read by `ClairUI`, so most changes to it need no engine build.
- A file that later versions keep reading, tied neither to a Chromium version nor to the contract's JSON.
- One writer for imported data: a Clair export becomes an `ImportPlan` like any other source.

**Non-Goals:**
- A faithful backup. An import merges by name and URL, so some duplicates come back as one ("Risks").
- Reading the file in anything but Clair, except for its bookmarks.
- Carrying the contract's snapshot unchanged into the file.

## Decisions

### D1. The engine gathers, `ClairUI` writes the file

A new contract call gives `ClairUI` a snapshot of the ticked profiles. `ClairUI` turns it into the export's files, adds the settings, and zips them. This mirrors the import, where `ClairUI` reads files and the engine writes data.

*Alternatives.*
- **The engine writes the whole file.** Nothing crosses the contract twice, but each change to the format needs an engine build, the settings in `UserDefaults` would have to be handed over, and the format's tests would be runtime tests.
- **`ClairUI` reads Clair's files from disk.** It can't, for the reasons above.
- **A copy of the data folder.** It ties the file to a Chromium version, and holds cookies and the rest of what an export must leave out.

### D2. The file

A .zip with nothing around its contents:

```
Clair Export 2026-12-31.zip
  clair.json          the format's version, profiles, Spaces, sidebar, link rules
  settings.json       Clair's settings
  Personal/           one folder for each profile
    Bookmarks.html
    History.json      only with History ticked
    extensions.json
    icons.json        which page has which icon
    icons/1.png …
```

- **What refers to each other stays in one file.** A link rule names a Space, a Space its profile, a tab its folder. Split apart, they'd need IDs matched across files, and a missing file would break the others. The data is small.
- **Settings are apart** because they're optional on import. **Extensions are apart** because each profile has its own.
- **`clair.json` nests, with no IDs:** a profile holds its favorites and Spaces, a Space its pinned and Today items, a folder its items. IDs mean nothing on another Mac (ADR 008, rule 4). A link rule names its profile's folder and its Space by position, so two Spaces of one name aren't confused in the file.
- **A Space has a `position`** in the whole app's order, since nesting under profiles loses it (D6).
- **A profile names its folder** in `clair.json`. The folder's name is the profile's with `/`, `:`, control characters and leading dots replaced, cut to 100 characters, and numbered when another has it ("Work 2"), compared without case.
- **`Bookmarks.html`** is Netscape's format, in the order the import reads Chromium's bookmarks: the bar, other bookmarks, mobile bookmarks.
- **`History.json`** has Safari's shape, `history[]` with `url`, `title`, `time_usec` and `visit_count`, so `ReadSafariHistory` reads it unchanged.
- **Icons** are only those of pages in the sidebar or the bookmarks. History's come back as pages are visited.

*Alternatives.* One JSON file grows with the history and icons, and no other browser could read its bookmarks. A file type of Clair's own (`.clairexport`) would open Clair on a double-click, but needs a registered type and a way to open it with no window; nothing here prevents adding it later.

### D3. The format's version

`clair.json` starts with `"format": "clair-export"` and `"version": 1`, and records the Clair version that wrote it, for support only.

- **A new optional field keeps the version.** Readers ignore fields they don't know and take a missing one as absent.
- **The version goes up only when an older Clair would import the file wrongly.** A reader refuses a version above its own, with "Update Clair".
- **Every version stays readable.** The unit tests keep a fixture file of each, never edited.

The file has types of its own, `ClairExport` and its parts, apart from `ImportPlan` and the snapshot, so the contract can change without changing users' files.

### D4. The contract

One call in `native/ClairHost.h`, beside `-applyImportPlan:progress:completion:`:

```objc
- (void)makeExportSnapshotOfProfiles:(NSArray<NSString *> *)profileIDs
                    includingHistory:(BOOL)includesHistory
                          intoFolder:(NSURL *)folder
                            progress:(void (^)(double fraction, NSString *phase))progress
                          completion:(void (^)(NSData *_Nullable snapshot))completion;
```

The snapshot is JSON: profiles with their Spaces, items, bookmarks and extensions, in the plan's item shapes, and the link rules. History and icons, which can be large, are files the engine writes in `folder`, mode 0600, named by the snapshot. A nil snapshot means the export failed; one export runs at a time, and a second is answered with nil.

The import plan gains optional fields, and stays at version 1, since `ClairUI` and the engine ship together:

| Where | Field | For |
|---|---|---|
| a tab | `icon` | its custom emoji |
| a split | `name` | its name |
| a Space | `position` | the order of Spaces (D6) |
| `favicons` | `iconFiles` | a folder with `icons.json` and PNG files, in place of a database |

### D5. How the engine reads each kind

New file `engine/overlay/chrome/browser/clair/clair_exporter.{h,mm}`, its profiles one after another:

1. **Profile and Today tabs.** The export loads the profile and makes sure a window group has a member for it (`ClairWindowGroup::EnsureMember`), then waits for that member's session restore. Without this, the Today tabs of a profile whose tabs haven't come back yet would be silently missing. `SessionRestore::IsRestoring` says whether one runs once the member exists, as `ReopenProfiles` relies on, and `RegisterOnSessionRestoredCallback` when it has finished; the export reads in a task after that, since `ClairSpaceTabs` puts the tabs in place in the same callback. It then reads each Space's list from `ClairSpaceTabs`, skipping Peeks and new tab pages, and adds the tabs in `clair.kept_today`.
2. **Spaces, pins, favorites, folders, splits and link rules** from their stores.
3. **Bookmarks** from the `BookmarkModel`, once it has loaded.
4. **History** in a task on the history thread, written to the file in batches: the visible pages, as `ReadChromiumHistory` picks them.
5. **Icons** from the `FaviconService`, at most 64 pixels, the size a pin keeps. A pin whose page has none there uses the pin store's own copy.
6. **Extensions** from the `ExtensionRegistry`: installed from the store, neither a theme nor an app, with their manifest, which the import needs to install without a prompt.

A profile that fails to load, or a read that fails, ends the export with nil. A missing icon doesn't.

*Alternative for Today tabs:* reading a closed profile's session files, as the import reads Chrome's. It loads no page, but duplicates how Clair's tags are restored, for a case that is rare: after a crash, or before the launch's restore has finished.

### D6. What the import's writer gains

- **Icons and names.** `PlanTab` carries a `TabLook`, passed to the pin store and to a Today tab's restored tag. A split's name goes to `CreateSplit`, or to `ClairSpaceTabs::SetSplitName` once a Today split is made. The kept Today tabs' entries gain both.
- **Space order.** Once every profile's Spaces exist, the ones this import created, the first run's among them, are sorted by `position` after the Spaces that were there before. A Space that merged into an existing one doesn't move. Without positions, as from Arc, nothing moves.
- **Icon files.** `ReadIconFiles` gives the same `FaviconsRead` as `ReadFavicons`, decoding the PNGs off the UI thread and leaving out one that doesn't decode or is over 64 pixels.

### D7. The Clair source

`ClairExportSource` is an `ImportSource` with a chosen file, as Safari's is.

- **Generalizing the file step.** `ImportFlow`'s Safari-only state (`safariExport`, `safariError`, `chooseSafariFile`, `needsSafariFile`) becomes the chosen file of whichever source has the `exportFile` requirement, with each source supplying its check, its words and its view above the area. Profiles, items and extensions are read again once the file is chosen, since Clair's come from it. Safari's step must look and behave as it does now.
- **Destinations.** Clair's profiles go by name, as Arc's do. The rule that sends an export file's one profile into Clair's only profile becomes Safari's alone.
- **Unpacking.** The check lists the .zip's entries and, when `clair.json` is among them, unpacks it to a private folder, off the main thread. `ClairExportFile` owns that folder and removes it once nothing uses the file. Reading single entries without unpacking was the first plan, but `unzip` can't be trusted to match a profile folder's name that isn't ASCII.
- **Bookmarks.** The HTML parser is shared, without Safari's special folders: for Safari it lifts out a folder named "Favorites" and drops one named "Reading List", which would lose a Clair user's own folder of that name.
- **The app's icon** comes from the running app, not from Launch Services, which may know another copy.

### D8. A chosen file isn't trusted

A user may get one from someone else, so the reader:

- reads only the files D2 names, only when they are regular files inside the unpacked folder once links are resolved, so a symbolic link in the .zip can't bring in another file;
- takes a folder's name in `clair.json` only when it's a single path component;
- leaves URLs, texts, folder depth and splits to the checks every plan goes through (`IsOpenableURL`, `ReadLinkRuleText`, `ImportShape`), and custom icons to the store's own cleaning;
- never installs an extension the user didn't leave ticked in the extensions step;
- takes a setting only when its value is one the setting can have, and a site only when it reads as a host.

### D9. Settings

`ClairSettingsExport` lists every setting an export holds, each with its name in the file, how to read it and how to set it, through the existing preference types and host properties, never by raw key. The file's names are its own (`"locationBar": "sidebar"`), so renaming a preferences key doesn't break files.

| In `settings.json` | Read and set through |
|---|---|
| Location bar, full URL | `ToolbarPreference` |
| Auto-close, Spaces shortcut, restore windows | `TabAutoClosePreference`, `SpaceShortcutPreference`, `RestoreWindowsPreference` |
| Peek on Shift-click, and on other sites | `PeekPreference` |
| Window dragging | `WindowDragPreference` |
| Warn before quitting | `warnsBeforeQuitting` |
| Ad-blocking lists, and whether the user chose them | `enabledBlockListIDs`, `blockListsWereChosen` |
| Sites with ad blocking off | `contentBlockingExcludedSites` |
| Developer mode's sites, on and off | `DeveloperModeModel` |
| Sites where opening in Safari isn't suggested | `ProtectedMediaPreference` |

- **An open Settings window** reads the quit warning again, since Chromium keeps it; the other rows follow their preferences.
- **When they apply:** after the engine reports the import done, and not when it failed.
- **Lists the user never chose** are set as defaults (`asDefaults:`), so onboarding still turns on the regional lists of the new Mac's language. Lists they did choose count as chosen.
- **Left out on purpose:** the sidebar's width and visibility, collapsed sections and tips already shown. They're this Mac's or this window's.
- **A test lists every key** of the preference types and fails when one is neither exported nor named as left out, so a new setting isn't forgotten.

### D10. Writing the file safely

`ClairUI` works in a private folder made as the import's is (`ImportWorkFolder`, `clair-import-…`, mode 0700), which the engine already deletes at launch if a crash left it. `/usr/bin/ditto -c -k --norsrc --noextattr` makes the .zip there, as `ditto` unpacks Safari's. It's then set to mode 0600 and moved to the user's place through `FileManager.replaceItemAt`, or a plain move when nothing is there. So a failure leaves an earlier file as it was.

### D11. The dialog and the menu item

`ExportMenu` and `ExportFlow` follow `ImportMenu` and `ImportFlow`: the flow knows no window, so its steps are unit-tested. What both menus do, opening on the frontmost window or on a new one and bringing a shown dialog forward, moves to one helper. The export dialog isn't a stepped one (`dialogs`), so its buttons sit at the trailing corner and "Show in Finder" may take the leading one. `OnboardingMenuGuard` disables the item.

## Risks / Trade-offs

- **An import merges what an export kept apart.** Two Spaces of one name in a profile, two profiles of one name, two folders of one name in one place, and a URL listed twice in one Space each come back as one, by the rules every import follows ("Importing again"). → Accepted: the rules are what make a second import safe. `docs/native-window.md` says so.
- **The file is unencrypted browsing data.** → The dialog says so, History can be left out, and the file is the user's alone (mode 0600). A password would need a format macOS can't open by itself.
- **A format users keep is hard to change.** → D3's rules, a fixture for each version, and an ADR.
- **Loading every profile takes memory and time** for a user with many. → Profiles are read one after another, and progress shows. The members stay, as they do once a Space is shown.
- **Loading a profile whose tabs hadn't come back loads its selected tab's page.** → The same as showing its Space, and the spec says so.
- **A large history** makes a large JSON file, which the import reads whole into memory. → Chromium keeps 90 days, and Safari's import already reads files this way. Task 1.5 measures it.
- **Extensions lose their data.** → Neither Chromium nor the store offers a way to move it. Most extensions sync or export their own.

## Migration Plan

Nothing stored changes. The change ships in one pull request with one engine build. Reverting it leaves users' files unreadable until it returns, and nothing else.
