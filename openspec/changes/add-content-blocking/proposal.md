# Proposal

## Why

Clair blocks nothing a page loads. A user who wants ads, trackers or cookie banners gone has to find and install an extension, and Arc and Dia, which Clair follows, both block them out of the box. Ad blocking has been out of Clair's scope until now, and its Site Control Center lacks Arc's "Block Ads & Trackers" row; this change adds both, with the blocking built into the engine on Brave's [adblock-rust](https://github.com/brave/adblock-rust).

## What Changes

- **Clair blocks ads, trackers and cookie banners itself**, from the filter lists the community maintains (EasyList, EasyPrivacy, uBlock Origin's lists and regional lists). It blocks requests, the frames ads load in among them, stops the ad tabs a click opens, hides page elements and runs the lists' scriptlets, in every profile and in incognito windows.
- **Clair takes tracking parameters off addresses** (`fbclid`, `gclid` and the like) when one site sends the user to another, as Brave does and from Brave's list. "Block trackers" turns it on and off with the rest.
- **Three categories, each a set of lists.** Ads, trackers and cookie banners each have a master switch, which is on when at least one of the category's lists is on. Turning a switch on turns all of its lists on; turning it off turns them all off. Regional lists count towards "Block ads": turning one on turns that switch on, turning the switch off turns them off, and turning the switch on leaves them off.
- **A new Settings page, Privacy**, second in the toolbar, with "Block ads", "Block trackers" and "Block cookie banners", an info icon on the last that says "Blocking cookie banners may cause pages to load incorrectly", and a "Customize…" button.
- **Customize… opens a dialog of lists**, laid out as Arc's: sections Ad Blockers, Trackers, Cookie Banners and Regional Ad Blockers, each list a checkbox with an info button.
- **Ads and trackers are blocked by default**, cookie banners aren't. That holds for a new user and for one who updates.
- **Onboarding gains a Privacy screen**, after the import and before the location bar, with the same three switches and Customize….
- **The Site Control Center gains a "Block Ads & Trackers" switch**, first in its "Settings" section, that turns all blocking off for the site of the page shown.
- **Clair downloads the lists from their publishers**, as uBlock Origin does, and keeps them current. EasyList and EasyPrivacy ship in the app, so blocking works before the first download.
- **One setting for the whole app.** The lists chosen and the sites excluded are the same in every profile.

**Out of scope:** detecting or warning about ad-blocking extensions; lists the user adds by URL, and rules the user writes; settings per profile; a count of what was blocked, or any other indicator in the window; a mirror of the lists run by Clair; blocking a page the user navigates to; the lists' rules that rewrite a page's body (`$replace`, HTML filtering); the filter lists' own rules for taking parameters off addresses (`$removeparam`); finding trackers behind a site's own subdomain (CNAME); an entry in `chrome://settings`.

## Capabilities

### New Capabilities

- `content-blocking`: what Clair blocks and where, the categories and their lists, the master switch rule, the defaults, the sites excluded, how lists are downloaded and kept current, and what a download sends.

### Modified Capabilities

- `settings-window`: a Privacy page, second in the toolbar, with the three switches and Customize…, and the dialog it opens.
- `onboarding`: a Privacy screen between the import and the location bar, so Skip and Continue on the import lead to it.
- `site-control-center`: a "Block Ads & Trackers" switch in the "Settings" section, which now shows on every web page.
- `chromium-engine`: Clair's hooks may also hand requests, pop-ups and frames to its content blocking, the engine may carry Rust crates of Clair's, and a patch may open up the crates Chromium has that they need.

## Impact

- **Engine:** `adblock` 0.14.0 and the 24 crates it needs that Chromium's tree lacks, most of them for reading CSS selectors, built by the engine's Rust toolchain; new overlay code under `engine/overlay/` for the lists, their updater, the filter engine, the request filter and the renderer's cosmetic filter; a few small hook patches, and one that lets three of Chromium's own crates be used; new preferences in Local State; a new folder in Clair's data folder for downloaded lists. `native/ClairHost.h` gains the lists, their switches and the excluded sites. The engine key changes once on `main`. The crates are added in Clair's layer of the build, so the runner updates its tree in place.
- **`ClairUI`:** the Privacy page and the lists dialog in the Settings window, the onboarding screen, the Site Control Center's switch, the switch logic, and new strings in `native/ClairUI/Localizable.xcstrings`.
- **App packaging:** EasyList and EasyPrivacy snapshots, Brave's list of tracking parameters, and uBlock Origin's scriptlets and redirect resources, in the app bundle, with a script that refreshes them.
- **Network:** Clair makes requests it never made before, to the list publishers' hosts (`easylist.to`, `ublockorigin.github.io`, `secure.fanboy.co.nz` and the regional lists' hosts), on a schedule and with nothing that identifies the user beyond the request itself.
- **Licences:** adblock-rust and its CSS parser are MPL-2.0, as are the procedural filter script and the matching of tracking parameters, both adapted from Brave, and Brave's list of those parameters, and the other crates MIT, Apache-2.0 or both; EasyList and EasyPrivacy are GPL-3.0 or CC BY-SA 3.0; uBlock Origin's lists and resources are GPL-3.0. All fit Clair's GPL-3.0, and each is credited. The other lists are downloaded by the user's Clair, never shipped.
- **Tests:** a script test for the engine's list code; unit tests for the switch logic and each new view; one runtime test class with a local list server; every test launcher keeps list downloads off.
- **Docs:** `docs/native-window.md`, `docs/building.md`, `docs/product.md`, a new `docs/content-blocking.md`, and a Changie fragment for the second pull request.
- **Translations:** through Crowdin after the merge, as every new string's.
- **Delivery:** two pull requests, as `tasks.md` lists them: the engine, with nothing on, then the interface, which turns the defaults on. The tracking parameters came between them, in one of their own. The second starts once a night's runtime suite has passed on the first, so no release blocks without a way to turn it off, and none turns blocking on untested.
