# Design

## Context

The engine keeps which lists are on and whether the user ever chose. `ContentBlockingModel.start()` sets the catalog's defaults again at every launch until they did, which would drop a regional list onboarding had turned on. The import dialog is itself a `ClairDialog`, and a window shows one dialog at a time, so a second one would wait behind it for good.

## Goals / Non-Goals

**Goals:** no engine input changes; no new stored preference.

**Non-Goals:** knowing where the Mac is; telling an ad blocker by anything but its Web Store ID.

## Approaches

For keeping the regional list across launches:

1. **Keep the regional lists that are on while the user hasn't chosen** (picked). The engine already saves lists set as defaults, and only onboarding turns a regional one on without the user choosing. Nothing new is stored, and lists a later catalog makes a default still arrive.
2. Save it as the user's choice. Simplest, but a user who only clicked through onboarding would never get a later default list.
3. Work the locale's lists out at every launch. That would turn them on for everyone who never chose, on an update, unasked.

## Decisions

- **The map from locale to lists is in `ClairUI`** (`RegionalBlockLists`), by list ID. In the catalog it would be an engine input. The regions and languages are uBlock Origin's own for each list (`assets/assets.json`), with the other countries of the same language added for Arabic, Spanish and Portuguese. An ID that isn't in the catalog is ignored.
- **Region and first language both count**, each adding its lists: Korean on a Mac set to the United States gets List-KR, and English on one set to Germany gets EasyList Germany. Only the first language counts, since the others are often left over.
- **The lists turn on as the privacy screen shows**, not when onboarding starts: that is where the user can see and change them, and a list downloads as soon as it's on.
- **The ad blockers are Dia's**, 19 Web Store IDs from its app. Brave's four are among them. Five are no longer in the store under any name; they stay, since an old browser may still have them.
- **`ImportFlow` asks through a closure**, as it does for folder access, so it still knows nothing of windows. The import dialog swaps its card for the question (`ClairDialog.swap(to:)`), and onboarding shows a dialog on its window.
- **"Import Anyway" is a leading button, with no key.** As the cancelling button it would take Esc, and Esc must not bring the ad blocker over. Return and Esc both choose "Don't Import".
- **The dialog's flow updates go to the import's own page.** The step can change under the question, as when the old browser quits, and `update` writes to the page on top.

## Risks / Trade-offs

- [A list's publisher sees a request before the user could uncheck it] → Only on the privacy screen, over HTTPS, with no cookies, as every list's download.
- [Dia's list ages] → It's one set of IDs, with where it came from beside it.
- [Turning "Block ads" off and on brings back a regional list the user had unchecked] → Asked for, and the same as for any Ad Blockers list.
