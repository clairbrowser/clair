# Design

## Context

See proposal.md for why, `specs/content-blocking/spec.md` for the behavior, and `arc-reference/` and `dia-reference/` for what the interface copies.

**The engine builds Rust already.** `engine/flags.macos.gn` sets `enable_rust=true`, and `engine/downloads-arm64.ini` fetches a pinned nightly toolchain that `build.sh` unpacks into `third_party/rust-toolchain`. The entries of that file are engine inputs: each names a URL, a checksum and where to unpack.

**What adblock-rust needs.** `adblock` 0.13.7 (MPL-2.0) depends on `percent-encoding`, `regex`, `bitflags`, `itertools`, `idna`, `serde`, `serde_json`, `seahash`, `rustc-hash`, `memchr`, `base64`, `arrayvec`, `thiserror` and `flatbuffers`, plus `addr` for its `embedded-domain-resolver` feature and `cssparser`, `selectors` and `precomputed-hash` for `css-validation`. Chromium 159's `third_party/rust` has `regex`, `bitflags`, `itertools`, `serde`, `serde_json`, `memchr`, `base64` and `thiserror`, and lacks `percent-encoding`, `idna`, `seahash`, `rustc-hash`, `arrayvec`, `flatbuffers`, `addr`, `cssparser`, `selectors` and `precomputed-hash`. Whether the versions the tree has satisfy `adblock`'s requirements (`base64` 0.23, `itertools` 0.14, `thiserror` 1.0) isn't known yet: phase 1 finds out.

**What Brave does.** Brave builds the same crate into Chromium behind a `cxx` bridge, checks requests in the browser process from a proxying `URLLoaderFactory`, and applies cosmetic filters from a renderer-side agent that asks the browser for a frame's selectors. This design follows that shape with far less around it: no component updater, no per-site shields levels, no custom lists.

**Clair's rules for the engine.** New code goes in `engine/overlay/`; a patch to a Chromium file is a hook that calls the overlay and decides nothing (`chromium-engine`, "What Clair's Chromium hooks may do"). Preferences for the whole app are in Local State, registered through `clair::RegisterLocalStatePrefs`. `ClairUI` reaches the engine only through `native/ClairHost.h`, where state crosses as immutable snapshots and changes are pushed, coalesced. Chromium is never fetched on the development machine; only `engine.yml` builds it, and a change to any engine input needs a new engine.

**The interface.** The Settings window is SwiftUI: a `SettingsPage` enum and one view per page (`native/ClairUI/SettingsWindow.swift`). Onboarding is SwiftUI, driven by `OnboardingModel`. The Site Control Center is AppKit, in the browser window, so ADR 005's layout and observation rules apply to it. Dialogs are `ClairDialog`.

**How this is built.** An orchestrating agent runs the phases of `tasks.md` in order. For each it starts one subagent that implements the phase and opens a pull request, then waits for the checks and CodeRabbit's review itself, starts another subagent for fixes if needed, and merges. So each phase must stand alone: mergeable, releasable, and described well enough here that its subagent needs no other context.

## Goals / Non-Goals

**Goals:**
- Seven phases, each one pull request that can merge and ship on its own.
- All engine work in the first three phases, with the whole `ClairHost.h` contract landed by phase 2, so phases 4 to 6 change no engine input and build in minutes.
- No release that blocks without a switch to turn blocking off.
- One rule for the switches, in one pure function, with no stored category state.
- No request a page makes waits on a list.

**Non-Goals:**
- Parity with Brave Shields or uBlock Origin beyond what the lists and the crate give: no procedural cosmetic filters the crate doesn't return, no element picker, no logger.
- Reusing Chromium's `subresource_filter` or `declarativeNetRequest` for the lists (see D2's alternatives).
- Applying a change to pages already open.
- Sharing list files with an installed uBlock Origin.

## Decisions

### D1. Seven phases, engine first

| # | Phase | Changes the engine key | User-facing |
|---|---|---|---|
| 1 | adblock-rust builds into the engine, with its bridge and unit tests. Nothing calls it. | yes | no |
| 2 | The blocking core: catalog, list store, updater, preferences, excluded sites, request blocking, and the whole contract. Nothing is on. | yes | no |
| 3 | Cosmetic filtering, scriptlets and redirects. Still nothing on. | yes | no |
| 4 | Settings › Privacy and the lists dialog. The defaults turn on. | no | yes |
| 5 | The Site Control Center's switch. | no | yes |
| 6 | Onboarding's privacy screen. | no | yes |
| 7 | Translations, then the docs-only pull request that syncs the specs and deletes the change. | no | no |

Phase 1 is alone because it carries the only unknown that could change the plan, the crates. If it fails, nothing else has been built on it.

Cosmetic filtering (3) comes before any interface (4) so that "Block cookie banners", whose lists are mostly element-hiding rules, works the day its switch appears.

*Alternative:* interface first, against a stub host. It would show progress sooner, but the switches would do nothing in a release, and the contract would be designed before the engine that implements it.

### D2. adblock-rust in the engine, behind one `cxx` bridge

The crate is built into Chromium and wrapped by a small Rust crate of Clair's, `clair_adblock`, in `engine/overlay/components/clair_content_blocking/rust/`, with a `cxx` bridge that exposes only what the overlay calls: build an engine from list texts, serialize and deserialize it, check a request, get a URL's cosmetic resources, get the selectors for a batch of classes and IDs, and load resources. No `adblock` type crosses the bridge.

Features: `full-regex-handling` on. `embedded-domain-resolver` off, with the crate's domain resolver set to a callback into Chromium's `registry_controlled_domains`, which drops `addr` and its public suffix list and makes the engine agree with Chromium about what a site is. `css-validation` off, which drops `cssparser`, `selectors` and `precomputed-hash` (see D9 for how a bad selector is contained). `single-thread` as the crate's default: the engine lives on one sequence (D5).

*Alternatives.*
- **A Rust library linked into `ClairUI`,** called by Chromium for each request. The engine key would stay put and the crates would come from Cargo, but every request check would cross the contract, which is main-thread Objective-C, and the renderer's cosmetic filter would have nowhere to live. `CLAUDE.md` also rules it out: it contorts `ClairUI` to avoid engine work.
- **Chromium's `subresource_filter`.** It's in the tree and fast, but it takes only a subset of network rules, has no cosmetic filtering or scriptlets, and would need a converter Clair would own.
- **A bundled uBlock Origin.** No engine work at all, but it's an extension the user can see and remove, its Manifest V2 build is on borrowed time in Chromium, and native switches would have to drive it through messages.

### D3. The crates arrive as pinned downloads, their build files in the overlay

Each crate the tree lacks is an entry in `engine/downloads-arm64.ini`: its `.crate` archive from `static.crates.io`, its SHA-256, unpacked where Chromium's own vendored crates live (`third_party/rust/chromium_crates_io/vendor/<name>-v<epoch>/`). The `BUILD.gn` and `README.chromium` that Chromium's `gnrt` would generate for each go in `engine/overlay/third_party/rust/<name>/v<epoch>/`, written by hand from the tree's existing ones, so `chrome://credits` lists them. The set is `adblock`, `percent-encoding`, `idna`, `seahash`, `rustc-hash`, `arrayvec` and `flatbuffers`, plus whatever those need that the tree lacks (`idna` wants `idna_adapter`; `flatbuffers` has a build script that probes `rustc`).

Phase 1's first task settles three things and records them here before anything else is written:
1. Whether `retrieve_and_unpack_resource.py` unpacks a `.crate` (a gzipped tar) as it is.
2. For each crate the tree has, whether its version satisfies `adblock`. Where it doesn't, a second epoch of that crate is downloaded beside the tree's, which `gnrt`'s layout allows.
3. How each build script is replaced, since GN doesn't run Cargo: the `cfg`s it would set go in the crate's `BUILD.gn`.

*Alternatives.* Committing the crates' sources to `engine/overlay/` works offline and needs no download entry, but puts tens of thousands of lines of other projects' code in the repository and every update in a diff. Running `cargo vendor` in `build.sh` needs the network mid-build and pins nothing the engine key can see.

**Resolved in phase 1:** _(task 1.1 writes its findings here)_

### D4. Lists: a catalog in the engine, files in the data folder

The catalog is a table in the overlay: for each list an ID that never changes, the publisher's name, a section (ads, trackers, cookie banners, regional), a home page, one or more download URLs, and whether it's a default. A list with several files, as uBlock's ad list is, is one catalog entry. Arc has shut down, so its dialog can no longer be probed: phase 2's first task takes the regional rows from what `arc-reference/README.md` already holds, the regional lists of Arc's bundled catalog, and the catalog is written from that record and the publishers' own addresses, never Arc's mirror. Which regional rows the dialog itself showed, and in what order, can no longer be checked, so where that record leaves a doubt, Dia's ad-block lists are the reference during implementation.

Downloaded files live in `<data folder>/Content Blocking/lists/<id>/`, each with a small metadata file: the URL, the validator (`ETag`, else `Last-Modified`), when it was fetched, and when it expires. The folder is beside the profile folders, as Local State is, so no profile owns it.

EasyList's and EasyPrivacy's shipped copies are in the app bundle, `Clair.app/Contents/Resources/ContentBlocking/`, put there by the app's packaging from `native/ContentBlocking/`. They are app inputs, not engine inputs, so refreshing them needs no engine build. `scripts/update-bundled-lists.sh` downloads them and uBlock Origin's resources (D9) at pinned URLs and rewrites the folder; it's run by hand before a release when the copies are old. The engine reads the bundle's copy when the data folder has none or an older one, comparing the lists' `! Version:` or `! Last modified:` lines.

### D5. One engine, built off the main thread, cached on disk

`ContentBlockingService`, one per browser process, owns the state. The `adblock` engine itself lives behind a `base::SequenceBound` on a `MayBlock`, `USER_VISIBLE` sequence: building it from the texts of the lists that are on takes hundreds of milliseconds, and nothing on the UI or IO thread may wait for that.

- **At launch** the service reads a serialized engine from `<data folder>/Content Blocking/engine.dat`, tagged with the IDs and file validators it was built from. If the tag matches what is on, it's loaded as it is; otherwise the engine is rebuilt from the list texts and the cache rewritten.
- **A change** (a list turned on or off, a list file updated) rebuilds the engine on the same sequence and swaps it in whole. Changes that arrive during a rebuild coalesce into one more.
- **Until an engine is ready**, a check answers "allow" (`content-blocking`, "Blocking never holds a page back").
- **Excluded sites** aren't in the engine: the service keeps them as a set on the UI thread and the request filter asks it first, so excluding a site needs no rebuild.

One engine for all the lists, not one per category: the lists' exception rules are written to work across lists, and uBlock - Unbreak exists only to add exceptions to the others.

### D6. Requests are filtered by a proxying `URLLoaderFactory`

A hook in `ChromeContentBrowserClient::WillCreateURLLoaderFactory` hands the factory being made to the overlay, which wraps it when the factory is for a frame's or a worker's subresources and content blocking has at least one list on. The proxy sends each `http` or `https` request's URL, its initiator's site, the top frame's site and its resource type to the engine's sequence, and on the answer either forwards the request or completes it with `net::ERR_BLOCKED_BY_CLIENT`. WebSockets go through the matching hook, `ChromeContentBrowserClient::CreateWebSocket`.

Left alone, as the spec requires: main-frame navigations (the proxy isn't installed for the navigation factory), requests whose initiator is an extension, and anything the browser itself asks for.

The first-party test uses the top frame's site, and a request from a page on an excluded site passes before the engine is asked.

Phase 2's first engine task reads both functions and their callers in Chromium's source at the pinned version and records here the exact hook points, the factory types wrapped, and how the top frame's site is found for a worker.

*Alternative:* a `URLLoaderThrottle`. It's less code, but subresource throttles run in the renderer, where the engine isn't, so each would need a synchronous call to the browser.

Phase 2 blocks and allows. The crate's other answers for a request, a redirect to a local resource and a rewritten URL, are applied in phase 3, when the resources they need are loaded.

**Resolved in phase 2:** _(task 2.4 writes its findings here)_

### D7. Preferences: which lists are on, in Local State

Three Local State preferences, registered through `clair::RegisterLocalStatePrefs`:

- `clair.content_blocking.enabled_lists`: a list of catalog IDs. An ID the catalog no longer has is dropped on read.
- `clair.content_blocking.lists_chosen`: a boolean, false by default, true from the first write to `enabled_lists`.
- `clair.content_blocking.excluded_sites`: a list of registrable domains.

No category is stored: a category is on when one of its lists is (D8).

**The defaults are `ClairUI`'s, applied once.** The engine registers `enabled_lists` empty, so an engine with no `ClairUI` that knows content blocking blocks nothing: that is the state of phases 2 and 3. From phase 4, `ClairUI` asks at start-up whether lists were ever chosen, and if not, turns on the catalog's default lists. The host leaves `lists_chosen` false for that one write, which is flagged as the defaults, so "never chosen" stays true until the user changes something, and a later Clair that adds a default list could turn it on for people who never chose. Onboarding's privacy screen then shows those defaults on, because they already are.

**The engine blocks only once `ClairUI` says it has the switches.** The service applies no list, whatever the preferences hold, until `ClairUI` calls `-startContentBlocking` on the host, which it does at start-up from phase 4, after the defaults step. A `ClairUI` without the Privacy page never calls it: that is every build of phases 2 and 3, and any build after phase 4 is reverted. Without this, a revert of phase 4 would leave the defaults it wrote in Local State blocking with no switch to turn them off. The test switch of D13 that sets the enabled lists also starts blocking, so phases 2 and 3 can be tested.

*Alternative:* defaults in the engine. It reads more naturally, but phases 2 and 3 would ship blocking with no switch, or would need a build flag whose flip is one more engine build.

### D8. The switch rule is one pure function in `ClairUI`

`ContentBlockingLogic` (Swift, no AppKit) takes the catalog and the set of IDs that are on and returns the next set for each action:

| Action | Next set |
|---|---|
| Check a list | the set plus that list |
| Uncheck a list | the set minus that list |
| Turn trackers or cookie banners on | the set plus every list of the section |
| Turn trackers or cookie banners off | the set minus every list of the section |
| Turn ads on | the set plus every Ad Blockers list |
| Turn ads off | the set minus every Ad Blockers list and every regional list |

and whether each category is on: ads when the set meets Ad Blockers or Regional Ad Blockers, the others when it meets their section. The Settings page, the lists dialog and onboarding all send their actions through it and all draw from one `@Observable` model, `ContentBlockingModel`, that the host's observer callback refreshes, which is how the switch behind the dialog follows a checkbox.

Nothing is remembered: turning ads off and on gives the three Ad Blockers lists whatever was on before, and regional lists come back only by hand.

### D9. Cosmetic filtering, scriptlets and redirects

**The renderer.** A hook in `ChromeContentRendererClient::RenderFrameCreated` gives each frame a `RenderFrameObserver` from the overlay. When a document commits on an `http` or `https` URL, it asks the browser, over a Mojo interface the overlay adds to the frame's binders, for the document's cosmetic resources: the selectors to hide, the exceptions, the scriptlet to inject, and whether generic hiding is off for it. The browser answers from the engine's sequence, or with nothing when the top frame's site is excluded or no list is on.

- **Hiding** is a user-level stylesheet added to the document, one rule per selector, `display: none !important`. One rule each means a selector the parser rejects loses only itself, which is what `css-validation` would have guaranteed at the cost of three more crates.
- **Generic selectors.** The observer collects the classes and IDs the document uses, at load and through a mutation observer, sends the new ones in batches, and adds the selectors that come back. Batches are capped and spaced so a page that churns its DOM can't flood the browser.
- **A document keeps the state it committed with.** The service counts its changes: each list turned on or off, each engine swapped in, each site excluded or not. The answer at commit carries that count, the observer sends it back with every batch, and a batch with an older count is answered with nothing, after which the observer stops asking. So a document committed with blocking off, or before a list was turned on, gets no selector it didn't have at commit, and what it already hides stays hidden, until it's reloaded (`content-blocking`, "A change applies to pages loaded afterwards").
- **Scriptlets** run in the main world at document start, before the page's scripts.

**Resources.** Scriptlets and redirect resources are uBlock Origin's (GPL-3.0), shipped in the app bundle beside the lists (D4) and refreshed by the same script. The engine loads them once at start-up. With them loaded, the request filter of D6 also applies the crate's redirect answers, by answering the request from the resource in place of the network, and its rewritten URLs.

Phase 3's first task reads how the crate's current release wants resources given to it and how Brave's renderer agent injects in the main world, and records the hook points and the Mojo interface here.

**Resolved in phase 3:** _(task 3.1 writes its findings here)_

### D10. The updater

A timer on the service, first firing 60 seconds after launch and hourly after, finds the files of the lists that are on whose expiry has passed and fetches them one at a time. A list turned on with no file is fetched at once, outside the timer.

- **Expiry** is the file's `! Expires:` line, clamped to between 1 and 14 days, and 4 days when the line is absent.
- **A fetch** is a `SimpleURLLoader` on the system network context, not a profile's: `credentials_mode` omit, no referrer, `If-None-Match` or `If-Modified-Since` from the stored validator, HTTPS only including across redirects, a 50 MB cap and a 60 second timeout. A `304` resets the expiry. A `200` whose body doesn't look like a filter list (no rule or comment line in its first lines) is discarded as a failure.
- **A failure** keeps the file Clair has and retries at the next hourly tick, backing off to once a day after three in a row.
- **Tests.** `--clair-content-blocking-list-server=<origin>` rewrites every catalog URL to that origin, keeping host and path as the path, and allows plain HTTP to `localhost`. `--clair-content-blocking-no-list-updates` stops every fetch. Every test launcher passes the second unless it passes the first: `Harness.swift`, `tests/probe/launch-clair.sh`, `scripts/run-local.sh` and `scripts/engine/smoke-test.sh`.

### D11. The contract

`native/ClairHost.h` gains, in phase 2 and all at once, so phases 4 to 6 need no engine:

- **`ClairBlockList`**, a snapshot: `listID`, `name`, `section` (a `ClairBlockListSection` enum: ads, trackers, cookie banners, regional), `homePage`, `isDefault`.
- On the host: `blockLists` (the catalog, in order); `enabledBlockListIDs`; `-setEnabledBlockListIDs:asDefaults:`; `blockListsWereChosen`.
- On the host: `-startContentBlocking`, which `ClairUI` calls once at start-up when it has the Privacy page (D7).
- On the host: `-isContentBlockingExcludedForURL:` and `-setContentBlockingExcluded:forURL:`, which take a page's URL and work on its registrable domain, or its host when it has none (`localhost`, an IP address), so `ClairUI` never computes one; they answer no and do nothing for a URL that isn't `http` or `https`.
- On `ClairSpacesObserver`, or a new `ClairContentBlockingObserver` if phase 2 finds the first a poor fit: `contentBlockingDidChange`, pushed coalesced when the enabled set or the excluded sites change.

Reloading the tab after the Site Control Center's switch uses the reload `ClairBrowser` already has.

### D12. The interface

- **Settings › Privacy** (`PrivacySettingsView`, SwiftUI): a `Section` headed "Content blocking" with three rows, each a `ContentBlockingRow` of a coloured rounded-square icon, the label, the info icon where it has one, and a `Toggle`; below the card, a trailing "Customize…". Icons are SF Symbols on Dia's colours: a raised hand on red, sunglasses on yellow, and for cookie banners whatever symbol macOS 15.6 has nearest a cookie on orange, chosen in phase 4. The info icon is an `info.circle` image with `.help(…)` and the same accessibility label. The page's toolbar symbol is `shield.lefthalf.filled`.
- **The lists dialog** is a `ClairDialog` with a SwiftUI content view: a `ScrollView` of four headed groups of `Toggle`s in the checkbox style, each row's info button at its trailing edge. It takes a flag that hides the info buttons, which onboarding sets. Its height is fixed, as Arc's, so the regional section scrolls.
- **Onboarding** gains a case in `OnboardingModel`'s screens between the import and the location bar. The screen reuses `ContentBlockingRow` and the dialog.
- **The Site Control Center** gains a row view between the grid and the footer: an `NSTextField.label` and an `NSSwitch` in an `NSStackView`, laid out and observed by ADR 005's rules, so it needs `expectSoundLayout(of:sizes:)` and an observation test. The row's state reads `ContentBlockingModel` and the active tab's URL in `layout()`.

Every string is a catalog lookup with a translator's comment. List names come from the host and are shown with `Text(verbatim:)`.

### D13. Tests

- **Rust:** `clair_adblock`'s own tests, built and run as a Chromium `rust_unit_tests_group` target by the engine build: a rule blocks, an exception allows, a serialized engine reloads, a cosmetic rule returns its selector.
- **Engine, C++:** unit tests in the overlay for the list store (expiry parsing, clamping, validator round trip, bundle-versus-download choice), the updater against a `net::EmbeddedTestServer`, and the preference handling. They run where the engine's other overlay tests run; if the engine build runs none today, phase 2 adds the smallest target that does and says so in `docs/building.md`.
- **`ClairUI`:** `ContentBlockingLogicTests` covers every row of D8's table and every scenario of "A category is on while one of its lists is" and "Switching a category". View tests for the Privacy page, the dialog, the onboarding screen and the Site Control Center row use a fake host.
- **Runtime:** `ContentBlockingTests` launches with a list server from `tests/probe/server.py` or a small one of its own, serving a one-rule list per category and pages that load a marker script and show a marker element. It checks blocking on and off, an excluded site, a list turned on being downloaded, the conditional request on a second check, incognito, and that a launch without the server makes no list request. Phases 2 and 3 drive it through DevTools and a test-only way to set the enabled lists (the host's setter, reached by a launch switch), since no interface exists yet; phases 4 to 6 add the interface's own tests.

## Risks / Trade-offs

- **[The crates don't build under GN as hoped]** → Phase 1 is only that, and its first task is the investigation. Its fallback, recorded if taken, is committing the crates to the overlay (D3's first alternative).
- **[A Chromium update moves a hook]** → Three small hunks, each a call into the overlay. The engine update pull request's patch check names any that stop applying.
- **[A list breaks a site]** → The Site Control Center's switch, and cookie banners off by default with a warning on the switch.
- **[Rebuilding the engine is slow with many regional lists on]** → It's off the main thread and requests pass meanwhile; the serialized cache makes launches fast. Phase 2 measures a build of the defaults and of everything on, and records both in `docs/content-blocking.md`.
- **[Memory]** → One engine in the browser process, tens of megabytes with the defaults. Measured with the above.
- **[List hosts see users' IP addresses]** → Accepted: it's what uBlock Origin does, and the request carries nothing else (`content-blocking`, "What a list download sends").
- **[A publisher's host is down or moves]** → The copy Clair has keeps working; the catalog's URLs are engine inputs, so a moved list needs an engine build.
- **[Blocking and an installed uBlock Origin both run]** → Out of scope by decision. They don't conflict: a request either blocks is blocked.
- **[Hosted test runners reaching list hosts]** → Every launcher turns list updates off (D10).
- **[Phases 2 and 3 land code no user can reach]** → Their runtime tests exercise it through the test switch, so it doesn't rot before phase 4.

## Migration Plan

Nothing to migrate: no stored data changes meaning. An existing user gets the defaults at the first launch of the release with phase 4. Rolling a phase back is reverting its pull request; reverting an engine phase returns to an engine key that is already published. Reverting phase 4 leaves `enabled_lists` as phase 4 wrote it, and blocking stops all the same, because the reverted `ClairUI` no longer calls `-startContentBlocking` (D7); the stored lists apply again when the page returns. Phase 4's runtime tests include that case: a data folder with the defaults written, launched without the call, blocks nothing. `<data folder>/Content Blocking/` left by a reverted build is ignored by older builds.

## Open Questions

- The SF Symbol for the cookie banners row, chosen in phase 4 from what macOS 15.6 has.
- Whether the bundled lists should be refreshed by a scheduled workflow rather than by hand. Not needed to ship.
