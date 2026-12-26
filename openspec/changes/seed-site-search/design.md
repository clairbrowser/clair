# Design

## Context

See proposal.md for why, and the specs for the behavior. What shapes the approach, read in Chromium's source at the pinned version:

- **A profile's search engines** are `TemplateURLService`'s, stored in the profile's `Web Data`. `chrome://settings/searchEngines` and the command bar's autocomplete both read that one service.
- **Three states.** An entry is active, deactivated by the user, or unspecified. Entries Chromium collects are unspecified, which counts as inactive, and `safe_for_autoreplace`. Adding, editing or activating one in settings clears `safe_for_autoreplace`; deactivating doesn't.
- **Offers need a whole keyword.** `AutocompleteController::UpdateAssociatedKeywords` offers a search only when the typed text, or the text a row fills in, is exactly a keyword. Clair turns inline completion off, so `wiki` offers nothing for `wikipedia.org`.
- **The service loads late,** on first use by the command bar, settings or a page's search form. A guest or incognito window uses its original profile's.
- **Arc did the same.** It added its sites to Chromium's search engines, already active, and left the ones Chromium collected inactive.

## Goals / Non-Goals

**Goals:** one list of site searches, Chromium's, with no second list in `ClairUI`; no added work at launch; a later update can add sites to profiles that already have the list.

**Non-Goals:** changing or removing, in a profile that has it, a site Clair added earlier. That's why Amazon and Wikipedia are local from the first version: a profile given `amazon.com` keeps it.

## Decisions

### D1. The sites are real entries, not a list in the command bar

Clair adds each site to `TemplateURLService`. The alternative, a list the command bar consults beside Chromium's, needs no stored state, but settings wouldn't show it and removing a site there would change nothing.

### D2. A hook where Chromium creates the service

`engine/patches/clair/site-search.patch` adds one call to `TemplateURLServiceFactory::BuildServiceInstanceForBrowserContext`, `clair::AddSiteSearchesWhenLoaded(profile, service)`, with its include (`nogncheck`, as Clair's other hooks) and the `BUILD.gn` entries. The code is in `engine/overlay/chrome/browser/clair/`: `clair_site_search.{h,mm}` adds the sites, and `clair_site_search_list.{h,mm}` is the list, in plain C++ so that a script test covers it without Chromium.

It registers `RegisterOnLoadedCallback` and never calls `Load()`, so nothing loads earlier than it does today. Whatever loads the service first gets the sites before it can list them. The subscription is kept as the profile's user data.

*Alternative:* observe `ProfileManager`, as `ClairDownloads` does. It needs no patch to the factory, but misses guest profiles and has to load every profile's search engines at launch.

### D3. Each site once per profile, by the list's version

The list has a version, 1 in this change, and each site in it carries the version that added it. The profile preference `clair.site_searches_version`, an integer that defaults to 0, holds the version the profile has been given. It's registered in `clair::RegisterProfilePrefOverrides`.

When the service has loaded and the preference is below the list's version, Clair goes through only the sites newer than the preference, then sets it to the list's version. So:

- a new profile, or one from before this change, has 0 and gets every site;
- an update that adds a site raises the list's version, and existing profiles get that site alone;
- a site the user removed belongs to a version the profile already has, so it isn't looked at again;
- a profile used with a newer Clair and then an older one keeps the higher number, and gets nothing twice.

To add a site later: append it with the next version, and raise the list's version. A profile whose data is reset, and each guest session, starts from 0.

*Alternatives:* a yes-or-no preference, with which a site added later would never reach existing profiles; adding whatever is missing at each launch, which would bring removed sites back; saving the keywords already added, which says the same as one number in more space.

### D4. What happens to an entry already there

For each site, by keyword (`GetTemplateURLForKeyword`):

| Entry under the keyword | Clair |
|---|---|
| None | adds its own |
| Collected by Chromium, untouched: `safe_for_autoreplace`, unspecified, not built in | adds its own; `TemplateURLService::Add` removes the replaceable one |
| Anything else: the user's own, edited, activated or deactivated | leaves it |

Clair's entries are active and not `safe_for_autoreplace`, as those added in settings are. Chromium then doesn't collect the same host again or replace the entry. An entry for the same site under another keyword (the user's `yt`) isn't looked for: both work.

### D5. The addresses

| Site | Address |
|---|---|
| Google Drive | `https://drive.google.com/drive/search?q={searchTerms}` |
| Gmail | `https://mail.google.com/mail/u/0/#search/{searchTerms}` |
| Google Maps | `https://www.google.com/maps/search/{searchTerms}` |
| Google Calendar | `https://calendar.google.com/calendar/u/0/r/search?q={searchTerms}` |
| Google Docs | `https://docs.google.com/document/u/0/?q={searchTerms}` |
| Dropbox | `https://www.dropbox.com/search/personal?query={searchTerms}` |
| Amazon | `https://www.<store>/s?k={searchTerms}` (D9) |
| GitHub | `https://github.com/search?q={searchTerms}` |
| Figma | `https://www.figma.com/files/search?q={searchTerms}` |
| X | `https://x.com/search?q={searchTerms}` |
| YouTube | `https://www.youtube.com/results?search_query={searchTerms}` |
| Wikipedia | `https://<edition>.wikipedia.org/w/index.php?search={searchTerms}` (D9) |
| Reddit | `https://www.reddit.com/search/?q={searchTerms}` |
| SoundCloud | `https://soundcloud.com/search?q={searchTerms}` |
| LinkedIn | `https://www.linkedin.com/search/results/all/?keywords={searchTerms}` |
| Apple Music | `https://music.apple.com/search?term={searchTerms}` |
| Spotify | `https://open.spotify.com/search/{searchTerms}` |

Each was requested on 2026-12-25, signed out. Ten answered at their search address (HTTP 200; what the page showed wasn't checked). Drive, Gmail, Calendar, Docs, Dropbox, Figma and LinkedIn answered with a sign-in page, so their results are still to be checked signed in (task 1.4). Apple Music's address names no country, and the site redirects to one itself.

All are version 1 (D3). They are added in this order, which D6 uses. ungoogled-chromium's domain substitution rewrites Google and YouTube addresses only in the files on its list, and overlay files aren't on it.

### D6. The partial match is in Clair's autocomplete, not Chromium's

`-resultChanged` in `clair_autocomplete.mm` already copies each row's offered keyword to `ClairUI`. When the first row has none and the bar isn't in keyword mode, it asks `TemplateURLService::AddMatchingKeywords` for keywords starting with the text. It keeps active, ordinary entries that take a search, and offers the one with the lowest ID, which is the one added first.

Built-in engines are left out: they match without being activated, so `b` would offer Bing. The first row still opens what it says: only Tab uses the offer.

*Alternatives:* a patch to `UpdateAssociatedKeywords`, which would change every Chromium surface that shows offers for a rule only Clair has; short keywords such as `yt`, which would need no matching but wouldn't be Arc's behavior, and `wiki` still wouldn't match `wikipedia`.

### D7. What Tab leaves in the field, and Delete puts back

`CommandBarModel.acceptKeyword()` drops the keyword from the start of the text and searches the rest. With a partial match the text is itself the start of the keyword, so the rest is empty. The model keeps the part it took, as typed, and `deleteBackwardInEmptyField()` puts that back instead of the keyword. `ClairHost.h` doesn't change.

### D8. No icon until the site is visited

The field's icon comes from the profile's favicon database, and stays the magnifier when that has none. Fetching icons would contact 17 sites the user may never open, and shipping them would put other companies' logos in the app.

### D9. Amazon by region, Wikipedia by language

Both are read once, as the sites are added, from macOS: the region from `NSLocale.currentLocale`, the language from the first of `NSLocale.preferredLanguages`. Both follow what the user set in System Settings, including a language set for Clair alone. Nothing is asked over the network.

They are the only two of the 17 that need it. Apple Music picks the country itself, and the others have one address everywhere. Wikipedia's `www.wikipedia.org` address isn't enough: it goes to the English edition even for a browser that asks for German.

**Amazon's store, by region code.** The store's host is also the keyword, so `amazon.de` typed whole is offered too; `ama` finds any of them.

| Regions | Store |
|---|---|
| CA, DE, EG, ES, FR, IE, IN, IT, NL, PL, SA, SE, SG, AE | `amazon.` and the code in lower case |
| AU, BE, BR, MX, TR | `amazon.com.` and the code in lower case |
| GB, JP, ZA | `amazon.co.uk`, `amazon.co.jp`, `amazon.co.za` |
| AT | `amazon.de`, where `amazon.at` leads |
| Any other | `amazon.com` |

**Wikipedia's edition, by language code,** without script or region (`zh-Hant` is `zh`, `pt-BR` is `pt`): `ar`, `bg`, `ca`, `cs`, `da`, `de`, `el`, `en`, `es`, `et`, `eu`, `fa`, `fi`, `fr`, `he`, `hi`, `hr`, `hu`, `id`, `it`, `ja`, `ka`, `ko`, `lt`, `lv`, `ms`, `nl`, `nn`, `pl`, `pt`, `ro`, `ru`, `sk`, `sl`, `sr`, `sv`, `ta`, `th`, `tr`, `uk`, `ur`, `vi` and `zh`; `nb` and `no` are `no`; any other is `en`. The keyword stays `wikipedia.org`, since `wiki` isn't the start of `de.wikipedia.org`.

Requested on 2026-12-25, every edition answered, and so did 10 of the 23 stores. The other 13 held off an automated request (HTTP 202 or 503), so their addresses are still to be opened in a browser (task 1.4). All stores use the same path.

*Alternatives:* a full list for each locale, which would repeat 15 sites in every one; Chromium's country (`regional_capabilities`), which decides the search engine choice and isn't what the user set in System Settings.

## Risks / Trade-offs

- **[Someone who moves, or changes their Mac's language, keeps the first store and edition]** → They can edit the entry in settings. Following the change would overwrite an entry that is theirs to edit.

- **[A single letter now offers a site, so `d` followed by Tab enters Google Drive's search]** → Tab did nothing there before, Return is unchanged, and Delete undoes it.
- **[A crash just after the first use could save the preference but not the entries, and the sites would never be added]** → The two are written within seconds of each other, by different files. The window is accepted: the user can add a site in settings, and the opposite order would bring removed sites back.
- **[A site changes its search address]** → A new address in Clair reaches only new profiles. Users can edit theirs.
- **[Google Maps searches on `www.google.com`, so its icon is that host's, not Maps']** → Accepted.
- **[`add-content-blocking` also modifies `chromium-engine`'s "Browser behavior as in ungoogled-chromium outside Clair's interface"]** → Whichever is synced second merges both edits by hand.

## Migration Plan

Existing profiles get the sites at the first use of their search engines after the update. Going back to an earlier version leaves them as ordinary entries, which work there for their whole keyword.
