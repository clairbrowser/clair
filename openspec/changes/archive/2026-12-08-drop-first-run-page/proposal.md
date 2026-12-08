# Proposal

## Why

ungoogled-chromium opens `chrome://ungoogled-first-run` in a tab on a browser's first run. Clair rebrands it (`engine/patches/clair/first-run-page.patch`), but the page is still ungoogled-chromium's: it points to its wiki, its FAQ and its flags, and tells people to install extensions and dictionaries by hand in ways Clair doesn't need. A new Clair user's first sight shouldn't be a page about another project.

## What Changes

- **A first run opens no first run page.** It opens what any launch opens.
- **`chrome://ungoogled-first-run` goes away.** The page isn't registered, so its URL doesn't load, and it isn't listed among the `chrome://` URLs.
- `first-run-page.patch`, which rebranded the page, is replaced by `no-first-run-page.patch`, which takes it away.

**Out of scope:**
- A first run experience of Clair's own.
- Chromium's own first run behavior, such as importing from another browser when initial preferences ask for it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app-identity`: in "Isolated user data location", the scenario "The first run page" says Clair has none, where it described Clair's rebranded page.

## Impact

- **Engine:** `engine/patches/clair/no-first-run-page.patch` replaces `first-run-page.patch` in `engine/patches/series`. The engine key changes, so the engine is rebuilt.
- **Packaging:** `scripts/package/verify-app.sh`'s check for other browsers' folders still applies; its comment names the new patch.
- **Tests:** the runtime suite's first run page test checks that a forced first run opens no first run page and that its URL doesn't load.
