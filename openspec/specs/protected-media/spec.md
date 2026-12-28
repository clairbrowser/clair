# protected-media Specification

## Purpose

Tells the user when a page needs DRM-protected media, which Clair can't play, and offers to open the page in Safari: which pages count, the message and where it shows, and the setting that turns it off for a site.

## Requirements

### Requirement: Video services known to need protected media
Clair SHALL treat these video services as needing protected media: Netflix (`netflix.com`), Disney+ (`disneyplus.com`), HBO Max (`max.com`, `hbomax.com`), Prime Video (`primevideo.com`), Hulu (`hulu.com`), Apple TV (`tv.apple.com`), Peacock (`peacocktv.com`), Paramount+ (`paramountplus.com`), Crunchyroll (`crunchyroll.com`), JioHotstar (`hotstar.com`, `jiohotstar.com`), Tencent Video (`v.qq.com`) and YouTube TV (`tv.youtube.com`).

#### Scenario: Netflix
- **WHEN** a tab loads `https://www.netflix.com/login`
- **THEN** the page counts as one that needs protected media

#### Scenario: YouTube TV but not YouTube
- **WHEN** one tab loads `https://tv.youtube.com/` and another `https://www.youtube.com/watch?v=abc`
- **THEN** only the first counts as one that needs protected media

### Requirement: Music services known to need protected media
Clair SHALL treat these music services as needing protected media: Spotify (`open.spotify.com`), Apple Music (`music.apple.com`), Tidal (`tidal.com`), Deezer (`www.deezer.com`) and Amazon Music (`music.` followed by one of Amazon's stores, as `music.amazon.com`).

#### Scenario: Spotify's player
- **WHEN** a tab loads `https://open.spotify.com/track/abc`
- **THEN** the page counts as one that needs protected media

#### Scenario: Spotify's sign-in
- **WHEN** a tab loads `https://accounts.spotify.com/login`
- **THEN** the page doesn't count, since only the player is listed

### Requirement: Prime Video on Amazon's stores
Clair SHALL treat the pages under `/gp/video` on each of Amazon's stores as needing protected media. The stores are `amazon.com`, `amazon.co.uk`, `amazon.de`, `amazon.fr`, `amazon.it`, `amazon.es`, `amazon.ca`, `amazon.co.jp`, `amazon.com.au`, `amazon.in`, `amazon.com.mx` and `amazon.com.br`.

#### Scenario: A video page on a store
- **WHEN** a tab loads `https://www.amazon.de/gp/video/storefront`
- **THEN** the page counts as one that needs protected media

#### Scenario: The rest of the store
- **WHEN** a tab loads `https://www.amazon.de/dp/B000000000`
- **THEN** the page doesn't count

### Requirement: Matching a page to a known service
An `http` or `https` page SHALL match a listed host when its host is that host or ends with a dot followed by it, whatever its port. An entry with a path SHALL also need the page's path to be that path or to continue it after a `/`. No other page SHALL match.

#### Scenario: A subdomain
- **WHEN** a tab loads `https://www.disneyplus.com/home`
- **THEN** it matches `disneyplus.com`

#### Scenario: A host that only starts the same
- **WHEN** a tab loads `https://netflix.com.example.org/`
- **THEN** it matches nothing

#### Scenario: A path that only starts the same
- **WHEN** a tab loads `https://www.amazon.com/gp/videogames`
- **THEN** it matches nothing

### Requirement: Message on arriving at a known service
When the active tab's page comes to match a known service that the page before it in that tab didn't match, Clair SHALL show the protected media message once the page starts to load. A tab that arrives while it isn't the active one SHALL show the message when it first becomes active. Clair SHALL NOT show it again while the tab stays on that service, however it was closed.

#### Scenario: Opening Netflix
- **WHEN** the user opens `https://www.netflix.com/` in a new tab
- **THEN** the message shows without the user signing in or pressing play

#### Scenario: Moving within the service
- **WHEN** the user closed the message on `https://www.netflix.com/login` and signs in, which loads `https://www.netflix.com/browse`
- **THEN** no message shows

#### Scenario: Coming back
- **WHEN** the user closed the message on Netflix, loads `https://example.com/` in that tab and then `https://www.netflix.com/` again
- **THEN** the message shows again

#### Scenario: A link opened in the background
- **WHEN** a link to `https://open.spotify.com/` opens in a tab that isn't active, and the user later selects that tab
- **THEN** the message shows when the tab is selected, and not before

### Requirement: Message when another page tries to play protected media
On a page that matches no known service, Clair SHALL show the message when a frame of the page asks for the Widevine key system within 5 seconds of the user clicking or pressing a key in the page, and the tab plays no media during the 5 seconds after it asked. Clair SHALL show it at most once for a page, until the tab loads a page of another site.

#### Scenario: Pressing play on a protected video
- **WHEN** the user presses play on an unlisted page, the page asks for Widevine, and nothing has started playing 5 seconds later
- **THEN** the message shows

#### Scenario: A page that asks as it loads
- **WHEN** an unlisted page asks for Widevine while loading, before the user has clicked or pressed a key in it
- **THEN** no message shows

#### Scenario: A page that asks and plays anyway
- **WHEN** the user presses play, the page asks for Widevine, and unprotected media starts playing 2 seconds later
- **THEN** no message shows

#### Scenario: Asking again
- **WHEN** the message showed on a page and was closed, and the user presses play again
- **THEN** no message shows

### Requirement: The message's balloon
The message SHALL be a balloon attached below the site-controls button of the tab's page, with its arrow pointing at the button. It SHALL show the title "Can't play protected media", the text "Clair can't play copyright-protected video or audio on this page. Open it in Safari instead.", and a row of two raised buttons, as Arc's Site Control Center has: "Open in Safari", which fills the row, and at its trailing end one with the Copy URL icon, whose tooltip and VoiceOver label are "Copy Link".

#### Scenario: What it shows
- **WHEN** the message shows while the toolbar is shown
- **THEN** a balloon hangs from the toolbar's site-controls button with the title, the text, "Open in Safari" and the copy-link button

#### Scenario: The toolbar is hidden
- **WHEN** the message shows while the toolbar is hidden and the sidebar is shown
- **THEN** the sidebar's site-controls button shows, wherever the pointer is, and the balloon hangs from it for as long as it's open

### Requirement: The balloon's motion
The balloon SHALL open and close with the Site Control Center's motion (`site-control-center`), and with Reduce Motion on, it SHALL show and go at once.

#### Scenario: Opening and closing
- **WHEN** the balloon opens, and the user then clicks the page
- **THEN** it fades in growing from its arrow's tip, and fades out shrinking back there

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the balloon opens
- **THEN** it shows at once, without a fade or a change of size

### Requirement: The keyboard in the balloon
The balloon SHALL take the keyboard as the Site Control Center does (`site-control-center`): it opens with no control focused, and Tab goes through its two buttons.

#### Scenario: Opening and Tab
- **WHEN** keyboard navigation is on, the balloon opens and the user presses Tab
- **THEN** no focus ring shows until Tab is pressed, and then one shows on "Open in Safari"

### Requirement: Closing the balloon
The balloon SHALL stay until the user clicks outside it, presses Esc or chooses one of its buttons. It SHALL also close when the Site Control Center opens, when another tab becomes the active one, when the tab leaves the page's site, and when its site-controls button stops showing. It SHALL NOT close after a time.

#### Scenario: Left alone
- **WHEN** the balloon shows and the user does nothing for a minute
- **THEN** it still shows

#### Scenario: Clicking the page
- **WHEN** the balloon shows and the user clicks the page
- **THEN** it closes

#### Scenario: Opening the Site Control Center
- **WHEN** the balloon shows and the user clicks the site-controls button
- **THEN** the balloon closes and the Site Control Center opens

### Requirement: The message without a site-controls button
When the tab's page has no site-controls button that can show, as with the toolbar and the sidebar both hidden or the page in full screen, the message SHALL show as Clair's notice in the page's corner instead: "Can't play protected media" with a button "Open in Safari".

#### Scenario: Toolbar and sidebar hidden
- **WHEN** the toolbar and the sidebar are hidden and the user opens `https://www.netflix.com/`
- **THEN** the corner notice shows "Can't play protected media" with "Open in Safari", and no balloon shows

### Requirement: The corner notice waits for an answer
The corner notice SHALL stay until the user presses its button or its close button, or sends it away, or another notice takes its place (`browser-window`). It SHALL go, as the balloon does, when the tab's page goes to another site, another tab becomes the active one, or the site's setting is turned off.

#### Scenario: Waiting for an answer
- **WHEN** the corner notice shows and the user does nothing for a minute
- **THEN** it still shows, with a close button that closes it

#### Scenario: Another tab
- **WHEN** the corner notice shows and the user selects another tab
- **THEN** the notice leaves

### Requirement: Open in Safari
"Open in Safari", in the balloon and in the corner notice, SHALL open the address the tab's page has at that moment in Safari, bring Safari forward and close the message. Clair's tab SHALL stay open and unchanged. From an incognito window the page SHALL open in Safari as from any other window: Clair SHALL NOT try to open a private Safari window.

#### Scenario: From the balloon
- **WHEN** the balloon shows on `https://www.netflix.com/watch/1` and the user clicks "Open in Safari"
- **THEN** Safari comes forward showing `https://www.netflix.com/watch/1`, the balloon closes, and Clair's tab still shows the page

### Requirement: Copy Link
The balloon's copy-link button SHALL copy the page's address as Clair's Copy URL does, close the balloon and show the notice Copy URL shows.

#### Scenario: Copying
- **WHEN** the balloon shows on `https://open.spotify.com/track/abc` and the user clicks the copy-link button
- **THEN** the pasteboard holds `https://open.spotify.com/track/abc`, the balloon closes, and the "Copied Current URL" notice shows

### Requirement: The message can be turned off for a site
Clair SHALL keep, for each site, whether the message may show there, on by default. A site is a page's registrable domain, or its host when it has none. While a site's setting is off, Clair SHALL show neither the balloon nor the corner notice on its pages. The setting SHALL be the same in every profile and window, and SHALL be kept when Clair quits.

#### Scenario: Turned off
- **WHEN** the setting for `netflix.com` is off and the user opens `https://www.netflix.com/`
- **THEN** no message shows

#### Scenario: Another site
- **WHEN** the setting for `netflix.com` is off and the user opens `https://www.disneyplus.com/`
- **THEN** the message shows

#### Scenario: After a relaunch
- **WHEN** the setting for `spotify.com` was turned off, and Clair is quit and opened again
- **THEN** opening `https://open.spotify.com/` shows no message
