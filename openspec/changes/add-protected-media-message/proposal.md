# Proposal

## Why

Clair can't play media protected by Widevine DRM: the engine is built with Widevine on, but Clair never downloads Google's decryption module, so every page that asks for it is refused. Clair says nothing about it. A user signs in to Netflix, presses play, and gets Netflix's own error, which sends them to a Chromium setting that changes nothing; on Disney+ the player just never starts. Safari, which every Mac has, plays these sites.

## What Changes

- **A message when a page needs protected media.** A balloon hangs from the site-controls button, titled "Can't play protected media", saying "Clair can't play copyright-protected video or audio on this page. Open it in Safari instead.", with an "Open in Safari" button and, beside it, a small copy-link button with the Copy URL icon. It stays until the user clicks away from it.
- **Shown on arrival at a known service.** Clair keeps a fixed list of streaming services that need Widevine (Netflix, Disney+, Spotify, Prime Video, YouTube TV and others). The message shows as soon as a tab arrives at one, so the user doesn't sign in first and find out afterwards.
- **Shown when any other page tries and fails.** On a page that isn't on the list, the message shows when the page asks for Widevine right after the user clicked or pressed a key in it, and nothing starts playing in the next 5 seconds.
- **A notice in the page's corner instead**, when no site-controls button can show (toolbar and sidebar both hidden, a page in full screen): "Can't play protected media" with an "Open in Safari" button.
- **Open in Safari** opens the page's address in Safari and leaves Clair's tab as it is.
- **A "Settings" section in the Site Control Center**, after "Extensions", with a switch for the site of the page shown: "Suggest Opening in Safari". Turning it off stops the message for that site.
- **Arc's motion for both popovers.** The Site Control Center and the balloon grow from their arrow's tip as they fade in, and shrink back as they fade out, as Arc's popovers and Clair's plus menu do, in place of the system's popover animation. With Reduce Motion they show and go at once.
- **A small engine hook** tells Clair when a page asks for Widevine. It changes nothing about what Chromium answers.

**Out of scope:** playing protected media in Clair, by downloading Widevine or by showing the page in WebKit; opening Safari in a private window, which Safari offers no way to ask for; other browsers than Safari; a list the user can edit; a setting in the Settings window; pages that need only FairPlay or PlayReady, which no Chromium browser on a Mac plays.

## Capabilities

### New Capabilities

- `protected-media`: the services Clair knows need protected media and how a page is matched to one, how Clair notices any other page trying, the message and where it shows, Open in Safari and the copy-link button, and the setting for each site.

### Modified Capabilities

- `site-control-center`: a "Settings" section after the grid of extensions, with the "Suggest Opening in Safari" switch, and Arc's motion as it opens and closes.
- `chromium-engine`: one more hook, which tells Clair's code that a page asked for a DRM key system.

## Impact

- **`ClairUI`:** the list and its matching, the message's logic, the balloon, an action button on the corner notice, the Site Control Center's section, a preference for the sites turned off, and new strings in `native/ClairUI/Localizable.xcstrings`.
- **Engine:** one small patch in the renderer's key-system lookup and the browser's key-system support, new overlay code that passes the request on, and `native/ClairHost.h` gains the call that reports it and the one that names a page's site. The engine key changes once, in the second phase.
- **Tests:** unit tests for the matching, the message's logic and each new view; a runtime test class with a local page that asks for Widevine.
- **Docs:** `docs/native-window.md`, `docs/building.md`'s list of patches, `docs/product.md`, and a Changie fragment for each phase.
- **Translations:** the new strings go to the shipped languages through Crowdin.
- **Other work in flight:** `add-content-blocking` also adds a row to the Site Control Center, between the grid and the footer. Whichever lands second places its row with the other's.
- **Delivery:** two phases, one pull request each, listed in `tasks.md`: the known services first, with no engine work, then the hook and the detection.
