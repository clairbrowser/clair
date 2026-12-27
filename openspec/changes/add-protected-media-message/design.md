# Design

## Context

See `proposal.md` for why. What shapes the approach:

- **Clair has no Widevine.** ungoogled-chromium's `flags.gn` sets `enable_widevine=true`, so the key system's code is compiled in, but the decryption module arrives through the component updater, and the filter in `engine/patches/clair/restore-web-store.patch` lets only the components of ADR 007 through. With no module, Widevine is never registered, and `navigator.requestMediaKeySystemAccess('com.widevine.alpha')` rejects with `NotSupportedError`.
- **What pages do in Clair**, measured on 26 December 2026 in a test copy, signed out unless said otherwise, with a script logging every key-system request and media event:

  | Page | Asks for Widevine | Plays |
  |---|---|---|
  | YouTube watch page, YouTube Music, a Twitch channel | no | yes |
  | CNN videos | yes, as it loads | yes |
  | SoundCloud Discover | yes, as it loads | nothing to play yet |
  | Spotify track | yes, as it loads | no |
  | Shaka Player demo with a Widevine stream, Bitmovin's DRM demo | yes, as it loads | no |
  | Netflix, Disney+, HBO Max and YouTube TV, signed out | no | n/a |
  | Netflix, signed in, on pressing play | yes, once | no; its error names `chrome://settings/content/protectedContent` |
  | Disney+, signed in, on pressing play | yes, then `waitingforkey` a second later | no |

  So a request alone says little: news and music sites ask as they load and play fine. The streaming services ask only at the moment the user presses play, and say nothing before that. No page fired an `encrypted` event: a player that is refused the key system never loads the media.
- **Helium,** another Chromium browser, notices these requests in the engine: a patch in `KeySystemsImpl::UpdateIfNeeded` reports each Widevine request to the browser over a method added to `media.mojom.KeySystemSupport`, which prompts the user to install Widevine.
- **The window's pieces.** The site-controls button is in the toolbar (`PageHeaderView`, on by default), in a Peek's and a pane's header, and in the sidebar's URL field when the toolbar is hidden, where it shows on hover. The Site Control Center hangs from a `PopoverAnchorView` over each. The corner notice (`NoticePopup.swift`) shows one line with an optional share button and leaves after 5 seconds. A tab already reports whether it plays media (`ClairTab.mediaPlayback`).

## Goals / Non-Goals

**Goals:**

- The user learns that Clair can't play a service before signing in to it.
- A page that isn't on the list still gets the message when playing fails, without one for pages that only ask.
- The first phase needs no engine build.
- The engine patch is a hook that only reports.

**Non-Goals:**

- Knowing for certain that a page's media is protected. The detection is a heuristic, and the list is what makes the common cases exact.
- Detecting a page that asked for Widevine as it loaded and fails only later, when the user presses play, without asking again. Spotify does this and is on the list.

## Decisions

### D1. Two phases: the known services first, then the detection

1. **Phase 1, `ClairUI` only:** the list, the balloon, the corner notice's button, Open in Safari, Copy Link, the "Settings" section and its preference. No engine input changes, so it merges without an engine build.
2. **Phase 2, the engine and `ClairUI`:** the hook patch, the overlay code, the contract's two additions, the detection rule, and the switch on pages that aren't listed.

Each phase is one pull request with its own tests, documentation and Changie fragment. `docs/CONTRIBUTING.md` asks for one pull request per change unless the author says otherwise; splitting here keeps the engine build off the part that covers almost every real case. The change's folder is deleted in phase 2.

**Alternative:** one pull request. It would hold the list and the balloon back for an engine build they don't need.

### D2. The list lives in `ClairUI`

The services are a Swift table in `ClairUI` (`ProtectedMediaSites`), each entry a service, a host, an optional path, and the site its setting is kept under. Several entries may be one service, as `max.com` and `hbomax.com`. Matching is a pure function, tested entry by entry against `protected-media`'s scenarios.

- **Why not the engine:** every edit to the list would change the engine key. The list will change more often than Chromium does.
- **Players, not whole domains.** `open.spotify.com` is listed and `spotify.com` isn't, so a sign-in or marketing page elsewhere on the domain shows nothing. Tidal is the exception: its player's old host, `listen.tidal.com`, now redirects every address to `tidal.com`, so that is listed. Netflix and the other video services are listed whole, since the point is to tell the user before signing in.
- **Which services:** the large video and music services known to need Widevine in a Chromium browser. Left out for now, with nothing checked here: Joyn, Rakuten TV, SkyShowtime, NOW, WOW, Showmax, Audible, Canal+, OSN+, Anghami and U-NEXT. Adding one later is a one-line change with no engine build, and the detection covers them meanwhile.
- **What was checked,** on 26 December 2026 from the United States, signed out, by loading each service's front page in a test copy and reading the address it ended at:
  - *Checked, and matching its entry:* Netflix, Disney+, HBO Max (`max.com` redirects to `hbomax.com`), Prime Video (`primevideo.com`, and `/gp/video` on `amazon.com` and `amazon.de`), Hulu, Apple TV, Peacock, Paramount+, Crunchyroll, JioHotstar (`jiohotstar.com` redirects to `hotstar.com` there), Tencent Video, YouTube TV, Spotify, Apple Music, Deezer and Amazon Music (`music.amazon.com` and `music.amazon.de`).
  - *Checked, and corrected:* Tidal, from `listen.tidal.com` to `tidal.com`.
  - *Not checked:* Amazon's ten other stores, for Prime Video and Amazon Music, which are taken to be laid out as those two; and `jiohotstar.com` from India.
  - Only Netflix, Disney+ and Spotify were seen failing to play in Clair.
- **For tests,** the environment variable `CLAIR_TEST_PROTECTED_MEDIA_SITES` adds entries (comma-separated, `host` or `host/path`), as `CLAIR_TEST_FEED_URL` overrides the update feed. Several listed domains are on the HSTS preload list, so a runtime test can't serve them from a local server.

### D3. The message's state is per tab, in `ClairUI`

A `ProtectedMediaModel`, one for the app since a tab can move between windows, holds for each tab the service the message last showed for. The pure rule (`ProtectedMediaLogic`) takes the page's service, whether it's the active tab, the site's setting and that record, and answers show or not.

- **Arrival** is judged when the tab's URL changes: the new page matches an entry whose service differs from the record. The service and not the site: Apple TV and Apple Music are two arrivals on one site, and a redirect from `max.com` to `hbomax.com` is one arrival on two. A background tab is judged again when it becomes active.
- **While the site's setting is off,** an arrival is recorded without showing, so turning the switch on again shows nothing until the next one.
- **The record clears** when the tab's page leaves the service, so coming back shows the message again (`protected-media`, "Message on arriving at a known service").
- **Nothing is persisted:** a tab restored at launch shows the message when first selected, like a tab that arrives.

### D4. One site-controls popover, which shows the Site Control Center or the balloon

The Site Control Center's popover is refactored into one the balloon uses too, before the balloon is added.

- **Today.** `PopoverAnchorView` is already a general presenter: it shows a transient `NSPopover` from a button while the model wants one. What is particular to the Site Control Center is around it: the model's `isSiteControlCenterOpen` and `siteControlCenterPlace`, and their uses in `PageHeaderView`, `URLFieldView`, `PageToolbar` and the window controller, which build the content, keep the sidebar's button shown while the popover is open, make the button ignore the click that closed it, close it when its pane loses the focus or its Peek goes, and keep a revealed sidebar revealed.
- **The refactor.** The flag becomes what the site-controls button shows: `siteControlsPopover`, nil or a case of an enum (`.controlCenter`, or `.protectedMedia` with the tab and the service it's for), with `siteControlsPopoverPlace` for the button it hangs from. Each anchor's `wants` holds while a popover is set for its place, and its content is built from the case, in one function both anchors call. Every rule above reads the new state, so the balloon gets them with no code of its own: where it hangs (the toolbar's, the Peek's, the pane's or the sidebar URL field's button), the sidebar's button staying shown, and closing when the button goes.
- **One at a time.** There is one state, so the two can't show together. `PopoverAnchorView` learns to replace its popover when the content it's asked for changes while one shows, which today it never has to.
- **The button's click.** The button ignores clicks only while the Site Control Center is open, as now: that is what makes a second click close it. While the balloon is open, a click on the button closes the balloon, as any click outside it does, and opens the Site Control Center.
- **The refactor changes no behaviour** and lands as the first commit of phase 1, covered by the Site Control Center's existing unit and runtime tests before the balloon is built on it.
- **No anchor, the corner notice.** When no site-controls button can show (toolbar and sidebar hidden, a full-screen page, a pane header too narrow to keep the button), the model shows a `Notice` instead. `Notice` gains an optional action button (a title and a closure) beside its optional share button; the notice keeps its 5 seconds.
- **Closing** follows `protected-media`, "Closing the balloon". The popover closes on a click outside and on Esc; the shared state closes it on the rest, with the two the balloon adds: another tab becoming active, and the tab leaving the page's site, unless the service itself took it to another of its own.
- **It takes the keyboard,** as the Site Control Center does, so Esc closes it. Its content has it, not its first button, so no focus ring shows until Tab is pressed; the Site Control Center is the same. AppKit's Tab stays at a popover's first control, so the content moves it through them (`tabsThroughPopover(_:)`). It shows on a service's landing page or when playback is tried, seldom while the user is typing. "Open in Safari" isn't the default button, so a stray Return doesn't press it.
  - **Giving it back.** The balloon opens as another site's page starts to load, and Chromium replaces the page's view meanwhile. `NSPopover` gives the keyboard back to the old view, now hidden, so as the popover starts to close the window gives it to the page that shows.
- **Layout and observation** follow `native/CLAUDE.md`: an `expectSoundLayout(of:sizes:)` test and an observation test for the balloon's view and for the Site Control Center's new section.

**Alternative:** a second `PopoverAnchorView` over each button, with its own flag. It would repeat every rule the Site Control Center's popover already follows, and leave "only one shows" to be enforced by hand.

### D5. Open in Safari through `NSWorkspace`

`NSWorkspace.open(_:withApplicationAt:configuration:)` with Safari found by its bundle ID, `com.apple.Safari`, and the tab's current `http` or `https` URL. The opener is a protocol the window controller holds, so unit tests check the URL and the application without launching Safari.

**A private Safari window isn't possible.** Safari has no URL scheme, launch argument or AppleScript command for one. The only route is scripting its menus through System Events, which needs Accessibility and Automation permission and breaks with the menu's language. So an incognito window opens Safari as any other does, and the copy-link button is there for a user who would rather paste the address into a private window themselves.

### D6. The setting is a `ClairUI` preference

A `UserDefaults`-backed preference (`ProtectedMediaPreference`, like `PinsPreferences`) holds the sites whose message is off. It's one setting for the app, the same in every profile and window, as `add-content-blocking`'s excluded sites are.

- **The site key** is the registrable domain. A listed entry carries its own (D2). For any other page the engine gives it (D7): `ClairUI` has no public-suffix list and shouldn't grow one.
- **An incognito window** reads and writes the same preference. A site turned off there is kept, which records that the site was visited; it's the user's explicit act on a switch, and the alternative, a switch that forgets, would be the only setting in Clair to behave so.

**Alternatives considered:**

- **A Chromium content setting.** It would be per profile and show in page info, but a new `ContentSettingsType` touches many Chromium files, where a hook should be one small patch.
- **A Local State preference in the overlay.** It would put phase 1 behind an engine build for no gain.

### D7. The hook reports a request; `ClairUI` decides

- **The patch** (`engine/patches/clair/protected-media-request.patch`) follows Helium's: where the renderer looks up a key system, every request, with the key system's name, goes to the browser over a method added to `media.mojom.KeySystemSupport`, and on to Clair's overlay code. The lookup's answer is untouched (`chromium-engine`, "The protected media hook"). The hook points, in Chromium 159.0.8154.112:
  - `media::KeySystemsImpl::UpdateIfNeeded` (`media/base/key_systems_impl.cc`), the one lookup every request makes, before anything is decided. `navigator.mediaCapabilities.decodingInfo`, which Shaka Player 4 uses in place of `requestMediaKeySystemAccess`, reaches it too: with a key system configuration, `MediaCapabilities::GetEmeSupport` calls `WebEncryptedMediaClientImpl::RequestMediaKeySystemAccess`, as `requestMediaKeySystemAccess` does, and that calls `UpdateIfNeeded`.
  - `media::KeySystemSupportRegistration` (`media/base/key_systems_support_registration.h`), which `KeySystemsImpl` holds, and its implementation in `content/public/renderer/key_system_support.cc`, which now keeps the connection to the browser that Chromium drops once it has set its observer.
  - `content::KeySystemSupportImpl` (`content/browser/media/key_system_support_impl.{h,cc}`), one for each document, which knows its frame.
  - `ContentBrowserClient::OnKeySystemRequested`, a method the patch adds, which `ChromeContentBrowserClient` answers with a call to `clair::KeySystemRequested` in the overlay.
- **The overlay** goes on for Widevine alone. It checks that the frame, or the page's outermost main frame, has transient user activation (`RenderFrameHost::HasTransientUserActivation`), which Chromium keeps for 5 seconds after a click or key press (`blink::kActivationLifespan`), and tells the `ClairSpacesObserver`s that the tab asked. A request without activation is dropped there. A click activates its own frame and those above it, so the main frame's covers a player in a frame beside the button.
- **The contract** gains `-tabDidRequestProtectedMedia:` on the observer, and `-siteForURL:` on the host: the URL's registrable domain from `registry_controlled_domains`, or its host. It also gains `-[ClairTab isPlayingMedia]`, as `mediaPlayback` misses silent playback (see Open Questions).
- **The rule's second half is in `ClairUI`:** on the call, `ProtectedMediaModel` waits 5 seconds and shows the message if the tab's `isPlayingMedia` stayed off throughout, the page matches no entry, the site's setting is on and the message hasn't shown for the page. A navigation to another site cancels the wait. A tab that isn't active then shows the message once it is. Keeping the wait in Swift makes it a unit test with a fake clock, and lets the time be tuned without an engine build.

**Alternatives considered:**

- **An injected script** that wraps the EME calls. It needs no patch, but it's what `CLAUDE.md` rules out: working around Chromium to avoid one. It also can't see a player in a cross-site frame without more plumbing, and a page can tell it's there.
- **Any request shows the message,** as Helium prompts. CNN and SoundCloud would show it on every visit.
- **Waiting for an `encrypted` or `waitingforkey` event.** No page fired `encrypted`, and Netflix fires neither.
- **Blink's use counter for EME** (`WebFeature::kEncryptedMediaSecureOrigin`), observed in the browser with no patch. It counts once per page, so a second attempt in a single-page app is invisible, and it doesn't say which key system was asked for.

### D8. The Site Control Center's section

`SiteControlCenterView` gains, between the grid and the divider above the footer, a heading label "Settings" styled as "Extensions" is, and a row of a label and an `NSSwitch`. `SiteControlCenterLogic` gains the pure rule for whether the row shows. The section's views are hidden together when no row shows, so the popover's height is what it is today on an ordinary page. A page of a site turned off shows the row even where it isn't a listed page, as `accounts.spotify.com`; turned on again there, the row stays until the page is another host's, so it doesn't vanish under the click.

`add-content-blocking` adds its "Block Ads & Trackers" row in the same place. The two don't depend on each other. Whichever lands second puts its row with the other's: both are settings for the page's site, so the natural result is one "Settings" section with both rows, and that change's spec delta would then say "in the Settings section" where it says "below the grid".

### D9. Tests

- **Unit, `ClairUI`:** `ProtectedMediaSitesTests` (every entry, and each matching scenario); `ProtectedMediaLogicTests` (arrival, background tabs, coming back, the setting, the 5-second wait with a fake clock, media starting during it); view tests for the balloon and the Site Control Center's section with a fake host and a fake opener; the notice's action button; the shared popover's closing (the model learns as it starts to leave, and with Reduce Motion it shows and goes at once); the popover button.
- **Runtime:** `ProtectedMediaTests`, with a page in `tests/runtime/pages/` that asks for `com.widevine.alpha` when a button is clicked, and one that asks as it loads. Phase 1 covers arrival, closing, Copy Link, the switch and the corner notice, with `localhost` added through `CLAIR_TEST_PROTECTED_MEDIA_SITES`. Phase 2 adds the click, the load-time request, and a page that plays a silent video after asking. Open in Safari isn't driven in the runtime suite, which would launch Safari on the test machine: the unit test covers what is opened, and it's tried once by hand.

### D10. The site-controls popover moves with the system's animation, as Arc's does

The shared popover (D4), so both the Site Control Center and the balloon, opens and closes with `NSPopover`'s own animation. Measured on macOS 27.3 from the window server: it grows from nothing at the arrow's tip while it fades in, whole after about 0.22 s, passes its size by 1.5% and settles by 0.5 s; closing, it shrinks back to nothing and fades over about 0.3 s.

- **Tried and dropped:** the plus menu's motion (0.05 s, from 0.96 of the size), driven by hand on the popover's window. The author tried it and found it further from Arc's than the system's. The plus menu's popover is a different one in Arc, and its Site Control Center is a system popover.
- **The model learns as the popover starts to close** (`popoverShouldClose`), not a third of a second later, so the button takes a click meanwhile. The downloads list keeps learning at the end: its button toggles, and the press that closes the list would open it again.
- **Reduce Motion:** the popover shows and goes at once (`animates` off), the downloads list too, as they share the presenter.

### D11. A raised button for popovers

`PopoverButton` is the button of the four at the top of Arc's Site Control Center: a face with a light gradient, a highlight along its top edge and a hairline, a symbol or a title in its middle. Under the pointer it lightens and grows by 2% over 0.1 s, a wide one's edges by as many points as a tile's; with Reduce Motion it only lightens. A press changes nothing, as in Arc. It's built on `IconButton`, which gives it the tooltip, the keyboard and VoiceOver.

With a symbol it's a 48 × 32 pt tile, four of which fill the Site Control Center's width, for that use later. The balloon has one with a title, which fills its row, and a tile for the copy-link button.

## Risks / Trade-offs

- **[The list goes stale, or lists a service that starts working]** → Entries are one line each with no engine build, and the user can turn the message off for a site.
- **[Most services weren't seen failing in Clair]** → Netflix, Disney+ and Spotify were. For the rest, D2 says which hosts were checked without an account, and an entry that turns out wrong is one line.
- **[A false message: a page asks after a click and then waits for another click to play]** → Shown once per page, and the switch turns it off for the site. The 5 seconds and the activation rule are in `ClairUI` and the overlay, each tunable alone.
- **[A missed message: a silent video elsewhere on the page, as a preview that loops, counts as playing]** → Accepted: the spec asks for a tab that plays nothing, and the other way round every page that plays muted after a click would get a false message.
- **[The balloon on every visit annoys a user who knows]** → The switch, one click away in the Site Control Center, on the button the balloon hangs from.
- **[A Chromium update moves the hook]** → One small patch; the engine update pull request's patch check names it if it stops applying.
- **[Safari is missing or isn't the user's choice]** → Safari ships with macOS and can't be removed on the versions Clair supports. Offering the default browser instead would often offer another Chromium without Widevine's licence.
- **[The message arrives while the user is typing, and takes the keyboard]** → Accepted: it shows on arrival or when playback is tried, not during sign-in, since it doesn't repeat within a service. "Open in Safari" isn't the default button, and Esc or a click returns the keyboard to the page (D4).

## Migration Plan

Nothing to migrate: no stored data changes meaning. Rolling back phase 2 means reverting its patch and contract additions, which needs an engine build; phase 1 reverts on its own.

## Open Questions

None left.

- **Whether `mediaPlayback` reports muted playback: it doesn't.** It's the page's media session, and Chromium's `MediaSessionController` asks for one only for a player with sound: `WebMediaPlayerImpl::HasUnmutedAudio` says no for a video with no sound track and for one muted since it began. So "playing" is read from the tab's new `isPlayingMedia`, which the overlay takes from the players (`WebContents::GetCurrentlyPlayingVideoCount`), the media session and the tab's sound. It's a property and not a call of its own, as the contract gives a tab's state in its snapshots.
- **The exact hook points** are in D7.
