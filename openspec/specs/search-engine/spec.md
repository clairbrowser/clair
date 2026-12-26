# search-engine Specification

## Purpose

Defines a profile's default search engine, search suggestions and site searches: what a profile searches with, which sites it can search from the start, what searches and suggestion requests send, and how the user changes each.

## Requirements

### Requirement: Google is the default search engine
A new profile's default search engine SHALL be Google, in every country, and Clair SHALL NOT show Chromium's search engine choice screen. A search SHALL open `https://www.google.com/search` with the query in its `q` parameter, without Chromium's tracking, experiment or client parameters. The New Tab page and a window with no tab (`spaces`) SHALL show Clair's own logo and shortcuts (`new-tab-page`), whatever the default search engine, with no Google logo, search box, Lens or voice search.

#### Scenario: Searching from the command bar
- **WHEN** a new profile's user types `clair browser` in the command bar and presses Return
- **THEN** the tab opens `https://www.google.com/search?q=clair+browser`, and the address has no `rlz`, `aqs`, `sourceid`, `client` or `gs_lcrp` parameter

#### Scenario: A country with a choice screen
- **WHEN** Clair starts with a new profile in a country where Chromium shows its search engine choice screen, such as Germany
- **THEN** no choice screen appears and Google is the default search engine

#### Scenario: Site search keyword
- **WHEN** the user types `google.com`, presses Tab, types `Arc` and presses Return
- **THEN** Google's results page for "Arc" opens

#### Scenario: New Tab page
- **WHEN** a new profile's window shows no tab, or a tab opened on `chrome://newtab`
- **THEN** it shows Clair's logo and shortcuts, with no Google logo or search box

#### Scenario: New Tab page with another search engine
- **WHEN** the user makes DuckDuckGo the default search engine and opens a new window
- **THEN** it shows the same logo and shortcuts as with Google

### Requirement: Search suggestions on by default
A new profile SHALL have search suggestions turned on. While the user types a query, the command bar SHALL include the default engine's suggestions among its rows. No suggestion request SHALL be sent before the user types, including when the command bar opens holding the current page's address.

#### Scenario: Suggestions as the user types
- **WHEN** a new profile's user types `weather` in the command bar
- **THEN** one or more rows are searches that Google suggested, besides the row searching for exactly `weather`

#### Scenario: Opening the command bar
- **WHEN** the user presses Cmd+T, or Cmd+L on a page, and types nothing
- **THEN** no request is sent to the search engine

### Requirement: What a suggestion request sends
A suggestion request to Google SHALL go over HTTPS to `www.google.com/complete/search`. Its address SHALL hold only the query and a fixed client name, with no address of the current page, cursor position, session token or experiment parameters. It SHALL carry the profile's own google.com cookies, as Chrome's do, and SHALL NOT save cookies from the response.

#### Scenario: A captured suggestion request
- **WHEN** a suggestion request is captured while the user types `weath`
- **THEN** its URL is `https://www.google.com/complete/search` with only `client` and `q=weath` in its query

### Requirement: Changing the search engine and suggestions
The user SHALL be able to choose another default engine and to turn search suggestions off, per profile, in Chromium's settings. With suggestions off, the command bar SHALL send no suggestion requests.

#### Scenario: Choosing another engine
- **WHEN** the user makes DuckDuckGo the default in `chrome://settings/search` and searches `clair browser` from the command bar
- **THEN** DuckDuckGo's results page for "clair browser" opens

#### Scenario: Turning suggestions off
- **WHEN** the user turns off "Improve search suggestions" in `chrome://settings/googleServices` and types `weather` in the command bar
- **THEN** no request goes to `www.google.com/complete/search`, and no row is a suggestion from Google

### Requirement: Site searches in every profile
Every profile, new or existing, SHALL have the same 17 active site searches of well-known sites, each under its keyword, without the user visiting a site or activating it.

#### Scenario: The sites
- **WHEN** a new profile's search engines are listed on a Mac set to the United States and English
- **THEN** the active site searches are Google Drive (`drive.google.com`), Gmail (`mail.google.com`), Google Maps (`maps.google.com`), Google Calendar (`calendar.google.com`), Google Docs (`docs.google.com`), Dropbox (`dropbox.com`), Amazon (`amazon.com`), GitHub (`github.com`), Figma (`figma.com`), X (`x.com`), YouTube (`youtube.com`), Wikipedia (`wikipedia.org`), Reddit (`reddit.com`), SoundCloud (`soundcloud.com`), LinkedIn (`linkedin.com`), Apple Music (`music.apple.com`) and Spotify (`spotify.com`)

#### Scenario: New profile
- **WHEN** a new profile's user, who has never visited YouTube, types `youtube.com`, presses Tab, types `otters` and presses Return
- **THEN** YouTube's results page for "otters" opens

#### Scenario: Profile from an earlier version
- **WHEN** a profile made before Clair had these site searches is first used after the update
- **THEN** it has all of them, active

#### Scenario: Guest window
- **WHEN** the user types `youtube.com` in a guest window's command bar
- **THEN** "Search YouTube" is offered

### Requirement: Amazon's site search is the local store
The Amazon site search SHALL be the store of the Mac's region when Clair adds it, with the store's host as its keyword, or `amazon.com` for a region without a store. A later change of region SHALL NOT change it.

#### Scenario: A region with a store
- **WHEN** a new profile is made on a Mac whose region is Germany, and the user types `ama`, presses Tab, types `otter` and presses Return
- **THEN** the results open on `www.amazon.de`, and the entry's keyword is `amazon.de`

#### Scenario: A region without a store
- **WHEN** a new profile is made on a Mac whose region is Norway
- **THEN** its Amazon site search is `amazon.com`

#### Scenario: The region changes later
- **WHEN** a profile has `amazon.com`, and the user changes the Mac's region to Germany and relaunches Clair
- **THEN** the profile still has `amazon.com`, and no second Amazon

### Requirement: Wikipedia's site search is in the user's language
The Wikipedia site search SHALL search the edition in the Mac's first preferred language when Clair adds it, or the English one for a language Clair has no edition for. Its keyword SHALL be `wikipedia.org` in every language. A later change of language SHALL NOT change it.

#### Scenario: Another language
- **WHEN** a new profile is made on a Mac whose first language is German, and the user types `wiki`, presses Tab, types `Otter` and presses Return
- **THEN** the search opens on `de.wikipedia.org`

#### Scenario: Language and region differ
- **WHEN** a new profile is made on a Mac set to English and Germany
- **THEN** Wikipedia searches `en.wikipedia.org`, and Amazon is `amazon.de`

### Requirement: Site searches are the user's to change
The site searches SHALL be entries of the profile's search engines in Chromium's settings, which the user can edit, deactivate and remove as any other. The command bar SHALL offer only what that list holds as active. Clair SHALL add each site once per profile: one the user edited, deactivated or removed SHALL stay so across relaunches and updates.

#### Scenario: Listed in settings
- **WHEN** a new profile's user opens `chrome://settings/searchEngines`
- **THEN** the 17 sites are listed under "Site search" as active shortcuts, not under inactive ones

#### Scenario: A launch that can't store them
- **WHEN** Clair can't open the profile's search engine database on the launch that adds the sites, and can on the next one
- **THEN** the profile has all of them after that next launch

#### Scenario: Removing a site
- **WHEN** the user removes YouTube there, quits and reopens Clair, and types `youtube.com`
- **THEN** "Search YouTube" isn't offered, and YouTube isn't among the active shortcuts

#### Scenario: Deactivating a site
- **WHEN** the user deactivates Reddit there and relaunches Clair
- **THEN** Reddit is still inactive, and the command bar doesn't offer it

#### Scenario: Changing a site's address
- **WHEN** the user changes GitHub's URL there to `https://github.com/search?type=code&q=%s`, relaunches Clair and searches GitHub from the command bar
- **THEN** the results open at that address

### Requirement: Sites added by a later version
When an update of Clair adds sites to its list, every existing profile SHALL get the new sites, and only those: a site it was given before SHALL NOT be added again.

#### Scenario: An update adds a site
- **WHEN** the user has removed YouTube from a profile, and an update of Clair adds one site to the list
- **THEN** the profile has the new site, active, and still doesn't have YouTube

### Requirement: The profile's own entries win
When Clair adds the site searches, an entry the user added, edited, activated or deactivated under a site's keyword SHALL stay as it is, and Clair SHALL NOT add its own beside it. An entry Chromium collected by itself under that keyword, which the user never touched, SHALL be replaced by Clair's.

#### Scenario: The user's own entry
- **WHEN** a profile from an earlier version has a search engine the user added with the keyword `github.com` and an address of their own
- **THEN** after the update `github.com` still searches that address, and is listed once

#### Scenario: Deactivated before the update
- **WHEN** a profile from an earlier version has a `reddit.com` entry the user deactivated
- **THEN** it's still inactive after the update

#### Scenario: Collected by Chromium
- **WHEN** a profile from an earlier version has `youtube.com` as an inactive shortcut because the user once searched there
- **THEN** after the update YouTube is listed once, as active

### Requirement: Other sites stay inactive until activated
A site search that Chromium collects by itself as the user searches a site SHALL stay inactive, and the command bar SHALL NOT offer it, until the user activates it in Chromium's settings.

#### Scenario: A collected site
- **WHEN** the user searches on a site that isn't one of Clair's, so Chromium adds it to the inactive shortcuts, and then types its keyword in the command bar
- **THEN** no search of that site is offered

### Requirement: Adding site searches sends nothing
Adding the site searches, listing them and offering one in the command bar SHALL send no request to the sites, for an icon or anything else. Clair SHALL contact a site only when the user opens it or searches it.

#### Scenario: Offering a site never visited
- **WHEN** a new profile's user types `wiki` and "Search Wikipedia" is offered
- **THEN** no request has gone to Wikipedia
