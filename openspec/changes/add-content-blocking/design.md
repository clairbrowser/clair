# Design

## Context

See proposal.md for why, `specs/content-blocking/spec.md` for the behavior, and `arc-reference/` and `dia-reference/` for what the interface copies.

This plan was checked against the code, the crates, Chromium 159.0.8154.112's source, every list in the catalog and `brave-core`'s source (`feff515`) on 2026-12-28 and 29. Where a decision says "checked", that is what was read or run then; the first task of each group that touches Chromium reads the hook points again, since an engine update can move them.

**The engine builds Rust already.** `engine/flags.macos.gn` sets `enable_rust=true`, and `engine/downloads-arm64.ini` fetches a pinned nightly toolchain that `build.sh` unpacks into `third_party/rust-toolchain`. The entries of that file are engine inputs: each names a URL, a checksum and where to unpack.

**What Brave does.** Brave builds the same crate into Chromium behind a `cxx` bridge, checks requests in the browser process from a proxying `URLLoaderFactory`, and applies cosmetic filters from a renderer-side agent. This design follows that shape with far less around it: no component updater, no per-site shields levels, no custom lists.

**Clair's rules for the engine.** New code goes in `engine/overlay/`; a patch to a Chromium file is a hook that calls the overlay and decides nothing (`chromium-engine`, "What Clair's Chromium hooks may do"). Preferences for the whole app are in Local State, registered through `clair::RegisterLocalStatePrefs`. `ClairUI` reaches the engine only through `native/ClairHost.h`, where state crosses as immutable snapshots and changes are pushed, coalesced. Only `engine.yml` builds Chromium, and a change to any engine input needs a new engine. The runner's workspace has the patched source to read (`docs/building.md`, "Editing patches").

**Clair's rules for tests** (`docs/testing.md`, "The kinds of test"). The engine build runs no unit tests: it compiles `chrome` and `chromedriver` and smoke-tests the result. C++ in the overlay that includes no Chromium header is tested by a script test, which compiles it with the system's clang; overlay code that needs Chromium is tested by a runtime test, at night, on `main`. `ClairUI`'s tests run in the merge queue, not on a pull request's push.

**The interface.** The Settings window is SwiftUI: a `SettingsPage` enum and one view per page (`native/ClairUI/SettingsWindow.swift`). Onboarding is SwiftUI, driven by `OnboardingModel`. The Site Control Center is AppKit, in the browser window, so ADR 005's layout and observation rules apply to it; it has a "Settings" section for the page's site, whose rows are `SiteSettingRowView`s. Dialogs are `ClairDialog`.

## Goals / Non-Goals

**Goals:**
- Two pull requests, each of which can merge and ship on its own (D1).
- The whole `ClairHost.h` contract in the first, so the second changes no engine input and builds in minutes.
- No release that blocks without a switch to turn blocking off.
- One rule for the switches, in one pure function, with no stored category state.
- No request a page makes waits on a list.

**Non-Goals:**
- Parity with Brave Shields or uBlock Origin beyond what the lists and the crate give: no element picker, no logger.
- **Rules that rewrite a page's body:** `$replace` and HTML filtering (`##^`). adblock-rust supports neither, uBlock Origin can't do them in Chromium, and Brave has only the groundwork for `$replace`, switched off. `$permissions`, 11 rules in all the lists, is left out too.
- **The lists' own rules for taking parameters off addresses** (`$removeparam`, 278 in the default lists). adblock-rust rejects their exceptions (nine, `web.archive.org` and Agoda's booking pages among them), so applying the rest would strip parameters where the lists say not to. The crate's rewritten addresses are ignored, as Brave ignores its default lists'. Tracking parameters go by Brave's own list instead (D14).
- **Rules with an option adblock-rust doesn't know,** which it leaves out whole: `header`, `cname`, `popunder`, `strict1p`, `strict3p`, `ipaddress` and `ehide`, about 130 in the default lists.
- **Looking up a request's real host** (CNAME), to catch a tracker behind a site's own subdomain. Brave does, but in its Standard mode only for requests to another site, so there it doesn't catch that one either. It adds a DNS query to requests that aren't blocked, and mustn't run behind some proxies. A later change could add it.
- Reusing Chromium's `subresource_filter` or `declarativeNetRequest` for the lists (see D2's alternatives).
- Applying a change to pages already open.
- Sharing list files with an installed uBlock Origin.

## Decisions

### D1. Two pull requests, engine first

| # | Pull request | Task groups | Changes the engine key | User-facing |
|---|---|---|---|---|
| 1 | The engine: the crates, the blocking core, cosmetic filtering, and the whole contract. Nothing is on. | 1 to 3 | yes | no |
| 2 | The interface: Settings › Privacy and the lists dialog, the Site Control Center's switch, onboarding's screen. The defaults turn on. It syncs the specs and deletes the change. | 4 to 7 | no | yes |

The author chose two over `docs/CONTRIBUTING.md`'s usual one. The runtime suite runs only at night on `main`, so in a single pull request the blocking would meet it for the first time already on by default for everyone. With two, a night's run has tested the engine's blocking, through the test switch of D13, before anything turns it on. The second starts only after such a run has passed.

Within the first, the crates come first because they carry the build risk. They are added in Clair's layer (D3), so the runner updates its tree in place for them as for a patch.

The first went in as two, task group 1 and then groups 2 and 3, because CodeRabbit reviews no more than 100 files at a time and the crates' build files are over 50.

The author asked for the tracking parameters (D14) once the first had merged. They change the engine, so they came in a pull request of their own before the second.

*Alternatives.* Seven pull requests, the plan's first form, had smaller reviews but seven rounds of checks and three engine keys on `main`. Interface first, against a stub host, would show progress sooner, but its switches would do nothing in a release, and the contract would be designed before the engine that implements it.

### D2. adblock-rust in the engine, behind one `cxx` bridge

`adblock` **0.14.0** (22 December 2026, MPL-2.0) is built into Chromium and wrapped by a small Rust crate of Clair's, `clair_adblock`, in `engine/overlay/components/clair_content_blocking/rust/`. Its `cxx` bridge exposes only what the overlay calls: build an engine from list texts, each with its permission (D9); check a request; get the `$csp` directives for a page; get a URL's cosmetic resources; get the selectors for a batch of classes and IDs; and load resources. No `adblock` type crosses the bridge.

Features:

- **`full-regex-handling`** on.
- **`css-validation`** on. It does more than its name says: it's what reads `:has-text()`, `:upward()` and the other procedural operators. Without it the crate takes a whole procedural rule for one plain CSS selector, which the browser then rejects (checked both ways), so none of them would work. It also keeps a list from breaking out of a selector into CSS of its own. It brings `cssparser`, `selectors` and what they need (D3).
- **`embedded-domain-resolver`** off, with the crate's domain resolver set, once per process, to a callback into Chromium's `registry_controlled_domains` with private registries included. That drops `addr` and its public suffix list, and makes the engine agree with Chromium, and with `-siteForURL:`, about what a site is.
- **`single-thread`** off, so that an engine may be built on one thread and used on another, as both are (D5).

0.14.0 over 0.13.7, which this plan first named: nothing Clair uses was removed (tags, which it never needed, were), and its dependencies are the same. Two of its changes matter to the bridge:

- `Request::new` now fails when the source URL isn't empty and can't be parsed, as an opaque origin's `null` can't. The bridge passes an empty source for an opaque origin with no precursor, and the precursor's URL otherwise.
- A list's comment lines no longer count as parse errors, so that count is worth logging.

*Alternatives.*
- **A Rust library linked into `ClairUI`,** called by Chromium for each request. The engine key would stay put and the crates would come from Cargo, but every request check would cross the contract, which is main-thread Objective-C, and the renderer's cosmetic filter would have nowhere to live. `CLAUDE.md` also rules it out: it contorts `ClairUI` to avoid engine work.
- **Chromium's `subresource_filter`.** It's in the tree and fast, but it takes only a subset of network rules, has no cosmetic filtering or scriptlets, and would need a converter Clair would own.
- **A bundled uBlock Origin.** No engine work at all, but it's an extension the user can see and remove, its Manifest V2 build is on borrowed time in Chromium, and native switches would have to drive it through messages.

### D3. The crates arrive as pinned downloads, their build files in the overlay

Chromium's tree already has, at versions `adblock` 0.14.0 accepts, `base64` 0.23.1, `bitflags` 2.13.2, `itertools` 0.14.0, `memchr` 2.8.3, `regex` 1.13.1, `serde` 1.0.229 and `serde_json` 1.0.154, and much of what the rest need (`icu_normalizer`, `icu_properties`, `itoa`, `log`, `smallvec`, `siphasher`, `syn` 2, `utf8_iter`). These 25 are missing:

| Crate | Version | SHA-256 of its `.crate` |
|---|---|---|
| `adblock` | 0.14.0 | `1422320b57de88fa31bc1ffcecc2ef36cc10ed0b999d233ba9e300dd6ac32b47` |
| `arrayvec` | 0.7.9 | `47a64a0fd06e123e9e3cf3ad01432af17dcab8185e8023edcf184fe696f9675d` |
| `flatbuffers` | 25.12.19 | `35f6839d7b3b98adde531effaf34f0c2badc6f4735d26fe74709d8e513a96ef3` |
| `idna` | 1.1.0 | `3b0875f23caa03898994f6ddc501886a45c7d3d62d04d2d90788d47be1b1e4de` |
| `idna_adapter` | 1.2.2 | `cb68373c0d6620ef8105e855e7745e18b0d00d3bdb07fb532e434244cdb9a714` |
| `percent-encoding` | 2.3.2 | `9b4f627cb1b25917193a259e49bdad08f671f8d9708acfd5fe0a8c1455d87220` |
| `rustc-hash` | 2.1.5 | `2af34bff64b5830c0d8e220b4e63492bc310b6abc7a97cd7dd4e28899b98ffbf` |
| `seahash` | 4.1.0 | `1c107b6f4780854c8b126e228ea8869f4d7b71260f962fefb57b996b8959ba6b` |
| *For `css-validation`:* | | |
| `cssparser` | 0.35.0 | `4e901edd733a1472f944a45116df3f846f54d37e67e68640ac8bb69689aca2aa` |
| `cssparser-macros` | 0.6.1 | `13b588ba4ac1a99f7f2964d24b3d896ddc6bf847ee3855dbd4366f058cfcd331` |
| `derive_more` | 2.1.1 | `d751e9e49156b02b44f9c1815bcb94b984cdcc4396ecc32521c739452808b134` |
| `derive_more-impl` | 2.1.1 | `799a97264921d8623a957f6c3b9011f3b5492f557bbb7a5a19b7fa6d06ba8dcb` |
| `dtoa` | 1.0.11 | `4c3cf4824e2d5f025c7b531afcb2325364084a16806f6d47fbc1f5fbd9960590` |
| `dtoa-short` | 0.3.5 | `cd1511a7b6a56299bd043a9c167a6d2bfb37bf84a6dfceaba651168adfb43c87` |
| `new_debug_unreachable` | 1.0.6 | `650eef8c711430f1a879fdd01d4745a7deea475becfb90269c06775983bbf086` |
| `phf` | 0.11.3 | `1fd6780a80ae0c52cc120a26a1a42c1ae51b247a253e4e06113d23d2c2edd078` |
| `phf_codegen` (build only) | 0.11.3 | `aef8048c789fa5e851558d709946d6d79a8ff88c0440c587967f8e94bfb1216a` |
| `phf_generator` | 0.11.3 | `3c80231409c20246a13fddb31776fb942c38553c51e871f8cbd687a4cfb5843d` |
| `phf_macros` | 0.11.3 | `f84ac04429c13a7ff43785d75ad27569f2951ce0ffd30a3321230db2fc727216` |
| `phf_shared` | 0.11.3 | `67eabc2ef2a60eb7faa00097bd1ffdb5bd28e62bf39990626a582201b7a754e5` |
| `precomputed-hash` | 0.1.1 | `925383efa346730478fb4838dbe9137d2a47675ad789c546d150a6e1dd4ab31c` |
| `rand` | 0.8.8 | `e058c7de0b26af77780c769414d6257830bb240f3c38477dbc2c16e5f54d6d4c` |
| `rand_core` | 0.6.4 | `ec0be4795e2f6a28069bec0b5ff3e2ac9bafc99e6a9a7dc3547996c5c816922c` |
| `selectors` | 0.32.0 | `09975d3195f34dce9c7b381cb0f00c3c13381d4d3735c0f1a9c894b283b302ab` |
| `servo_arc` | 0.4.3 | `170fb83ab34de17dc69aa7c67482b22218ddb85da56546f9bd6b929e32a05930` |

`flatbuffers` stays on 25.12.19: `adblock` asks for `^25.12.19`, and 26 is out.

**Downloads.** Each is an entry in a new file, `engine/crates.ini`, in the format of `engine/downloads-arm64.ini`: its archive from `static.crates.io`, its SHA-256, and where to unpack it, `third_party/rust/chromium_crates_io/vendor/<name>-v<epoch>/`, with `strip_leading_dirs = <name>-<version>`. A new step, `engine/steps/add-crates.py`, run by `build.sh`'s `apply_layer` before the overlay is copied, fetches them into `build/download_cache`, checks each hash and unpacks them with ungoogled-chromium's own downloader.

- **Not in `downloads-arm64.ini`,** although that's where the toolchains are. That file is part of what `build/base` is made from, so changing it makes the runner compile from fresh source, about 4 hours, and again each time it goes from a branch with the change to one without. The runner has one workspace, and engine inputs reached `main` 39 times between 12 and 28 December. In the layer, a branch's crates are copied into the tree and taken out again with its patches (`sync_tree.py`).
- **File times.** `sync_tree.py` finds what the layer added by its modification time, and unpacking keeps the archive's, so the step touches each file.
- **File names.** A `.crate` is a gzipped tar. `tar`, which the unpacker runs, tells that by itself, but its fallback in Python goes by the file's suffix, so `download_filename` ends in `.tar.gz`.
- **On Linux too.** The patch check applies the layer, so it fetches the crates and checks their hashes.
- `prune-download-cache.py` is given the new file, so it keeps them.

**Build files.** The `BUILD.gn` and `README.chromium` that Chromium's `gnrt` generates go in `engine/overlay/third_party/rust/<name>/v<epoch>/`, so `chrome://credits` lists each crate. Brave builds `adblock` 0.14.0 with `css-validation` from `gnrt`'s files in its `third_party/rust/`, and those are the model, with the paths changed to Chromium's own crates where the tree has them. They aren't copies, though: several of Brave's versions are older (`arrayvec`, `dtoa`, `dtoa-short`, `percent-encoding`, `servo_arc`, `rand`, `rustc-hash`), its `rand` turns on features that need crates not listed here, and its `idna` is a shim over Chromium's `//url`, with no `idna_adapter`. For those the sources come from the archive and the features from `cargo tree` for D2's features. Brave's shim is the fallback if `idna` won't build.

**Build scripts.** Two crates have one. `flatbuffers`'s sets `cfg(nightly)` for an optimization, so its `BUILD.gn` leaves the script and the `cfg` out, and with them `rustc_version` and `semver`. `selectors`' writes a table it includes, so its script runs: `cargo_crate` builds and runs one given `build_root`, `build_deps` (`phf_codegen`) and `build_script_outputs`, as in Brave's file.

**`thiserror` 2, not 1.** `adblock` declares `thiserror = "1.0"`, and the tree has 2.0.21. GN doesn't read the declaration, and `adblock` uses only `#[derive(Error)]` with `#[error("…")]`, which both take, so its `BUILD.gn` depends on the tree's `thiserror/v2`. No second epoch is downloaded.

**Four of the tree's crates need a small change,** in `engine/patches/clair/content-blocking-crates.patch`: `regex/v1/BUILD.gn` and `siphasher/v1/BUILD.gn` are marked `testonly = true`; `aho_corasick/v1/BUILD.gn`, which `regex` needs and nothing Chromium ships uses, says `allow_unsafe = false` although the crate has unsafe code, so it can't compile; and `bitflags/v2/BUILD.gn` is built without the `serde` feature `adblock` derives from (the features `serde` and `serde_core`, and a dependency on `serde_core/v1`). Brave patches `aho_corasick` and `bitflags` the same way.

*Checked:* `adblock` 0.14.0 compiled outside Chromium with the tree's own `rustc`, with the features of D2, `thiserror` 2.0.21 and the tree's versions of the crates it has (but for `serde`, 1.0.230, since 1.0.229 has been withdrawn from crates.io). What's left to find out is GN's side.

*Alternatives.* Committing the crates' sources to `engine/overlay/` works offline and needs no download step, but puts tens of thousands of lines of other projects' code in the repository and every update in a diff; it's the fallback if the downloads can't be made to work. Running `cargo vendor` in `build.sh` needs the network mid-build and pins nothing the engine key can see.

### D4. Lists: a catalog in the engine, files in the data folder

The catalog is a table in the overlay, of 43 lists: for each list an ID that never changes, the publisher's name, a section (ads, trackers, cookie banners, regional), a home page, one or more download URLs, whether it's a default, and whether it's trusted (D9). It includes no Chromium header, so a script test can compile it, as `clair_site_search_list` is. Arc has shut down, so its dialog can no longer be probed: the regional rows are those of Arc's bundled catalog, in the order `arc-reference/README.md` gives, and the URLs are the publishers' own, never Arc's mirror. Where that record leaves a doubt, Dia's ad-block lists are the reference.

**One list more than Arc's:** "uBlock - Quick fixes", in Ad Blockers, on by default. It's where uBlock Origin answers a site that changes its ads from one day to the next, YouTube above all, and uBlock Origin and Brave both use it.

**The addresses,** each fetched on 29 December. uBlock Origin's own `assets/assets.json` has one for each of Arc's 35 regional lists, under its region (`POL-0`, `RUS-0`, `spa-0`, `spa-1` and so on), and they are the ones to use, with one exception: the Greek list's host, `www.void.gr`, no longer resolves, and the list now lives in its author's repository, `raw.githubusercontent.com/kargig/greek-adblockplus-filter/master/void-gr-filters.txt`. The other 42 answered with a filter list, over HTTPS and with an `ETag`. The Icelandic list has neither a title nor an expiry, so the catalog can't rely on either.

**A list can be several files.** Ten of the lists pull in others with `!#include`, which the crate ignores. RU AdList's own file is nothing but 14 of them, and PersianBlocker's nearly so. Naming the files in the catalog, as Brave does for uBlock's, would need an engine build each time a publisher adds one, so the list store follows the includes: a relative path, inside the list's own folder, as uBlock Origin requires, no more than 50 files and 5 levels deep. A list whose included file can't be fetched keeps the whole copy it had. Where uBlock serves a combined file (`filters.min.txt`, `unbreak.min.txt`, `quick-fixes.min.txt` and `privacy.min.txt`), the catalog names that, which saves a dozen requests.

**Directives are resolved before the crate sees them.** The crate also ignores `!#if`, so it would apply every rule meant for Safari, Firefox, mobile or uBlock Origin Lite (checked: a rule inside `!#if false` blocks). A function in the overlay, `PreprocessList`, drops the blocks whose condition fails, with nesting, `!#else`, `!`, `&&`, `||` and parentheses, and gives back the includes that remain. `ext_ublock`, `env_chromium` and `cap_user_stylesheet` are true; every other name, `cap_html_filtering` and names it doesn't know included, is false. (The lists use 21 names between them.) It includes no Chromium header either.

Downloaded files, included ones too, live in `<data folder>/Content Blocking/lists/<id>/`, with one small metadata file for the list: when it was last checked and how long it's good for, and each file's name, size and validator (`ETag`, else `Last-Modified`). A list is replaced whole, folder and all, so it never mixes two versions. The folder is beside the profile folders, as Local State is, so no profile owns it, and a reset (`data-reset`) deletes it with the data folder, with no work here.

EasyList's and EasyPrivacy's shipped copies are in the app bundle, `Clair.app/Contents/Resources/ContentBlocking/`, put there by `package.sh`, before it signs, from `native/ContentBlocking/`. They are app inputs, not engine inputs, so refreshing them needs no engine build. `scripts/update-bundled-lists.sh` downloads them and uBlock Origin's resources (D9) and rewrites the folder; it's run by hand before a release when the copies are old. The engine reads the bundle's copy when the data folder has none or an older one, comparing the lists' `! Version:` lines, which both have. A bare engine has no such folder, and blocks nothing until it has downloaded.

### D5. One engine, built off the main thread

`ContentBlockingService`, one per browser process, owns the state, and two sequences do the work:

- **The build sequence** (`MayBlock`, `USER_VISIBLE`) reads the lists' files, resolves their directives and builds an engine.
- **The check sequence** (`USER_BLOCKING`, as Brave's) holds the finished engine and answers every check. It never reads a file or builds, so a request or a committing page waits only for the checks before it.

- **At launch** the service reads the files of the lists that are on and builds the engine from them.
- **A change** (a list turned on or off, a list file updated) builds another engine on the build sequence, and hands it over whole once it's ready. The old one answers until then, except when a list was turned off: then it goes at once, the pop-up engine with it, and checks answer "allow" for the tenth of a second or so until the new one is ready. Otherwise a page reloaded right after the switch could still be blocked by the list that was turned off. Changes that arrive during a build coalesce into one more, and the files of one round of the updater (D10) make one build, not one each. Two engines are in memory for that moment.
- **Until an engine is ready**, a check answers "allow" (`content-blocking`, "Blocking never holds a page back").
- **Excluded sites** aren't in the engine: the service keeps them as a set on the UI thread, with a copy on the check sequence for what is decided there, so excluding a site needs no rebuild.

One engine for all the lists, not one per category: the lists' exception rules are written to work across lists, and uBlock - Unbreak exists only to add exceptions to the others.

**A second, small engine for pop-ups** lives on the UI thread. Chromium asks whether a page may open a window and wants the answer at once (D6), so it can't wait for the sequence. This engine holds only the lines of the lists that name `popup` or `all` among their options. It's built on the build sequence beside the first, from the same files, and handed over whole.

*Measured* outside Chromium, on the development Mac, with the lists as published on 29 December, their directives resolved:

| | Default lists | All 43 lists |
|---|---|---|
| Lines | 175,000 | 395,000 |
| Building the engine | 101 ms | 287 ms |
| One check | up to 1.7 ms, the first to compile a regular expression | up to 4 ms |
| Building the pop-up engine | 1.5 ms (3,000 rules) | 2.9 ms (6,000 rules) |
| One pop-up check | under 0.2 ms | about 0.2 ms |
| The process's peak memory | 75 MB | 162 MB |

*Measured* in Clair (task 2.11): 0.16 seconds and 12 MB more in the browser process with the default lists, 0.36 seconds and 33 MB with every list.

*Alternative:* a serialized engine cached on disk, as this plan first had. Brave has one. Loading it takes 2 ms in place of about 100, but nothing waits for either, and the cache would be 10 MB of state with a tag to keep true to the lists' files and to the crate's format, which changed in 0.14.0. It can be added later behind the same interface.

### D6. Requests are filtered by a proxying `URLLoaderFactory`

A hook in `ChromeContentBrowserClient::WillCreateURLLoaderFactory` hands the factory being made to the overlay, which wraps it when its requests are a page's and at least one list is on. The proxy lives on the check sequence itself, so a request needs no hop of its own there and back: it asks the engine about each `http` or `https` request's URL, its initiator and its type, and either forwards the request or completes it with `net::ERR_BLOCKED_BY_CLIENT`. It checks a redirect's target too. The hook goes after the extensions' (`MaybeProxyURLLoaderFactory`), so an extension that blocks or redirects a request still does so first.

**What is wrapped,** by factory type (checked, with each caller):

| Type | Wrapped | The top frame's site comes from |
|---|---|---|
| `kDocumentSubResource`, `kWorkerSubResource`, `kServiceWorkerSubResource` | Yes | `isolation_info`'s top frame origin. Not the frame's last committed origin: a document's factory is made before it commits |
| `kWorkerMainResource`, `kPrefetch` | Yes | The outermost main frame of the frame passed, the worker's creator or the prefetch's referrer, since `isolation_info` is empty; without a frame, as for a nested worker, the initiator |
| `kNavigation` | For a frame inside a page only (`frame->GetParentOrOuterDocument()`), as a `sub_frame` request | The outermost main frame's committed origin |
| `kNavigation` of a main frame | For its response's `$csp` only: the request is never blocked | The response's own address, after any redirect: the factory is made with no address, origin or isolation info |
| `kDownload`, `kDevTools`, `kEarlyHints` | No | |
| `kServiceWorkerScript` | For what the worker imports (`importScripts()`), not its main script | `isolation_info`'s. Chromium's update check passes none, and is left alone |

**When the origin is missing.** Background Fetch, and the factories of WebUI and of schemes that aren't the network's, pass an empty `isolation_info`, so the top frame's site falls back to the initiator's. An opaque top frame, as a page served with `Content-Security-Policy: sandbox` has, counts as its precursor.

A frame inside a page has to be included: most ads are frames, and the lists block them with `$subdocument` rules. A blocked request completes with `should_collapse_initiator` set, as Brave's does, so a blocked image or frame takes no room and shows no error page.

Also left alone, as the spec requires: requests whose initiator is an extension, and anything the browser itself asks for.

**Excluded sites** are looked up when the factory is made for a frame, so a page keeps the answer it loaded with. A shared or service worker's factory is looked up for each request: it outlives a reload, so it would go on blocking after the user turned the site's switch off, on the very sites whose worker fetches everything. Lists aren't: a page that stays open is filtered by the engine there is, which a list's daily update has to be able to replace.

**WebSockets** don't go through a factory. Chromium offers `WillInterceptWebSocket` and `CreateWebSocket`, but both are skipped for a shared or service worker, which has no frame, and neither says which origin or top frame asks. `WebSocketConnectorImpl::Connect` has both (`origin_`, `isolation_info_`) for all of them, so the hook is there: a new virtual on `ContentBrowserClient`, as `protected-media-request.patch` added one, that is handed the URL, the origin, the isolation info and a callback with the answer. With no list on it answers at once.

**WebTransport** isn't filtered: the lists have no rule type for it. Nor is a request made from a `103 Early Hints` response, for which Chromium asks the embedder nothing (`navigation_request.cc`), so such a preload of a tracker still goes out.

*Alternative:* a `URLLoaderThrottle`. It's less code, but subresource throttles run in the renderer, where the engine isn't, so each would need a synchronous call to the browser.

**`$csp` rules** (about 190 in all the lists) add a `Content-Security-Policy` to a page, to stop inline scripts or workers that no request shows. As a page's or a frame's response arrives, the proxy asks the engine for its directives, adds them as one more header, which can only make the page's own policy stricter, and drops the parsed form of the headers, which is what Chromium takes the policy from: a navigation parses them again when it's missing (`NavigationURLLoaderImpl::ParseHeaders`).

**Pop-ups.** Chromium's blocker stops the windows a page opens by itself, and lets through those a click opened, which is how ad tabs open. Lists stop these with `$popup` rules, 3,000 in the default lists. Two hooks:

- **Before it opens:** `ChromeContentBrowserClient::CanCreateWindow`, which has the page's and its top frame's addresses, asks the pop-up engine about the address and the page that opens it. A match refuses the window, so no tab flashes, and the page's `window.open()` gets null, as from Chromium's own blocker.
- **Once it's open:** many open blank, or on one address that redirects to the ad. A navigation throttle beside `ClairPinnedLinkThrottle` asks about each address and redirect of a window a page opened, until its first `http` or `https` page has committed, and closes the window on a match. It knows such a window, and which page opened it, from a mark put on it in the delegate's `WebContentsCreated`, which Chromium calls for every window a page opens before the window loads anything. The opener itself won't do: a `target=_blank` link's window has none.

Only a rule that says `popup` or `all` counts (checked: an untyped rule for a host doesn't match), so a link to an ordinary site that a list blocks as a third party still opens. A page on an excluded site may open anything. A link the user opens in a new tab themselves, with Cmd held or from the menu, isn't a pop-up: Chromium opens it without either hook, and a script's window opened with those keys held says so (`user_chose_disposition`, from `pinned-window-open-peek.patch`).

Group 2 blocks and allows. The crate's other answer for a request, a redirect to a local resource, is applied in group 3, when the resources it needs are loaded.

### D7. Preferences: which lists are on, in Local State

Three Local State preferences, registered through `clair::RegisterLocalStatePrefs`:

- `clair.content_blocking.enabled_lists`: a list of catalog IDs. An ID the catalog no longer has is dropped on read.
- `clair.content_blocking.lists_chosen`: a boolean, false by default, true from the first write to `enabled_lists` that isn't the defaults'.
- `clair.content_blocking.excluded_sites`: a list of sites, as `-siteForURL:` gives them.

No category is stored: a category is on when one of its lists is (D8).

**The defaults are `ClairUI`'s, applied once.** The engine registers `enabled_lists` empty, so an engine with no `ClairUI` that knows content blocking blocks nothing: that is the state after the first pull request. From the second, `ClairUI` asks at start-up whether lists were ever chosen, and if not, turns on the catalog's default lists. The host leaves `lists_chosen` false for that one write, which is flagged as the defaults, so "never chosen" stays true until the user changes something, and a later Clair that adds a default list could turn it on for people who never chose. Onboarding's privacy screen then shows those defaults on, because they already are.

**The engine blocks only once `ClairUI` says it has the switches.** The service applies no list, whatever the preferences hold, until `ClairUI` calls `-startContentBlocking` on the host, which it does at start-up from the second pull request, after the defaults step. A `ClairUI` without the Privacy page never calls it: every build between the two, and any build after the second is reverted. Without this, a revert would leave the defaults it wrote in Local State blocking with no switch to turn them off. The test switch of D13 that sets the enabled lists also starts blocking, so the engine can be tested before there is an interface.

*Alternative:* defaults in the engine. It reads more naturally, but the first pull request would ship blocking with no switch, or would need a build flag whose flip is one more engine build.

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

Nothing is remembered: turning ads off and on gives the four Ad Blockers lists whatever was on before, and regional lists come back only by hand.

### D9. Cosmetic filtering, scriptlets and redirects

**The renderer asks for a document's resources as it commits, and waits.** A scriptlet has to run before the page's first script, so an answer that arrives later is too late. The renderer asks over a Mojo interface with a `[Sync]` call from `RenderFrameObserver::ReadyToCommitNavigation`, as Brave does by default: the selectors to hide, the exceptions, the script to inject, the procedural rules, and whether generic hiding is off. The browser answers from the check sequence. It answers with nothing, without waiting, when the top frame's site is excluded, no list is on or no engine is ready, so a page never waits for a list to be read. For a frame inside a page the browser takes the top frame's site from its own record. For a main frame that record still names the page before, so there it goes by the address the renderer says it's committing.

The interface is granted, not deferred, while a page prerenders (`chrome_content_browser_client_binder_policies.cc`, one more hook): Chromium defers an interface it has no policy for, and a synchronous call on a deferred one would never return. Preloading is off by default in ungoogled-chromium, but the user can turn it on.

*Alternative:* a navigation throttle in the browser that fetches the answer before the commit and sends it ahead. The renderer would never block, but every navigation would gain a deferral, and frames that load no address wouldn't pass through it. The synchronous call is less code, and Brave ships it.

**The renderer.** A hook in `ChromeContentRendererClient::RenderFrameCreated` gives each frame a `RenderFrameObserver` from the overlay, and one in `RunScriptsAtDocumentStart` tells it when to inject. Its scripts run in an isolated world of their own, with an ID added to `chrome/common/chrome_isolated_world_ids.h`.

- **Hiding** is a user-level stylesheet added to the document, one rule per selector, `display: none !important`. One rule each means a selector Blink rejects, though the crate accepted it, loses only itself.
- **Generic selectors.** The observer collects the classes and IDs the document uses, at load and through a mutation observer, sends the new ones to the browser in batches, and adds the selectors that come back. Batches are spaced so a page that churns its DOM can't flood the browser, and past a threshold of changes the observer gives way to polling for a while, as Brave's `content_cosmetic.ts` does.
- **Scriptlets** run in the main world at document start, before the page's scripts, through `WebLocalFrame::ExecuteScript`. Brave adds them as a script element from its isolated world, whose empty content security policy keeps the page's own from refusing them, and takes the element out again.
- **Procedural rules** (`:has-text()`, `:upward()`, `:remove()`, `:style()` and the like, about 1,300 in uBlock's ad list) come from the crate as JSON, for a script to carry out. The observer runs one in an isolated world, only in a document that has such rules, and again as the DOM changes, with the batches' spacing. It's adapted from Brave's `procedural_filters.ts` (692 lines, MPL-2.0), kept in the overlay as a resource of the engine. A rule that is only `:style()` on a plain selector goes in the stylesheet.
- **Frames without an address of their own** (`about:blank`, `srcdoc`), where ads are often written, are asked for with their origin's address, which is their parent's.

**A document that committed with nothing to hide stays so.** When the answer at commit says that no list is on, there is no engine yet or the site is excluded, the observer never asks for generic selectors, so turning blocking on changes nothing in a page already open. A document that committed with blocking on goes on asking, and gets what the lists on by then hide. No count of changes is kept: one would end the hiding in every open tab each time a list changed or any one site was excluded.

**Resources.** Scriptlets and redirect resources are uBlock Origin's (GPL-3.0). It keeps them as JavaScript modules, not in the form the crate loads, and the crate's own `resource-assembler` reads the older single file. So `scripts/update-bundled-lists.sh` takes a tagged uBlock Origin release, runs a small Node script that imports its `builtinScriptlets` and reads its redirect resources, and writes one `resources.json` in the crate's format, with each scriptlet's dependencies. It ships in the app bundle beside the lists (D4), and the engine loads it with each engine it builds. Brave publishes a ready file, but it holds Brave's own scriptlets, not the ones the lists name.

**Trusted scriptlets.** uBlock Origin marks the powerful ones, such as `trusted-set-cookie` and `trusted-click-element`, `requiresTrust`, and runs them only for its own lists. Clair does the same: they get a permission bit in `resources.json`, and only the catalog's trusted lists, uBlock's five, are parsed with it. Without the bit "uBlock – Cookie Notices" would do almost nothing: 2,033 of its 2,178 scriptlet rules are trusted ones.

With the resources loaded, the request filter of D6 also applies the crate's redirect answers, by answering the request from the resource in place of the network. It does so only for a request that is blocked: the crate names a redirect for others too.

**To settle in task 3.1,** and record here: the Mojo interface and where its browser end is bound, the batches' spacing and the polling threshold, how a scriptlet reaches the main world of a page that requires Trusted Types, and how the interface behaves for a frame that is committing while the browser shuts down.

**Resolved in task 3.1:**

- **The interface** is `clair.mojom.PageFilterHost`: `GetPageFilter(url)`, `[Sync]`, and `GetGenericSelectors(classes, ids, exceptions)`. A frame asks for it through its `BrowserInterfaceBroker` the first time it needs it, and keeps it for every document it has. `PopulateChromeFrameBinders` binds it: a frame inside a page is told its page's site then, on the UI thread, and the receiver moves to the check sequence, so later calls don't touch the UI thread. While no list is on the browser drops the receiver, which fails the call at once, and the frame asks again at its next document.
- **When it's asked:** `ReadyToCommitNavigation` runs once the new document is in place, with its origin and address, so the stylesheet goes in there. A frame's first, empty document never commits, but a page can write into it: that one is asked for at `RunScriptsAtDocumentStart`.
- **Spacing:** new classes and IDs are sent at most every 100 ms. Procedural rules run again at most every 100 ms, and for no more than a tenth of the time, up to 5 seconds apart. Past 1,000 changed elements in a second the script stops watching and looks at the whole page every 500 ms for 10 seconds. The first, third and last are Brave's defaults.
- **Trusted Types:** `ExecuteScript` runs as the browser's own script, which neither a content security policy nor Trusted Types applies to, so no script element is needed. uBlock Origin's scriptlets expect an object called `scriptletGlobals` around them; they get one in a function of their own.
- **Shutting down:** the check sequence skips its tasks at shutdown and the pipe closes with the browser process, which ends the call as a failure. The frame then does nothing. The browser never waits on a renderer, so neither can hold up the other.
- **Order at document start:** Clair's hook goes before the extensions', whose content scripts may remove the frame. A scriptlet could too, so the hook says whether the frame is still there.

### D10. The updater

A timer on the service, first firing 60 seconds after blocking starts and hourly after, finds the files of the lists that are on whose expiry has passed and fetches them one at a time. A list turned on with no file is fetched at once, outside the timer, but not before the browser has finished starting: `ClairUI` turns the defaults on while Chromium is still creating its threads.

- **Expiry** is the file's `! Expires:` line, in days or hours, clamped to between 6 hours and 14 days, and 4 days when the line is absent or can't be read. (Quick fixes says 12 hours; a day's floor would halve its use.) An included file goes by its list's.
- **A fetch** is a `SimpleURLLoader` on the system network context, not a profile's: `credentials_mode` omit, no referrer, `If-None-Match` or `If-Modified-Since` from the stored validator, HTTPS only including across redirects, a 50 MB cap for a whole list and a 60 second timeout for each file. A `304` resets the expiry. A `200` whose body doesn't look like a filter list (no rule or comment line in its first lines) is discarded as a failure. (Every host tried sends an `ETag`.)
- **A failure** keeps the file Clair has and retries at the next hourly tick, backing off to once a day after three in a row.
- **What decides is apart from what fetches.** Reading a list's header, the clamp, the next check's time, the backoff, whether a body is a list, and which of two copies is newer are plain functions with no Chromium header, so a script test covers them.
- **Tests.** `--clair-content-blocking-list-server=<url>` downloads the list at `https://<host>/<path>` from `<url>/<host>/<path>`, and allows plain HTTP to `localhost`. `--clair-content-blocking-no-list-updates` stops every fetch. Every test launcher passes the second unless it passes the first: `Harness.swift`, `tests/probe/launch-clair.sh`, `scripts/run-local.sh` and `scripts/engine/smoke-test.sh`. `launch-clair.sh` also takes `--list-updates`, which leaves downloads on, for the checks by hand that need the publishers' lists.

### D11. The contract

`native/ClairHost.h` gains, in the first pull request and all at once, so the second needs no engine:

- **`ClairBlockList`**, a snapshot: `listID`, `name`, `section` (a `ClairBlockListSection` enum: ads, trackers, cookie banners, regional), `homePage`, `isDefault`.
- On the host: `blockLists` (the catalog, in order); `enabledBlockListIDs`; `-setEnabledBlockListIDs:asDefaults:`; `blockListsWereChosen`.
- On the host: `-startContentBlocking`, which `ClairUI` calls once at start-up when it has the Privacy page (D7).
- On the host: `contentBlockingExcludedSites` and `-setContentBlockingExcluded:forSite:`. A site is what the host's existing `-siteForURL:` gives, a registrable domain or else the host, as the protected media setting's is, so both settings in the Site Control Center mean the same thing by a site. `ClairUI` offers the switch only for `http` and `https` pages.
- On `ClairSpacesObserver`: `contentBlockingDidChange`, pushed coalesced when the enabled set or the excluded sites change. It isn't about Spaces, but the observer is the app's one, and `profilesDidChange:` is there too.

Reloading the tab after the Site Control Center's switch uses the reload `ClairBrowser` already has.

### D12. The interface

- **Settings › Privacy** (`PrivacySettingsView`, SwiftUI): a `Section` headed "Content blocking" with three rows, each a `ContentBlockingRow` of a coloured rounded-square icon, the label, the info icon where it has one, and a `Toggle`; below the card, a trailing "Customize…". Icons are SF Symbols on Dia's colours: a raised hand on red, sunglasses on yellow, and for cookie banners `circle.hexagongrid.circle.fill`, a disc with chips, on orange: SF Symbols has no cookie. The info icon is an `info.circle` image with `.help(…)` and the same accessibility label. The page's toolbar symbol is `shield.lefthalf.filled`.
- **The lists dialog** is a `ClairDialog` with a SwiftUI content view: a `ScrollView` of four headed groups of `Toggle`s in the checkbox style, each row's info button at its trailing edge. It takes a flag that hides the info buttons, which onboarding sets. Its height is fixed, as Arc's, so the regional section scrolls.
- **Onboarding** gains a case, `privacy`, in `OnboardingModel.Screen` between `importing` and `locationBar`. The screen reuses `ContentBlockingRow` and the dialog.
- **The Site Control Center** shows the switch as one more `SiteSettingRowView` in the "Settings" section it already has, first, above "Suggest Opening in Safari": it shows on every web page, so it keeps its place when the other row comes and goes. The heading then shows when either row does. The row takes a disabled state, which it doesn't have yet. It reads `ContentBlockingModel` and the active tab's URL in `layout()`, as the other row does, by ADR 005's rules.

Every string is a catalog lookup with a translator's comment. List names come from the host and are shown with `Text(verbatim:)`. Translations are made in Crowdin after the merge and arrive with its pull request, as every string's do.

### D13. Tests

By `docs/testing.md`'s kinds, so there is no unit test target in the engine:

- **Script test,** `scripts/engine/content-blocking.test.sh`, which compiles the overlay's plain C++ with the system's clang, as `site-search-list.test.sh` does: the catalog's rules (D4), `PreprocessList`, which lines go to the pop-up engine (D5), and the updater's decisions (D10).
- **`ClairUI`:** `ContentBlockingLogicTests` covers every row of D8's table and every scenario of "A category is on while one of its lists is" and "Switching a category". The model, the Site Control Center's row and onboarding's order are tested against the fake host. How a page or a dialog looks is checked by hand.
- **Runtime:** `ContentBlockingTests`, with a list server and pages of its own in `tests/runtime/`, serving a few rules per list. Runtime tests are dear, so scenarios share launches: one launch for what is blocked, hidden, injected and kept from opening; one for downloads, updates and what they send; one for the data folder across a relaunch. In the first pull request a launch switch sets the enabled lists and starts blocking; the second adds one launch through the interface.

The crate has its own tests upstream; the runtime test shows the bridge works.

### D14. Tracking parameters, as Brave takes them off

Brave has this apart from its filter lists, in `components/query_filter/`: a JSON list of parameters by address (`brave/adblock-lists`, `brave-lists/query-filter.json`), four more in its code that some addresses need, and rules for when it applies. Clair copies the three.

- **When:** a `GET` whose initiator is another site or nobody, or a redirect from another site. By registrable domain, private registries included.
- **A page's or a frame's address** changes in a `URLLoaderThrottle` in the browser process, as in Brave: Chromium turns a throttle's change into a redirect, so the tab, the page's scripts and `document.referrer` have the new address, and it comes before a service worker, which could answer without any request. The hook is `ChromeContentBrowserClient::CreateURLLoaderThrottles`, in `content-blocking-requests.patch`.
- **Redirects and a page's own requests** change in the proxy of D6, which sees both already. A redirect is handed on with the new address, and followed with `FollowRedirect`'s `new_url`, as a throttle does it. A request's address changes without a word to the page. Brave redirects it, which fails one that may not be redirected (`fetch()` with `redirect: 'error'`).
- **What a list blocks** is checked by the address as the page gave it, but for a frame's, which the throttle has changed by then, as in Brave. None of the lists' rules names a parameter that comes off (checked).
- **Excluded sites** count as they do for blocking: the site of the page, not that of what it asks for, and for a page a tab goes to, where it goes. So a link out of an excluded site loses its parameters.

Where Clair differs from Brave:

- **It goes with the Trackers category.** Brave's is on wherever its Shields are up, with no switch but a policy. Clair has no such switch either, and one of its own for a detail like this would be one too many. A tracker list's own content doesn't matter: having one on is what says that the user wants trackers stopped.
- **The list ships in the app** and is refreshed with the other bundled files, where Brave's comes through its component updater. It has changed three times since April 2026, and a download would add a host and a format to the updater (D10).
- **A pattern's host is matched as a host.** Brave looks for `*://*.x.com/*` anywhere in the address, so it also takes `s` and `t` off another site's address that has one of x.com in its query. The script that fetches the list refuses a pattern in a form Clair can't read.

## Risks / Trade-offs

- **[The crates don't build under GN as hoped]** → They compile with the tree's own `rustc` and versions, and Brave builds nearly the same set with GN (D3), so what's left is build files. They come first, and the fallback is committing the crates to the overlay.
- **[A Chromium update moves a hook, or a crate]** → Small hunks, each a call into the overlay, and changes of a few lines to four crates' build files. The engine update pull request's patch check names any that stop applying. A crate that the tree drops or moves to another epoch shows only when the engine compiles, so `docs/building.md`'s "Updating the engine" gains a step: check `adblock`'s dependencies against the new tree's `Cargo.lock`.
- **[A list breaks a site]** → The Site Control Center's switch, and cookie banners off by default with a warning on the switch.
- **[The defaults change every other test and probe launch]** → The app's copies of EasyList and EasyPrivacy block in them too. The runtime suite's pages are local and named by no list, and the night after the second pull request is read whole.
- **[Rebuilding with many regional lists on is slow]** → It's off the main thread and requests pass meanwhile. About 0.3 seconds with every list on (D5); 0.36 seconds as measured in Clair.
- **[Memory]** → One engine in the browser process, about 75 MB at its peak with the defaults, 160 MB with every list on (D5), and twice the engine's share while a new one takes over.
- **[A trusted list can set cookies and click buttons on any site]** → Only uBlock's own lists can, as in uBlock Origin, over HTTPS from their publisher, and the scriptlets themselves ship in the app: a list can only name one.
- **[A site needs a parameter that Brave's list takes off]** → The Site Control Center's switch for the site, or "Block trackers". The list is the one Brave's users have, so such a site shows up there first.
- **[A `$popup` rule stops a window the user wanted]** → Nothing says that it was stopped, as in uBlock Origin. The Site Control Center's switch lets the site's windows through. Clair stops only what a list names as a pop-up.
- **[A page waits for the browser as it commits]** → For the engine's answer and any checks before it, a few milliseconds at most, never for a build (D5), and not at all when there is no engine yet (D9).
- **[List hosts see users' IP addresses]** → Accepted: it's what uBlock Origin does, and the request carries nothing else (`content-blocking`, "What a list download sends").
- **[A publisher's host is down or moves]** → The copy Clair has keeps working, but the catalog's URLs are engine inputs, so a moved list needs an engine build. One had moved when this was checked (D4), so `docs/content-blocking.md` says how to check them all.
- **[Blocking and an installed uBlock Origin both run]** → Out of scope by decision. They don't conflict: a request either blocks is blocked.
- **[Hosted test runners reaching list hosts]** → Every launcher turns list updates off (D10).

## Migration Plan

Nothing to migrate: no stored data changes meaning. An existing user gets the defaults at the first launch of the release with the second pull request. After a reset (`data-reset`) the defaults are back, since Local State and the lists' folder go with the data folder.

Reverting the first pull request returns to an engine key that is already published. Reverting the second leaves `enabled_lists` as it wrote it, and blocking stops all the same, because the reverted `ClairUI` no longer calls `-startContentBlocking` (D7); the stored lists apply again when the page returns. `<data folder>/Content Blocking/` left by a reverted build is ignored by older builds.

## Open Questions

- The SF Symbol for the cookie banners row, chosen in task 4.3 from what macOS 15.6 has.
- Whether the bundled lists should be refreshed by a scheduled workflow rather than by hand. Not needed to ship.
