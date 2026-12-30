# Content blocking

Clair blocks ads, trackers and cookie banners from public filter lists, with [adblock-rust](https://github.com/brave/adblock-rust), Brave's engine, inside the browser process. What it must do is in the `content-blocking` spec, and why it's this engine in [ADR 009](adrs/009-content-blocking-with-adblock-rust.md). This page covers how it's built, how to look after the lists, and how to test it.

## Where things are

| Part | Where |
|---|---|
| The catalog of lists, their directives, and when one is due: plain C++ that a script test compiles | `engine/overlay/components/clair_content_blocking/core/` |
| The bridge to adblock-rust, the only code that names the crate | `…/clair_content_blocking/rust/` |
| The service, the lists' files and downloads, and the filters for requests, pop-ups and pages | `…/clair_content_blocking/browser/` |
| The renderer's side: `PageFilterAgent`, and `page_filter.js`, adapted from Brave's (MPL-2.0) | `…/clair_content_blocking/renderer/` |
| What it needs of Chrome (the data folder, the network) and the test switches | `engine/overlay/chrome/browser/clair/clair_content_blocking.mm` |
| The tracking parameters taken off addresses: the matching, adapted from Brave's (MPL-2.0), and when it applies | `…/core/tracking_rules.cc`, `…/browser/tracking_parameters.cc` |
| The hooks | `engine/patches/clair/content-blocking-{requests,popups,frames}.patch` |
| The interface: which lists each switch turns, the app's model, the switches and the dialog of lists | `ContentBlockingLogic.swift`, `RegionalBlockLists.swift`, `ContentBlockingModel.swift`, `PrivacySettingsView.swift` and `BlockListsDialog.swift` in `native/ClairUI/` |
| The crates | `engine/crates.ini`, `engine/overlay/third_party/rust/`, `engine/patches/clair/content-blocking-crates.patch` |
| What ships in the app: EasyList, EasyPrivacy, Brave's list of tracking parameters, uBlock Origin's resources | `native/ContentBlocking/` |

## How it works

- **Nothing happens until `ClairUI` starts it.** `ContentBlockingService` applies no list until `-[ClairHost startContentBlocking]`, whatever the preferences hold, so a `ClairUI` without the switches to turn blocking off can't leave it on.
- **Two sequences.** The build sequence reads and downloads lists and builds an engine from them. The check sequence holds the finished engine and answers everything else, so nothing a page does waits for a list. A change builds a whole new engine, which takes over once it's ready. Only turning a list off drops the old one at once.
- **A second, small engine for pop-ups** stays on the UI thread, where Chromium wants its answer at once. It holds only the lines with a `popup` or `all` option.
- **Preferences** are in Local State, under `clair.content_blocking`: `enabled_lists` (catalog IDs), `lists_chosen` (whether the user ever changed them) and `excluded_sites`.

### Requests

`FilteringFactory` sits between a page and the network, on the check sequence. It checks each `http` and `https` request, and each address it redirects to. A blocked request fails with `net::ERR_BLOCKED_BY_CLIENT` and takes no room in the page, unless its rule names a stand-in (`$redirect`), which then answers it. Whether a site is excluded is decided when the page loads. A shared or service worker outlives its page's reload, so for one it's decided at each request.

It sees what pages, their frames and their workers ask for, the pages that frames load, what a service worker's script imports, and WebSockets. It leaves alone:

- the page a tab goes to, which only gets the policies of `$csp` rules added, but for one that would report to a server;
- what the browser, its own pages and extensions ask for, a content script's requests included;
- WebTransport, which lists have no rule type for, and preloads from a `103 Early Hints` response, for which Chromium asks nobody;
- the lists' `$removeparam` rules, since adblock-rust can't read some of their exceptions ([Tracking parameters](#tracking-parameters) go by another list);
- CNAME cloaking: a tracker behind a site's own subdomain is judged by the name the page uses. Brave looks up the real one, at the cost of a DNS query, but in its Standard mode only for requests to another site, so there it lets a tracker behind the site's own subdomain through too. Only its Aggressive mode catches that one. It looks nothing up over Tor or behind most proxies, where the query would go around them.

### Tracking parameters

While a list of the Trackers category is on, parameters such as `fbclid` and `gclid` come off addresses, as in Brave and by its list. That's apart from the filter lists: which tracker list is on, and what it says, doesn't matter.

- **When:** for a `GET` to another site than the one that asks, or that nobody asks for, as when the user types it, and for a redirect to another site. A site's own links and redirects keep theirs, as do an excluded site's pages and what they ask for. A link out of an excluded site goes by the site it leads to.
- **The address a tab or a frame goes to** changes in a throttle (`FilterNavigation`), which Chromium turns into a redirect. The tab shows the new address, and a service worker never sees the old one.
- **Redirects and what a page asks for** change in `FilteringFactory`. The page isn't told that its request went elsewhere. Lists judge a request by the address the page gave, but a frame by its new one.
- **Which parameters** is in `query-filter.json`, by address. Four more that some addresses need, such as `mkt_tok` in an unsubscribe link, are in `core/tracking_rules.cc`, as they are in Brave's code. Look there when Brave's `components/query_filter/browser/utils.cc` changes.

### Pages

`PageFilterAgent` asks the browser what applies as each document commits, and waits for the answer: a scriptlet has to run before the page's first script. The browser answers from the engine it has, or with nothing at once.

- **Hiding** is a user stylesheet with a rule for each selector, so one that Blink can't read loses only itself.
- **Generic selectors** are too many to send. `page_filter.js` collects the classes and IDs a page uses, in an isolated world, and asks for the ones lists name.
- **Procedural rules** (`:has-text()`, `:upward()`, `:remove()` and the like) are carried out by the same script, again as the page changes, but for no more than a tenth of the time.
- **Scriptlets** run in the page's own world, from the browser, so neither the page's content security policy nor Trusted Types stops them.

A document that had nothing to do when it committed is left alone for good, so turning blocking on changes no open page.

## The interface

The engine knows lists and sites. Categories, defaults and switches are `ClairUI`'s ([the contract's calls](native-window.md#content-blocking)).

- **No category is stored.** "Block ads", "Block trackers" and "Block cookie banners" are on while one of their lists is, and `ContentBlockingLogic` says which lists a switch turns. So nothing remembers what was on before a switch: "Block ads" off and on again gives the Ad Blockers lists and the regional ones for the Mac's language, whatever was on before.
- **The defaults** are the catalog's `isDefault` lists. `ContentBlockingModel.start()` turns them on at each launch until the user first changes a list or a switch, so a list that a later catalog makes a default reaches everyone who never chose. It keeps the regional lists that are on, since before a choice only onboarding turns one on.
- **The regional lists for the Mac's language** turn on as onboarding's privacy screen shows, and with "Block ads". `RegionalBlockLists` maps each to its languages, and a list counts when it has the first of the Mac's preferred languages. The Mac's region setting and where it is don't matter. Someone who never saw onboarding keeps them off until they turn "Block ads" on.
- **One model.** Settings › Privacy, the lists dialog, onboarding's privacy screen and every window's Site Control Center draw from `ContentBlockingModel`, which re-reads the host after each change, its own or not. That's how a switch follows a checkbox in the dialog over it.
- **For one site,** the Site Control Center's "Block Ads & Trackers" excludes the page's site and reloads the tab. It's off and disabled while every category is off.

## The lists

The catalog is `core/block_lists.cc`. A list's `id` is stored in preferences and names its folder, so it never changes. A regional list also needs its languages in `native/ClairUI/RegionalBlockLists.swift`, which `scripts/engine/content-blocking.test.sh` checks.

- **Directives.** adblock-rust ignores `!#if` and `!#include`, so `core/list_text.cc` resolves them first. Clair is `ext_ublock`, `env_chromium` and `cap_user_stylesheet`; every other name is false. An include has to stay in its list's folder, and a list is 50 files at most.
- **Trusted lists.** uBlock Origin's scriptlets that set a cookie or click for the user need trust, and only uBlock's own five lists have it. `resources.json` marks those scriptlets, and the lists are parsed with the matching permission.
- **Files** are in `<data folder>/Content Blocking/lists/<id>/`, each list replaced whole. A folder that can't be read counts as none.
- **Downloads** start a minute after launch has finished and are looked at hourly: a list is due once its `! Expires:` has passed, between 6 hours and 14 days, or 4 days when it doesn't say. A list turned on with no copy at all is fetched at once. A failure is tried again the next hour, and once a day after three. Requests carry no cookies, credentials or referrer, and go over HTTPS only.

### Refreshing what ships in the app

EasyList and EasyPrivacy block from the app's copies until the first download. Brave's list of tracking parameters, and uBlock Origin's scriptlets and stand-ins, only ever come with the app.

`.github/workflows/bundled-lists.yml` refreshes them once a week. It keeps one pull request open from `bundled-lists-update` while uBlock Origin's resources or the tracking parameters are newer than the repository's, with the day's EasyList and EasyPrivacy, which never open one by themselves. The description names what changed, since `resources.json` is in Base64, and any scriptlet the lists name that the release lacks. Closing it without merging declines those versions. It acts as the engine update App ([Building](building.md#the-engine-update-app)), and the code that runs uBlock Origin's JavaScript has no access to the App's token.

By hand, `gh workflow run bundled-lists.yml`, or on this Mac:

```sh
scripts/update-bundled-lists.sh
```

It needs `node`, takes uBlock Origin's latest release (`--ublock <tag>` for another), and rewrites `native/ContentBlocking/`. That's an app input: no engine build.

### Checking the addresses

A publisher that moves its list breaks its downloads, and nothing tells: Clair keeps its copy. To check them all:

```sh
sed -n 's/^ *\.url = "\(.*\)".*/\1/p' engine/overlay/components/clair_content_blocking/core/block_lists.cc |
  xargs -n 1 curl -sSL -o /dev/null -w '%{http_code} %{url_effective}\n'
```

uBlock Origin's `assets/assets.json` has a current address for each regional list, under its region's code. The catalog is an engine input, so a new address needs an engine build.

## The crates

adblock-rust and the crates Chromium's tree lacks are downloaded by the engine build. `engine/crates.ini` pins each one's version and SHA-256, and `engine/steps/add-crates.py` puts them where Chromium keeps its own. They can't be in `downloads-arm64.ini` ([Building](building.md#rust-crates)).

**To update `adblock`:** change its version in `crates.ini`, then compare its `Cargo.toml`'s dependencies with the tree's `third_party/rust/chromium_crates_io/Cargo.lock` and with `crates.ini`. Each needs a version one of them has. A crate that's added needs its lines in `crates.ini`, and a `BUILD.gn` and `README.chromium` in the overlay: Brave's `third_party/rust/` usually has a model. Then check the format of `resources.json` against the crate's `Resource`, since nothing else does.

The engine update pull request says when there is a newer `adblock`, or an advisory for a pinned crate ([Building](building.md#updating-the-engine)). `scripts/engine/crate-status.sh` says the same at any time.

## Measured

On a packaged build on the development Mac, with the lists of 29 December 2026, 12 seconds after a launch with the lists already downloaded:

| | Default lists | Every list |
|---|---|---|
| Building the engines, from the lists' files | 0.16 s | 0.36 s |
| The browser process's memory, over 58 MB with nothing on | + 12 MB | + 33 MB |

## Testing

- **`scripts/engine/content-blocking.test.sh`** compiles `core/` with the system's clang: the catalog, directives, includes, the lines for the pop-up engine, when a list is due, which parameters come off an address, and that `ClairUI` has each regional list's languages.
- **`ContentBlockingTests`**, in the runtime suite, has the rest, with its own lists in `tests/runtime/pages/blocking/lists/`.
- **`ClairUI`'s unit tests** (`native/ClairUITests/ContentBlockingTests.swift`) have the rule that ties the switches to their lists, the defaults and the dialog.
- **By hand,** `tests/probe/launch-clair.sh` with these switches:

| Switch | Does |
|---|---|
| `--clair-content-blocking-lists=<id>,…` | Turns exactly these lists on and starts blocking, as if the user had chosen them |
| `--clair-content-blocking-list-server=<url>` | Downloads the list at `https://a.test/b.txt` from `<url>/a.test/b.txt`. Plain HTTP is allowed for `localhost` |
| `--clair-content-blocking-no-list-updates` | Downloads nothing. Every launcher passes it, unless given a list server |

With none of them, a launch has the default lists on. With downloads off, that leaves the app's copies of EasyList and EasyPrivacy. The environment variable `CLAIR_TEST_NO_CONTENT_BLOCKING=1` keeps `ClairUI` from setting the defaults and from starting blocking, as a `ClairUI` that doesn't know it would.

```sh
# The default lists, from their publishers.
tests/probe/launch-clair.sh --list-updates
```

`--list-updates` leaves out the last switch, and `--list-server <url>` gives the one before it. Clair logs a line each time an engine is ready ("Clair content blocking: ready with 6 of 6 lists in 120 ms"), and one for each download that fails: add `--flag --enable-logging=stderr`, or read the profile's `chrome_debug.log` with `--flag --enable-logging`.
