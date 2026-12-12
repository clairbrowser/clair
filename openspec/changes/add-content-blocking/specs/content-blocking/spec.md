# Spec Delta

## Purpose

Clair's built-in blocking of ads, trackers and cookie banners: what it blocks and where, the categories and the filter lists behind them, the switch rule that ties them, the sites it leaves alone, and how the lists are downloaded and kept current.

## ADDED Requirements

### Requirement: Blocking by filter lists
Clair SHALL apply the filter lists that are on to the pages it shows: it SHALL block the requests a list blocks, hide the page elements a list hides, and run the scriptlets and redirects a list asks for, as uBlock Origin does with the same list. With no list on, Clair SHALL change nothing a page loads or shows.

#### Scenario: A blocked request
- **WHEN** EasyList is on and a page asks for a script from a host EasyList blocks
- **THEN** the request never leaves Clair, and the rest of the page loads

#### Scenario: A hidden element
- **WHEN** a list that is on hides elements of class `ad-banner` on every site, and a page has one
- **THEN** the element takes no room on the page

#### Scenario: A list's exception
- **WHEN** one list that is on blocks a request and another that is on has an exception rule for it
- **THEN** the request loads

#### Scenario: Nothing on
- **WHEN** no list is on
- **THEN** every page loads as it does in the same ungoogled-chromium release

### Requirement: Where blocking applies
Blocking SHALL apply to `http`, `https`, `ws` and `wss` requests made by web pages and their frames and workers, in every profile and in incognito windows. Clair SHALL NOT block the page the user navigates to, a request an extension makes for itself, a `chrome:`, `devtools:` or extension page, or a request Clair makes itself, such as an update check or a list download.

#### Scenario: Incognito
- **WHEN** EasyList is on and an incognito window loads a page with a request EasyList blocks
- **THEN** the request is blocked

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

#### Scenario: Another profile
- **WHEN** a site is excluded in a window of one profile
- **THEN** it's excluded in every other profile's windows too

### Requirement: Categories and their lists
Clair SHALL offer a fixed catalog of lists in four sections: Ad Blockers (EasyList, uBlock - Ads, uBlock - Unbreak), Trackers (EasyPrivacy, uBlock - Privacy), Cookie Banners (EasyList - Cookie Notices, uBlock – Cookie Notices), and Regional Ad Blockers (the regional lists Arc offers). Each list SHALL be on or off, the same for the whole app and kept across launches. A list's name SHALL be its publisher's, shown untranslated.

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
- **THEN** "Block ads" is on, and EasyList, uBlock - Ads and uBlock - Unbreak stay off

### Requirement: Switching a category
Turning "Block trackers" or "Block cookie banners" on SHALL turn every list of its section on, and turning it off SHALL turn them all off. Turning "Block ads" on SHALL turn every Ad Blockers list on and leave the regional lists as they are; turning it off SHALL turn every Ad Blockers list and every regional list off. Clair SHALL NOT remember which lists were on before a switch.

#### Scenario: Turning trackers on
- **WHEN** "Block trackers" is off and the user turns it on
- **THEN** EasyPrivacy and uBlock - Privacy are on

#### Scenario: Turning ads off with a regional list on
- **WHEN** EasyList and EasyList Germany are on and the user turns "Block ads" off
- **THEN** every Ad Blockers list and EasyList Germany are off

#### Scenario: Turning ads back on
- **WHEN** the user then turns "Block ads" on again
- **THEN** EasyList, uBlock - Ads and uBlock - Unbreak are on, and EasyList Germany stays off

#### Scenario: A list turned off by hand, then the switch
- **WHEN** the user turns uBlock - Unbreak off, turns "Block ads" off, and turns it on again
- **THEN** uBlock - Unbreak is on

### Requirement: Ads and trackers blocked by default
When the user has never chosen, every Ad Blockers list and every Trackers list SHALL be on, and every Cookie Banners list and regional list off. That SHALL hold for a new data folder and for one made by a Clair without content blocking. Once the user has changed a list or a category, Clair SHALL keep what they chose, including nothing on.

#### Scenario: A new user
- **WHEN** Clair launches on a new data folder
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: An existing user after an update
- **WHEN** a user of a Clair without content blocking updates and launches
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: Everything turned off
- **WHEN** the user turns all three categories off and relaunches Clair
- **THEN** all three are off

### Requirement: A change applies to pages loaded afterwards
Turning a list on or off, or excluding a site, SHALL apply to every page loaded from then on, in every window, without relaunching Clair. Clair SHALL NOT reload the pages already open, except as `site-control-center` says for its switch.

#### Scenario: Turning ads off
- **WHEN** the user turns "Block ads" off and reloads a page whose ads were blocked
- **THEN** the page loads its ads

#### Scenario: Pages already open
- **WHEN** the user turns "Block ads" on while a page with ads shows
- **THEN** the page stays as it is until it's reloaded

#### Scenario: An open page that adds elements later
- **WHEN** the user turns "Block ads" on while a page shows, and the page then adds an element a list hides
- **THEN** the element shows, until the page is reloaded

### Requirement: Blocking never holds a page back
A page SHALL NOT wait on Clair's lists. While the lists that are on are still being read at launch, or a list that was just turned on is still downloading, requests SHALL load unfiltered by the lists that aren't ready. A list that can't be read or parsed SHALL block nothing and SHALL NOT stop the other lists.

#### Scenario: A page restored at launch
- **WHEN** Clair launches and restores a tab before its lists are ready
- **THEN** the tab loads without waiting, and pages loaded once the lists are ready are filtered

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
Clair SHALL check each list that is on for a newer copy once the list's own expiry has passed, taken from the list's `Expires` line, no sooner than a day and no later than 14 days after the last successful check. A check SHALL send the validator the publisher gave with the copy Clair has, so an unchanged list isn't downloaded again. A failed check SHALL keep the copy Clair has and SHALL be tried again later.

#### Scenario: An expired list
- **WHEN** EasyList's copy says it expires in 4 days and 4 days have passed since Clair got it
- **THEN** Clair checks its publisher for a newer copy

#### Scenario: An unchanged list
- **WHEN** the publisher answers that the list hasn't changed
- **THEN** Clair keeps its copy and counts the check as successful

#### Scenario: Offline
- **WHEN** a check fails because there's no network
- **THEN** Clair keeps blocking with the copy it has and checks again later

### Requirement: What a list download sends
A list download SHALL be a plain request for the list's address, with the validator of the copy Clair has. It SHALL carry no cookies, no credentials, no referrer and no header that names the user, a profile, the sites visited or the lists chosen beyond the one asked for, and it SHALL store no cookie the answer sets. Clair SHALL send no report of what it blocked to anyone.

#### Scenario: Reading a list download
- **WHEN** a list download is captured
- **THEN** it's a GET over HTTPS for the list's address with Clair's usual user agent and, at most, a conditional header, and nothing this requirement rules out

#### Scenario: An idle first launch
- **WHEN** Clair is launched for the first time with default settings and left idle
- **THEN** besides the requests `chromium-engine` allows, its only requests are for the lists that are on, to their publishers

### Requirement: List downloads can be pointed elsewhere for tests
Clair SHALL make no list download when it's launched with the switch that turns them off, which every test launcher passes, and SHALL download from a test server in place of the publishers when given one at launch. Neither SHALL be reachable from Clair's interface.

#### Scenario: A test launch
- **WHEN** the runtime suite launches Clair without naming a list server
- **THEN** Clair makes no request for any list, and the app's copies of EasyList and EasyPrivacy still block

#### Scenario: A test list server
- **WHEN** Clair is launched with a local list server that serves a one-rule EasyList
- **THEN** Clair downloads that list and blocks what its rule blocks
