# media-player Specification

## Purpose

Lets a user pause, resume, skip and mute what a background tab plays from the sidebar, without going back to the tab, and shows at a glance that a music site is playing.

## Requirements

### Requirement: A player for a tab that plays in the background
A tab whose page plays or has paused media that the page lets the browser control SHALL have a player card in the sidebar of a window (`Which windows show a card`) while it isn't the tab that window shows or a pane of the split it shows, whatever Space the window shows. Audio and video SHALL get the same card. A short sound, such as a notification's, and a page that only uses the microphone or camera SHALL get none.

#### Scenario: Leaving a tab that plays
- **WHEN** a tab plays music and the user selects another tab
- **THEN** the sidebar shows a player card for the music's tab

#### Scenario: The tab that shows
- **WHEN** the user selects the tab that plays
- **THEN** its card goes, and the sidebar shows no card for it while it shows

#### Scenario: A pane of the shown split
- **WHEN** a tab plays in a pane of the split the window shows
- **THEN** the sidebar shows no card for it

#### Scenario: A background video
- **WHEN** a tab plays a video and the user selects another tab
- **THEN** the sidebar shows the same card as for audio, and the video keeps playing in its tab

#### Scenario: Another Space
- **WHEN** a tab plays and the user switches the window to another Space
- **THEN** the card still shows

#### Scenario: A notification sound
- **WHEN** a background tab plays a one-second notification sound
- **THEN** no card shows

#### Scenario: Microphone only
- **WHEN** a background tab uses the microphone and plays nothing
- **THEN** no card shows

### Requirement: Which windows show a card
Every regular window SHALL show the cards of the tabs every regular window holds, of any Space and profile, in the same order. An incognito or guest window SHALL show its own tabs' cards alone, and no other window SHALL show those.

#### Scenario: Another window
- **WHEN** a tab plays in window A, which shows it, and window B is open on any Space
- **THEN** B shows a card for the tab, whose controls act on it, and A shows none

#### Scenario: Another profile
- **WHEN** a tab in a Space of one profile plays and a window shows a Space of another
- **THEN** that window shows the tab's card

#### Scenario: Incognito
- **WHEN** a tab plays in the background of an incognito window and another in that of a regular window
- **THEN** each window shows the card of its own tab alone, and a second incognito window shows neither

### Requirement: When a card goes
A tab's card SHALL stay while its media is paused. It SHALL go when the tab closes, when its page stops offering the media, as by navigating away, and while the tab shows.

#### Scenario: Paused
- **WHEN** the user pauses a background tab's media
- **THEN** its card stays, with the play glyph

#### Scenario: Closed
- **WHEN** a background tab with a card closes
- **THEN** its card goes

#### Scenario: Navigated away
- **WHEN** a background tab with a card navigates to a page without media
- **THEN** its card goes

### Requirement: The card's place
The cards SHALL sit at the bottom of the sidebar, across its width with the inset the update banner has, directly above the update banner when one shows and above the footer otherwise. The tab list SHALL end above them. They SHALL show in incognito and guest windows too, for those windows' tabs.

#### Scenario: No update banner
- **WHEN** a card shows and no update banner does
- **THEN** the card sits directly above the footer, and the tab list ends above the card

#### Scenario: With the update pill
- **WHEN** a card shows while the update pill does
- **THEN** the card sits directly above the pill

#### Scenario: Many tabs
- **WHEN** the tab list has more rows than fit and a card shows
- **THEN** the list scrolls above the card, and no row shows behind it

### Requirement: Room between the tab list and the cards
The tab list SHALL end 8 points above the topmost card, as in Arc. While the list scrolls, the line that marks its end (`sidebar`, `Sidebar footer`) SHALL show there, across the sidebar's width, 8 points clear of the card, and no line SHALL show between the cards and the update banner or the footer below them.

#### Scenario: A list that scrolls behind the card's place
- **WHEN** the window has more tabs than fit above a card
- **THEN** the list's rows end at a line 8 points above the card, with nothing but the sidebar's background between the line and the card

#### Scenario: A list that fits
- **WHEN** the tabs fit above the card
- **THEN** no line shows

#### Scenario: Fanned out or grown
- **WHEN** the list scrolls and the card grows under the pointer or the stack fans out
- **THEN** the line stays 8 points above the topmost card's top edge

#### Scenario: Above the update banner
- **WHEN** the list scrolls while a card and the update pill both show
- **THEN** one line shows, 8 points above the card, and none between the card and the pill

### Requirement: The card's controls
A card at rest SHALL be one row of five controls spread evenly: the tab's favicon, previous track, play or pause, next track, and a mute toggle. In a card wider than 276 points, previous and next SHALL stay 58 points from play or pause, in the card's middle, and the favicon and the mute toggle 22 points from its edges, as in Arc. The controls SHALL keep their places and sizes whatever the page offers.

#### Scenario: At rest
- **WHEN** a card shows for a tab that plays, without the pointer over it
- **THEN** it shows the favicon, previous track, pause, next track and the speaker, in that order, and no title

#### Scenario: The narrowest sidebar
- **WHEN** the sidebar is 164 points wide
- **THEN** the card shows all five controls, none cut off or overlapping

#### Scenario: A wide sidebar
- **WHEN** the sidebar is 392 points wide
- **THEN** previous, play or pause and next stay together in the card's middle, 58 points apart, with the favicon and the mute toggle 22 points from its edges

### Requirement: A card without a favicon
For a tab whose page has no favicon, a card SHALL show a rounded square in the favicon's place, as in Arc: 16 points across with 4-point corners, black at 15 % in Light Mode and white at 15 % in Dark Mode. While such a page loads, the card SHALL show a spinner instead.

#### Scenario: A page without a favicon
- **WHEN** a card shows for a tab whose page has loaded and has no favicon
- **THEN** it shows the square where the favicon would be, and the other controls keep their places

### Requirement: Play and pause
The middle control SHALL show the pause glyph while the tab's media plays and the play glyph while it's paused, and clicking it SHALL pause or resume the media without selecting the tab. Its tooltip SHALL read "Pause" or "Play".

#### Scenario: Pausing
- **WHEN** the user clicks pause on a playing tab's card
- **THEN** the tab's media pauses, the control shows the play glyph, and the selected tab doesn't change

#### Scenario: Resuming
- **WHEN** the user clicks play on a paused tab's card
- **THEN** the tab's media resumes and the control shows the pause glyph

#### Scenario: Paused in the page
- **WHEN** the page pauses its own media, as at the end of a playlist
- **THEN** the card shows the play glyph without a click

### Requirement: Previous and next track
The previous and next controls SHALL ask the page for its previous or next track, with the tooltips "Previous Track" and "Next Track". A control whose action the page doesn't offer SHALL be dimmed, SHALL do nothing and SHALL show no hover.

#### Scenario: A playlist
- **WHEN** the user clicks next track on the card of a music site's tab that offers it
- **THEN** the site plays its next track

#### Scenario: A page without tracks
- **WHEN** a card shows for a page that plays a single audio file
- **THEN** previous and next are dimmed, and clicking either does nothing

#### Scenario: Only next offered
- **WHEN** a page offers a next track and no previous one
- **THEN** next is enabled and previous dimmed

### Requirement: Back to the tab
Clicking the card's favicon SHALL select the card's tab, switching the window to the tab's Space when it shows another. It SHALL do so in the window whose card was clicked, without bringing another window forward; a window that was showing the tab SHALL keep a still of it (`spaces`, `A tab shows in one window at a time`). Its tooltip SHALL read "Back to Tab".

#### Scenario: Back to the tab
- **WHEN** the user clicks the favicon on a card
- **THEN** the card's tab is selected and shows, and its card goes

#### Scenario: A tab in another Space
- **WHEN** the user clicks the favicon on the card of a tab in a Space the window doesn't show
- **THEN** the window switches to that Space and selects the tab

#### Scenario: A tab another window shows
- **WHEN** window A shows a tab that plays and the user clicks the favicon on its card in window B
- **THEN** B switches to the tab's Space and shows the tab, still playing, and A shows a faded still of it and its card

### Requirement: Mute from the card
The card's last control SHALL mute or unmute the tab, as the speaker on its row does, showing a speaker with waves while the tab isn't muted and a crossed-out speaker while it is, with the tooltip "Mute this tab" or "Unmute this tab". Muting SHALL NOT pause the media.

#### Scenario: Muting
- **WHEN** the user clicks the speaker on a card
- **THEN** the tab is muted, the card and the tab's row show it as muted, and the media keeps playing

#### Scenario: Muted from the row
- **WHEN** the user mutes the tab from its row's speaker or menu
- **THEN** the card's control shows the crossed-out speaker

### Requirement: The card under the pointer
While the pointer is over a card, it SHALL grow upward, its bottom edge in place, with a row above the controls holding the tab's title, as its row shows it, and a close button. The title SHALL truncate before the close button. When the pointer leaves, the card SHALL shrink back to its controls.

#### Scenario: Hovering
- **WHEN** the pointer moves onto a card
- **THEN** the card grows upward and shows the tab's title and a close button above the controls, which keep their places

#### Scenario: Leaving
- **WHEN** the pointer leaves the card
- **THEN** the card shrinks back to its row of controls

#### Scenario: A long title
- **WHEN** the tab's title is wider than the card
- **THEN** the title truncates, and the close button stays whole

#### Scenario: A renamed tab
- **WHEN** the user has renamed the tab
- **THEN** the card shows that name

### Requirement: Dismissing a card
The close button SHALL dismiss its card without pausing the media, with the tooltip "Close Mini Player". It SHALL go from every window. A dismissed card SHALL stay away until its tab's media next starts playing after a pause, or until a window has shown the tab and left it again while it plays.

#### Scenario: Dismissing
- **WHEN** the user clicks a card's close button while its tab plays
- **THEN** the card goes and the media keeps playing

#### Scenario: Dismissed in one window
- **WHEN** two windows show a tab's card and the user closes it in one
- **THEN** it goes from both

#### Scenario: Playing again
- **WHEN** the user has dismissed a tab's card, then selects that tab, pauses and resumes its media there, and selects another tab
- **THEN** the card shows again

### Requirement: Several players
With cards for several tabs, the sidebar at rest SHALL show only the card of the tab whose media started playing last, with the edge of the next card showing behind its top. While the pointer is over the stack, it SHALL fan out upward into one card per tab, each with its title and close button, the newest at the bottom, and it SHALL close back when the pointer leaves.

#### Scenario: Two tabs at rest
- **WHEN** two background tabs have cards and the pointer is elsewhere
- **THEN** one card shows, for the tab that started playing last, with another card's edge behind it

#### Scenario: Fanned out
- **WHEN** the pointer moves onto the stack
- **THEN** both cards show, one above the other, each with its tab's title, close button and controls

#### Scenario: Acting on the card behind
- **WHEN** the user fans the stack out and clicks play on the upper card
- **THEN** that card's tab resumes, and the other tab's playback doesn't change

#### Scenario: More cards than fit
- **WHEN** more tabs have cards than fit between the sidebar's top controls and its footer
- **THEN** the fanned stack shows the newest cards that fit, and no card leaves the sidebar

### Requirement: Music notes on a music site's card
While a tab on a music site plays, notes SHALL rise from behind its card's top edge above the favicon, drift upward and fade, in turns of a single note and a pair. They SHALL stop when the media pauses, SHALL NOT show while the card is under the pointer or fanned out, and SHALL NOT show with Reduce Motion on. A card for any other site SHALL show none.

#### Scenario: A music site
- **WHEN** a background tab on `music.youtube.com` plays
- **THEN** notes rise from its card

#### Scenario: Paused
- **WHEN** that tab's media pauses
- **THEN** the notes stop and none shows

#### Scenario: Another site
- **WHEN** a background tab on a site that isn't a music site plays audio
- **THEN** its card shows no notes

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a music site's tab plays
- **THEN** its card shows no notes

### Requirement: Music sites
The music sites SHALL be `bandcamp.com`, `music.apple.com`, `nts.live`, `pandora.com`, `soundcloud.com`, `spotify.com`, `tidal.com` and `music.youtube.com`, each with its subdomains. The page's current host SHALL decide, not the host the tab was opened or pinned with.

#### Scenario: A subdomain
- **WHEN** a tab on `open.spotify.com` plays
- **THEN** it counts as a music site's

#### Scenario: A look-alike host
- **WHEN** a tab on `notspotify.com` or `spotify.com.example.org` plays
- **THEN** it doesn't count as a music site's

#### Scenario: YouTube itself
- **WHEN** a tab on `www.youtube.com` plays
- **THEN** it doesn't count as a music site's

### Requirement: The players make room for the update card
When the update banner below the cards opens into its card or closes back into its pill, the cards SHALL take their new place at once, without a slide, so the update card grows into room that is already there, as in Arc. The tab list SHALL end above the cards throughout.

#### Scenario: Opening the update card
- **WHEN** a card shows above the update pill and the pointer moves onto the pill
- **THEN** the player card is in its higher place at once, and the update card grows upward below it without covering it

#### Scenario: Closing the update card
- **WHEN** the pointer leaves the update card
- **THEN** the player card is back directly above the pill once the update card has closed, and the two never overlap

### Requirement: The card for assistive technology
Each control SHALL be a button whose label is its tooltip, and a dimmed control SHALL be reported as disabled. The title and the close button SHALL be reachable whether or not the pointer is over the card. The notes SHALL be hidden from assistive technology.

#### Scenario: VoiceOver on a card
- **WHEN** VoiceOver reads a card at rest for a playing tab that offers no previous track
- **THEN** it finds "Back to Tab", "Previous Track" as dimmed, "Pause", "Next Track", "Mute this tab", the tab's title and "Close Mini Player", and no notes
