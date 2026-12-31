# Proposal

## Why

Nothing takes a user's Clair to another Mac or keeps a copy of it. Clair has no sync before 1.0.0, and copying its data folder ties the copy to one version and carries cookies and other private data along. Clair already imports from Safari, Arc, Dia and Chrome, so a file it can write and read back fills the gap with little that is new.

## What Changes

- **"Export Clair Data…" in the Clair menu**, right under "Import from Another Browser…". Its dialog lists the profiles, all ticked, and a History checkbox, says that the file isn't encrypted, and saves "Clair Export <date>.zip" where the user chooses.
- **The file** holds, for the ticked profiles, their Spaces, favorites, pinned tabs, folders, splits, Today tabs, bookmarks, history, the list of their Chrome Web Store extensions and their link rules, with custom names and icons, and Clair's own settings. It is a plain .zip of JSON, HTML and PNG files, and its bookmarks open in any browser.
- **Clair as a source of the import dialog**, last of the cards and always there, in onboarding too. It asks for the file, as Safari's does, then shows the usual profile and extension steps, and never asks to quit Clair.
- **A Settings checkbox on that import**, ticked at first. In an import from the menu, a note beside it says it replaces the current settings. Sites with a setting of their own are added to the user's.
- **The import brings what it drops today**: a tab's custom icon, a split's name, and the order of Spaces that use different profiles.

**Out of scope:** passwords, cookies, sign-ins, autofill and extensions' own data; Chromium's own settings (`chrome://settings`), such as site permissions and search engines; what belongs to one Mac, namely the default browser, download folders, the sidebar's width and which folders are open; incognito and blank windows; encrypting the file; scheduled exports; a restore that replaces what Clair has, since an import adds to it.

## Capabilities

### New Capabilities

- `data-export`: the menu item and its dialog, what an export holds and leaves out, the file and its format's compatibility, and what happens when an export fails.

### Modified Capabilities

- `browser-import`: a Clair source, its file step, its Settings checkbox, and custom icons, split names and Space order from an export.
- `onboarding`: "Export Clair Data…" is disabled while onboarding shows, and the screens after the import show the settings it brought.

## Impact

- **Engine:** a new overlay file that reads Clair's stores, bookmarks, history, icons and extensions into a snapshot; `clair_importer.mm` takes icons as files, custom icons, split names and Space positions. `native/ClairHost.h` gains one call. The engine key changes once. No new patch.
- **`ClairUI`:** the menu item, the export dialog, the export format's writer and reader in `native/ClairUI/Export/` and `native/ClairUI/Import/`, the new source, the Settings checkbox, and new strings.
- **Data format:** a new one that users keep, so later versions of Clair must read it. An ADR records it.
- **Privacy:** the file holds browsing data unencrypted. The dialog says so, only the user can read the file, and nothing is sent anywhere.
- **Dependencies:** none.
- **Tests:** unit tests for the format, the flow and the settings; one runtime test that exports and imports back.
- **Docs:** `docs/native-window.md`, `docs/product.md`, an ADR and a Changie fragment.
