# Proposal

## Why

Arc's command bar can search well-known sites from the start: type `wiki` or `y`, press Tab, and search Wikipedia or YouTube, without ever having visited them. Clair has the same Tab search, but a new profile has almost nothing to use it with. Chromium collects a site's search only after the user has searched there, adds it as inactive, and waits for the user to activate it in settings. It also offers a site only once its whole keyword is typed.

## What Changes

- **17 sites are searchable in every profile:** Google Drive, Gmail, Google Maps, Google Calendar, Google Docs, Dropbox, Amazon, GitHub, Figma, X, YouTube, Wikipedia, Reddit, SoundCloud, LinkedIn, Apple Music and Spotify. It's Arc's list without Asana and without `twitter.com`, which is defunct (X stays, as `x.com`).
- **Amazon and Wikipedia are local.** Amazon is the store of the Mac's region (`amazon.de` in Germany), or `amazon.com` where there is none. Wikipedia is the edition in the Mac's first language, or the English one.
- **They are ordinary entries in Chromium's list.** Clair adds them to the profile's search engines, already active, so `chrome://settings/searchEngines` lists them and the user can edit, deactivate or remove each one there. The command bar and the settings page always agree.
- **Each site is added once per profile,** in new profiles and in existing ones after the update. Clair can add more sites in later versions, and existing profiles get only the new ones. A site the user removes never comes back, and an entry the user already has for a site's keyword is left alone.
- **The command bar offers a site from the first letters of its keyword.** `wiki` offers "Search Wikipedia" although the keyword is `wikipedia.org`. This covers every active site search, including the user's own.
- **Delete in the empty field puts back what was typed** before Tab (`wiki`), not the whole keyword.

**Out of scope:** activating the sites Chromium collects by itself, which stay inactive as in Chrome and Arc; a Clair page for site searches; each site's own color in the command bar; icons for sites never visited; suggestions from the sites while searching them; sites offered only in some regions, which a later version can add; following a change of region or language after the sites were added.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `search-engine`: every profile gets the site searches once, as active entries the user controls in Chromium's settings.
- `command-bar`: a site search is offered from the start of its keyword, and Delete puts back what was typed.
- `chromium-engine`: the site searches join the search defaults that differ from ungoogled-chromium's, and a hook hands each profile's search engines to Clair.

## Impact

- **Engine:** a new overlay file with the list and the seeding, a small patch that calls it, one new preference per profile (the version of the list it has), and the partial match in `clair_autocomplete.mm`. The engine key changes, so the pull request needs an engine build. `native/ClairHost.h` doesn't change.
- **`ClairUI`:** `CommandBarModel` remembers what was typed before Tab. No new strings: site names are brand names.
- **Existing users:** the 17 sites appear in each profile's list at the first use after the update.
- **Privacy:** adding and offering a site sends nothing. Clair contacts it only when the user runs a search there. The region and language are read from the Mac's settings, not looked up.
- **Tests:** unit tests for `CommandBarModel`, a script test for the list with its stores and editions, and runtime tests for the seeding and the offer.
- **Docs:** `docs/product.md`, `docs/reference/arc-window.md`, `scripts/engine/README.md`, and a Changie fragment.
