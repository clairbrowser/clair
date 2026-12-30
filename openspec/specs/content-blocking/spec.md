# content-blocking Specification

## Purpose

Clair's built-in blocking of ads, trackers and cookie banners: what it blocks and where, the categories and the filter lists behind them, the switch rule that ties them, the sites it leaves alone, and how the lists are downloaded and kept current.

## Requirements

### Requirement: Blocking by filter lists
Clair SHALL apply the filter lists that are on to the pages it shows: it SHALL block the requests a list blocks, hide the page elements a list hides, and run the scriptlets and redirects a list asks for, for every kind of rule adblock-rust supports. Clair MAY ignore the others, and rules that take parameters off an address (`$removeparam`) or set a page's permissions (`$permissions`). With no list on, Clair SHALL change nothing a page loads or shows.

#### Scenario: A blocked request
- **WHEN** EasyList is on and a page asks for a script from a host EasyList blocks
- **THEN** the request never leaves Clair, and the rest of the page loads

#### Scenario: A hidden element
- **WHEN** a list that is on hides elements of class `ad-banner` on every site, and a page has one
- **THEN** the element takes no room on the page

#### Scenario: A list's exception
- **WHEN** one list that is on blocks a request and another that is on has an exception rule for it
- **THEN** the request loads

#### Scenario: A procedural rule
- **WHEN** a list that is on hides elements of class `box` that contain the text "Sponsored", and a page has one with that text and one without
- **THEN** only the first is hidden

#### Scenario: A content security policy
- **WHEN** a list that is on adds the policy `worker-src 'none'` to a site's pages with `$csp`
- **THEN** a page of the site can't start a worker, and any policy of its own still holds

#### Scenario: Nothing on
- **WHEN** no list is on
- **THEN** every page loads as it does in the same ungoogled-chromium release

### Requirement: Tracking parameters taken off addresses
While a list of the Trackers category is on, Clair SHALL take the parameters that only track the user, by Brave's list in the app, off an address reached from another site or opened by the user: that of the page a tab or a frame goes to, of what a page asks for, and where a redirect leads. A tab or a frame, its page's scripts and its site's service worker SHALL see the address they're at without them. A page needn't be told that what it asks for changed.

#### Scenario: A link from another site
- **WHEN** "Block trackers" is on and a click on a page of `social.test` opens `https://shop.test/shoe?size=9&fbclid=abc`
- **THEN** Clair asks `shop.test` for `/shoe?size=9` only, and the tab's address is `https://shop.test/shoe?size=9`

#### Scenario: A typed address
- **WHEN** the user pastes `https://shop.test/?gclid=abc` into the command bar and presses Return
- **THEN** the page that loads is `https://shop.test/`

#### Scenario: A redirect to another site
- **WHEN** a link goes to `https://short.test/x`, which redirects to `https://shop.test/?gclid=abc`
- **THEN** Clair asks `shop.test` for `/`

#### Scenario: A page a service worker answers for
- **WHEN** a link from another site goes to an address with `fbclid` of a site whose service worker answers for its pages
- **THEN** neither the service worker nor the page sees `fbclid`

#### Scenario: A parameter for one site
- **WHEN** links from another site go to `https://x.com/post?s=20` and to `https://shop.test/list?s=20`
- **THEN** `s` goes from the first, where it only tracks the user, and stays in the second

### Requirement: Addresses that keep their tracking parameters
Clair SHALL leave alone an address reached from its own site, by a link or a redirect, that of an excluded site's page and of what that page and its frames ask for, a request that isn't a `GET`, and a parameter that the address needs, as an email's unsubscribe link does. Where it does take parameters off, the others SHALL stay as they are, in their order.

#### Scenario: A site's own link
- **WHEN** a page of `shop.test` links to `https://www.shop.test/cart?gclid=abc`
- **THEN** the address stays as it is

#### Scenario: An unsubscribe link
- **WHEN** a link in a web mail page goes to `https://news.test/unsubscribe?mkt_tok=abc`
- **THEN** the address stays as it is

#### Scenario: An excluded site
- **WHEN** `shop.test` is excluded and a link from another site goes to `https://shop.test/?gclid=abc`
- **THEN** the address stays as it is

#### Scenario: A link out of an excluded site
- **WHEN** `social.test` is excluded and a link on one of its pages goes to `https://shop.test/?gclid=abc`
- **THEN** the page that loads is `https://shop.test/`, since blocking applies to `shop.test`

#### Scenario: An excluded site inside another page
- **WHEN** `shop.test` is excluded and a page of `other.test` asks for `https://shop.test/pixel?gclid=abc`
- **THEN** Clair asks `shop.test` for `/pixel`, since the page's site is what counts

#### Scenario: Trackers off
- **WHEN** "Block ads" is on, "Block trackers" is off, and a link from another site goes to `https://shop.test/?gclid=abc`
- **THEN** the address stays as it is

### Requirement: Rules meant for another browser
Where a list says, with `!#if`, that some of its rules are for one browser or blocker, Clair SHALL apply those meant for uBlock Origin in a Chromium browser and no others. A list that includes other files of its publisher's (`!#include`) SHALL be applied with them.

#### Scenario: A rule for Safari
- **WHEN** a list that is on has a blocking rule inside `!#if env_safari`
- **THEN** the request it names loads

#### Scenario: A rule for Chromium
- **WHEN** a list that is on has a blocking rule inside `!#if env_chromium`
- **THEN** the request it names is blocked

#### Scenario: A list of included files
- **WHEN** RU AdList, whose own file only includes others, is on and downloaded
- **THEN** the rules of the files it includes apply

#### Scenario: An included file can't be fetched
- **WHEN** a list's newer copy includes a file whose download fails
- **THEN** Clair keeps the whole copy it had, and tries again later

### Requirement: Pop-ups a list blocks
When a page opens a window or tab whose address a list that is on blocks as a pop-up (`$popup`, `$all`), Clair SHALL NOT open it, whether or not a click asked for it. When the window opens blank or elsewhere and then goes to such an address before it has shown a page, Clair SHALL close it. A rule that doesn't name pop-ups SHALL NOT stop a window. A page on an excluded site MAY open any window, and one the user opens themselves, as with Cmd+click, SHALL open.

#### Scenario: An ad tab from a click
- **WHEN** EasyList is on and a click on a page opens a tab at an address EasyList blocks as a pop-up
- **THEN** no tab opens, and the page stays as it is

#### Scenario: A redirect to the ad
- **WHEN** a click opens a tab at an address no list blocks, which redirects to one a list blocks as a pop-up
- **THEN** the tab closes, and the tab that opened it is active again

#### Scenario: A blank window
- **WHEN** a page opens a blank window and then sends it to an address a list blocks as a pop-up
- **THEN** the window closes

#### Scenario: A link to a site lists block elsewhere
- **WHEN** a list blocks a host's requests with a rule that doesn't name pop-ups, and the user clicks a link to that host that opens in a new tab
- **THEN** the tab opens

#### Scenario: Cmd+click
- **WHEN** the user Cmd+clicks a link to an address a list blocks as a pop-up
- **THEN** the tab opens

### Requirement: Trusted scriptlets
Clair SHALL run the scriptlets uBlock Origin keeps for trusted lists, such as those that set a cookie or click a button for the user, only for uBlock's own lists. The scriptlets SHALL be the ones in the app: a list SHALL only name them, never bring its own.

#### Scenario: uBlock's cookie list
- **WHEN** "uBlock – Cookie Notices" is on and has a rule that sets a site's consent cookie
- **THEN** the cookie is set when a page of the site loads

#### Scenario: Another list
- **WHEN** EasyList Germany is on and has a rule that names a trusted scriptlet
- **THEN** the scriptlet doesn't run, and the list's other rules apply

### Requirement: Where blocking applies
Blocking SHALL apply to `http`, `https`, `ws` and `wss` requests made by web pages and their frames and workers, the page a frame loads among them, in every profile and in incognito windows. Clair SHALL NOT block the page a tab navigates to, a request an extension makes for itself, a `chrome:`, `devtools:` or extension page, or a request Clair makes itself, such as an update check or a list download.

#### Scenario: Incognito
- **WHEN** EasyList is on and an incognito window loads a page with a request EasyList blocks
- **THEN** the request is blocked

#### Scenario: An ad's frame
- **WHEN** EasyList is on and a page embeds a frame whose address EasyList blocks
- **THEN** the frame's page isn't requested, and no error page shows in its place

#### Scenario: A worker's WebSocket
- **WHEN** a list that is on blocks a host and a page's shared worker opens a WebSocket to it
- **THEN** the connection fails

#### Scenario: Navigating to a blocked host
- **WHEN** the user types the address of a host a list blocks and presses Return
- **THEN** the page loads

#### Scenario: An extension's own request
- **WHEN** an extension's service worker fetches a URL a list blocks
- **THEN** the request loads

### Requirement: Blocking is off on excluded sites
Clair SHALL keep a list of excluded sites. On a page whose site is excluded, Clair SHALL apply no list, to the page or to its frames, whatever their own sites. A site is a page's registrable domain, so excluding `example.com` covers `news.example.com`, or its host when it has none, as `localhost` or an IP address. The list SHALL be one for the whole app and kept across launches.

#### Scenario: An excluded site
- **WHEN** `example.com` is excluded and `news.example.com` loads a request EasyList blocks
- **THEN** the request loads

#### Scenario: An excluded site in a frame
- **WHEN** `example.com` is excluded and a page on `other.test` embeds a frame from `example.com`
- **THEN** blocking applies to the page and to the frame

#### Scenario: A host with no registrable domain
- **WHEN** a page on `http://localhost:8765/` is excluded
- **THEN** `localhost` is excluded on every port, and no other host is

#### Scenario: A site with a service worker
- **WHEN** a page's requests go through its site's service worker, and the user excludes the site and reloads the page
- **THEN** none of them is blocked

#### Scenario: Another site's open page
- **WHEN** a page of `other.test` is open with elements hidden and the user excludes `example.com`
- **THEN** the page of `other.test` goes on hiding what its lists hide

#### Scenario: From an incognito window
- **WHEN** the user excludes a site from an incognito window
- **THEN** it's excluded in every window, and stays so after the incognito window closes

#### Scenario: Another profile
- **WHEN** a site is excluded in a window of one profile
- **THEN** it's excluded in every other profile's windows too

### Requirement: Categories and their lists
Clair SHALL offer a fixed catalog of lists in four sections: Ad Blockers (EasyList, uBlock - Ads, uBlock - Unbreak, uBlock - Quick fixes), Trackers (EasyPrivacy, uBlock - Privacy), Cookie Banners (EasyList - Cookie Notices, uBlock – Cookie Notices), and Regional Ad Blockers (Arc's 35). Each list SHALL be on or off, the same for the whole app and kept across launches. A list's name SHALL be its publisher's, shown untranslated.

#### Scenario: The catalog
- **WHEN** the lists are shown
- **THEN** each of the four sections shows its lists in the catalog's order, EasyList first

#### Scenario: Kept across launches
- **WHEN** the user turns EasyList Germany on and relaunches Clair
- **THEN** EasyList Germany is on

### Requirement: A category is on while one of its lists is
"Block ads" SHALL be on when at least one list of Ad Blockers or Regional Ad Blockers is on, "Block trackers" when at least one Trackers list is on, and "Block cookie banners" when at least one Cookie Banners list is on, and off otherwise. Clair SHALL store only which lists are on; a category's state SHALL always follow from them.

#### Scenario: The last list of a category
- **WHEN** EasyPrivacy is the only Trackers list on and the user turns it off
- **THEN** "Block trackers" is off

#### Scenario: One list of a category
- **WHEN** no Cookie Banners list is on and the user turns "uBlock – Cookie Notices" on
- **THEN** "Block cookie banners" is on, and "EasyList - Cookie Notices" stays off

#### Scenario: A regional list alone
- **WHEN** no Ad Blockers or regional list is on and the user turns EasyList Germany on
- **THEN** "Block ads" is on, and every Ad Blockers list stays off

### Requirement: Switching a category
Turning "Block trackers" or "Block cookie banners" on SHALL turn every list of its section on, and turning it off SHALL turn them all off. Turning "Block ads" on SHALL turn on every Ad Blockers list and every regional list for the Mac's locale ("Regional lists for a locale"), and leave the other regional lists as they are; turning it off SHALL turn every Ad Blockers list and every regional list off. Clair SHALL NOT remember which lists were on before a switch.

#### Scenario: Turning trackers on
- **WHEN** "Block trackers" is off and the user turns it on
- **THEN** EasyPrivacy and uBlock - Privacy are on

#### Scenario: Turning ads off with a regional list on
- **WHEN** EasyList and EasyList Germany are on and the user turns "Block ads" off
- **THEN** every Ad Blockers list and EasyList Germany are off

#### Scenario: Turning ads back on
- **WHEN** the user then turns "Block ads" on again
- **THEN** every Ad Blockers list is on, and EasyList Germany is on only if it's one for the Mac's locale

#### Scenario: A list turned off by hand, then the switch
- **WHEN** the user turns uBlock - Unbreak off, turns "Block ads" off, and turns it on again
- **THEN** uBlock - Unbreak is on

#### Scenario: Turning ads on where a regional list fits
- **WHEN** the Mac's region is Germany, every list is off, and the user turns "Block ads" on in Settings
- **THEN** every Ad Blockers list and EasyList Germany are on, and no other regional list is

### Requirement: Regional lists for a locale
The regional lists for the Mac's locale SHALL be those that cover the region set in System Settings or the first of its preferred languages, every one that does, and none when no list covers either. Clair SHALL take both from the Mac's settings alone, and SHALL NOT look up where the Mac is.

#### Scenario: By region
- **WHEN** the Mac is in English with the region Germany
- **THEN** the locale's list is EasyList Germany

#### Scenario: By language
- **WHEN** the Mac is in Korean with the region United States
- **THEN** the locale's list is List-KR

#### Scenario: Several lists
- **WHEN** the Mac is in English with the region Belgium
- **THEN** the locale's lists are AdGuard Français and AdGuard Dutch

#### Scenario: None
- **WHEN** the Mac is in English with the region United Kingdom
- **THEN** the locale has no regional list

#### Scenario: Ukraine
- **WHEN** the Mac is in Ukrainian with the region Ukraine
- **THEN** the locale has no regional list, and RU AdList stays off

### Requirement: Ads and trackers blocked by default
When the user has never chosen, every Ad Blockers list and every Trackers list SHALL be on, and every Cookie Banners list and regional list off, except the regional lists onboarding turned on (`onboarding`, "The locale's regional lists"), which SHALL stay on across launches. That SHALL hold for a new data folder and for one made by a Clair without content blocking. Once the user has changed a list or a category, Clair SHALL keep what they chose, including nothing on.

#### Scenario: A new user
- **WHEN** Clair launches on a new data folder
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: An existing user after an update
- **WHEN** a user of a Clair without content blocking updates and launches
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: Everything turned off
- **WHEN** the user turns all three categories off and relaunches Clair
- **THEN** all three are off

#### Scenario: A regional list from onboarding
- **WHEN** onboarding turned EasyList Germany on, the user changed nothing, and Clair relaunches
- **THEN** EasyList Germany is on with the default lists

#### Scenario: An existing user in Germany
- **WHEN** a user who never chose a list, on a Mac whose region is Germany, updates and launches without onboarding
- **THEN** every regional list is off

### Requirement: A change applies to pages loaded afterwards
Turning a list on or off, or excluding a site, SHALL apply to every page loaded from then on, in every window, without relaunching Clair. Clair SHALL NOT reload the pages already open, except as `site-control-center` says for its switch. What a page that loaded with blocking on requests or adds later MAY be filtered by the lists that are on by then. A list's own update SHALL NOT end the filtering of a page already open.

#### Scenario: Turning ads off
- **WHEN** the user turns "Block ads" off and reloads a page whose ads were blocked
- **THEN** the page loads its ads

#### Scenario: Reloading at once
- **WHEN** the user turns EasyList off, leaves EasyPrivacy on, and reloads a page at once
- **THEN** nothing EasyList names is blocked, even if Clair is still making its lists ready

#### Scenario: Pages already open
- **WHEN** the user turns "Block ads" on while a page with ads shows
- **THEN** the page stays as it is until it's reloaded

#### Scenario: An open page that adds elements later
- **WHEN** a page loads with every category off, the user turns "Block ads" on, and the page then adds an element a list hides
- **THEN** the element shows, until the page is reloaded

### Requirement: Blocking never holds a page back
A page SHALL NOT wait for Clair's lists to be read or downloaded. While the lists that are on are still being read at launch, or a list that was just turned on is still downloading, requests SHALL load unfiltered by the lists that aren't ready. A list that can't be read or parsed SHALL block nothing and SHALL NOT stop the other lists.

#### Scenario: A page restored at launch
- **WHEN** Clair launches and restores a tab before its lists are ready
- **THEN** the tab loads without waiting, and pages loaded once the lists are ready are filtered

#### Scenario: A list updated while browsing
- **WHEN** a list's newer copy arrives while pages load
- **THEN** requests are answered from the lists Clair had until the new copy is ready, without waiting for it

#### Scenario: A damaged list
- **WHEN** a downloaded list's file can't be read
- **THEN** the other lists that are on still block, and Clair downloads the damaged one again at its next check

### Requirement: Lists come from their publishers
Clair SHALL download each list that is on from its publisher's address, over HTTPS only, and SHALL download no list that is off. A list turned on for the first time SHALL be downloaded at once. Clair SHALL keep downloaded lists in its data folder, so they survive a relaunch and an update.

#### Scenario: Turning a list on
- **WHEN** the user turns EasyList Germany on for the first time
- **THEN** Clair downloads it from its publisher, and it blocks on pages loaded once it's ready

#### Scenario: A list that is off
- **WHEN** Clair has run its list checks for a week with every regional list off
- **THEN** it has made no request for any regional list

#### Scenario: Plain HTTP
- **WHEN** a list's address redirects to an `http:` address
- **THEN** Clair doesn't follow it and keeps the copy it has

### Requirement: EasyList and EasyPrivacy ship with Clair
Clair SHALL carry a copy of EasyList and of EasyPrivacy in its app, and SHALL use it until it has downloaded a newer one, so those two lists block from the first launch, with or without a network, as soon as Clair has read them ("Blocking never holds a page back").

#### Scenario: A new user before any download
- **WHEN** a new user, with no network, loads a page with a request EasyList blocks, once Clair has read its lists at that first launch
- **THEN** the request is blocked

#### Scenario: A page loaded before the lists are read
- **WHEN** a new user's first page loads while Clair is still reading the app's copies
- **THEN** the page loads unfiltered and without waiting

#### Scenario: A newer copy
- **WHEN** Clair has downloaded EasyList
- **THEN** it uses the downloaded copy, and the app's copy only if the downloaded one is older than the app's

### Requirement: Lists are kept current
Clair SHALL check each list that is on for a newer copy once the list's own expiry has passed, taken from the list's `Expires` line, no sooner than 6 hours and no later than 14 days after the last successful check. A check SHALL send the validator the publisher gave with the copy Clair has, so an unchanged list isn't downloaded again. A failed check SHALL keep the copy Clair has and SHALL be tried again later.

#### Scenario: An expired list
- **WHEN** EasyList's copy says it expires in 4 days and 4 days have passed since Clair got it
- **THEN** Clair checks its publisher for a newer copy

#### Scenario: A list that changes several times a day
- **WHEN** uBlock - Quick fixes says it expires in 12 hours and 12 hours have passed since Clair got it
- **THEN** Clair checks its publisher for a newer copy

#### Scenario: An unchanged list
- **WHEN** the publisher answers that the list hasn't changed
- **THEN** Clair keeps its copy and counts the check as successful

#### Scenario: Offline
- **WHEN** a check fails because there's no network
- **THEN** Clair keeps blocking with the copy it has and checks again later

### Requirement: What a list download sends
A list download SHALL be a plain request for the address of the list or of a file it includes, with the validator of the copy Clair has. It SHALL carry no cookies, no credentials, no referrer and no header that names the user, a profile, the sites visited or the lists chosen beyond the one asked for, and it SHALL store no cookie the answer sets. Clair SHALL send no report of what it blocked to anyone.

#### Scenario: Reading a list download
- **WHEN** a list download is captured
- **THEN** it's a GET over HTTPS for the list's address with Clair's usual user agent and, at most, a conditional header, and nothing this requirement rules out

#### Scenario: An idle first launch
- **WHEN** Clair is launched for the first time with default settings and left idle
- **THEN** besides the requests `chromium-engine` allows, its only requests are for the lists that are on, to their publishers

### Requirement: List downloads can be pointed elsewhere for tests
Clair SHALL make no list download when it's launched with the switch that turns them off, which every test launcher passes unless told not to, and SHALL download from a test server in place of the publishers when given one at launch. Neither SHALL be reachable from Clair's interface.

#### Scenario: A test launch
- **WHEN** the runtime suite launches Clair without naming a list server
- **THEN** Clair makes no request for any list, and the app's copies of EasyList and EasyPrivacy still block

#### Scenario: A test list server
- **WHEN** Clair is launched with a local list server that serves a one-rule EasyList
- **THEN** Clair downloads that list and blocks what its rule blocks
