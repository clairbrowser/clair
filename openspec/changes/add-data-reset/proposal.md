# Proposal

## Why

Clair has no way to start over. A user who wants their data gone, or a clean Clair, has to find its folder in the Library, its preferences and its keychain item, and delete them by hand while Clair isn't running. Chromium's "Clear browsing data" works one profile at a time and leaves profiles, Spaces, pinned tabs and settings.

## What Changes

- **A "Delete All Data & Reset…" button** in a card of its own at the end of Settings › Advanced.
- **A dialog asks first.** It says what is deleted, that downloads in progress are cancelled, and that it can't be undone. Its red "Delete and Quit" button takes a click: Return doesn't choose it.
- **Clair quits without asking again**, whatever "Warn before quitting", a page's unsaved changes or a download would normally ask.
- **Everything Clair keeps for the user is deleted** as it quits: every profile with its Spaces, tabs, bookmarks, history, logins and extensions, Clair's settings, its caches, its keychain item and the web apps installed from it.
- **The next launch is a first run**, so onboarding shows from its welcome screen. Clair doesn't reopen by itself.

**Out of scope:** resetting one profile, or only the settings; relaunching after the reset; a backup or an undo; overwriting the deleted data on the disk or reaching its copies in backups; the user's downloaded files; macOS's own records of Clair, such as the default browser and its permissions; files for every user of the Mac in `/Library/Application Support/Clair`.

## Capabilities

### New Capabilities

- `data-reset`: what "Delete All Data & Reset…" asks, how Clair quits for it, what it deletes and keeps, and what the next launch shows.

### Modified Capabilities

- `settings-window`: the Advanced page ends with the reset's card.
- `dialogs`: a dialog may have a destructive button that only a click chooses, with no default button.
- `chromium-engine`: one more hook, which tells Clair's code that the browser has shut down, so it can delete the data, or that a quit was called off, so it doesn't.

## Impact

- **Engine:** new overlay files, `clair_data_reset.{h,mm}`, a hook patch at the end of Chromium's shutdown and where a quit is called off, and one new method in `native/ClairHost.h`. The engine key changes, so the branch needs an engine build.
- **`ClairUI`:** the Advanced page's card, the dialog, a button role in `ClairDialog`, and new strings in `native/ClairUI/Localizable.xcstrings`, translated through Crowdin.
- **Onboarding:** no change. It already shows on a new data folder's first run.
- **Other apps:** native messaging hosts that other apps registered in Clair's data folder go with it. An extension that talks to such an app may not reach it until the app registers again.
- **Tests:** unit tests for the card, the dialog and the button role, and a runtime test class that resets Clair on a hosted runner.
- **Docs:** `docs/native-window.md`, and a Changie fragment.
