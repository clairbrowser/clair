## ADDED Requirements

### Requirement: A tab left while it's paused
A tab that is left while its media is paused SHALL have no card, in any window, until its media plays again out of sight or it is left playing.

#### Scenario: Paused, then left
- **WHEN** a tab's media played, the user pauses it there, and selects another tab
- **THEN** no card shows for it

#### Scenario: Resumed by its page
- **WHEN** that tab's media then plays again in the background
- **THEN** its card shows

### Requirement: The cards' order
The cards SHALL be in the order in which their tabs' media first started, the newest in front. Pausing and resuming a tab's media SHALL NOT change its place. A card that comes back after it was dismissed SHALL be the newest.

#### Scenario: Resuming the older tab
- **WHEN** the user fans two cards out, pauses the upper one's tab and resumes it
- **THEN** the cards keep their places

#### Scenario: Dismissed and back
- **WHEN** the user dismisses the older of two cards, selects its tab and leaves it while it plays
- **THEN** its card is in front of the other

### Requirement: Cards that come and go
A card SHALL fade in over 0.2 seconds as it comes and out over 0.15 seconds as it goes, and one that fades out SHALL take no clicks. The other cards and the tab list SHALL move to make room, or take it back, meanwhile. With Reduce Motion on, a card SHALL come and go at once.

#### Scenario: Leaving a tab that plays
- **WHEN** the user leaves a tab that plays and no other card shows
- **THEN** its card fades in at the bottom of the sidebar

#### Scenario: Back to the front card's tab
- **WHEN** two cards show at rest and the front one's tab is selected
- **THEN** the front card fades out as the other comes forward into its place

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and a tab that plays is left
- **THEN** its card is in place at once

### Requirement: How the cards open
Under the pointer, one card and a stack of several SHALL open, and close again, in the same 0.2 seconds, fast at first and slowing. The title row SHALL fade in over those 0.2 seconds, later than the card grows, and out within 0.07 seconds. With Reduce Motion on, the cards SHALL open and close at once.

#### Scenario: Closing
- **WHEN** the pointer leaves an open card
- **THEN** its title and close button are gone well before the card has shrunk to its controls

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the pointer moves onto a card
- **THEN** the card is open at once

## MODIFIED Requirements

### Requirement: A player for a tab that plays in the background
A tab whose page plays media that the page lets the browser control SHALL have a player card in the sidebar of a window (`Which windows show a card`) while it isn't the tab that window shows or a pane of the split it shows, whatever Space the window shows. Audio and video SHALL get the same card. A short sound, such as a notification's, and a page that only uses the microphone or camera SHALL get none.

#### Scenario: Leaving a tab that plays
- **WHEN** a tab plays music and the user selects another tab
- **THEN** the sidebar shows a player card for the music's tab

#### Scenario: Starting out of sight
- **WHEN** a background tab without a card starts to play
- **THEN** the sidebar shows a card for it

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

#### Scenario: A window opened later
- **WHEN** the only window shows a tab whose media was played and paused there, and the user opens another window
- **THEN** the new window shows no card for it

#### Scenario: Another profile
- **WHEN** a tab in a Space of one profile plays and a window shows a Space of another
- **THEN** that window shows the tab's card

#### Scenario: Incognito
- **WHEN** a tab plays in the background of an incognito window and another in that of a regular window
- **THEN** each window shows the card of its own tab alone, and a second incognito window shows neither

### Requirement: When a card goes
A tab's card SHALL stay while its media is paused. It SHALL go when the tab closes and while the tab shows. When the media ends, or the page stops offering it, as by navigating away, the card SHALL show as paused and SHALL go 2.5 seconds later, unless the tab has media again by then, as a playlist's next track, which SHALL keep the card and its place.

#### Scenario: Paused
- **WHEN** the user pauses a background tab's media
- **THEN** its card stays, with the play glyph

#### Scenario: Closed
- **WHEN** a background tab with a card closes
- **THEN** its card goes

#### Scenario: Played to its end
- **WHEN** a background tab's media plays to its end and nothing follows
- **THEN** its card shows the play glyph, and goes 2.5 seconds later

#### Scenario: The next track
- **WHEN** a background tab's track ends and the page plays the next one a second later
- **THEN** its card stays, with the pause glyph once the next one plays

#### Scenario: Navigated away
- **WHEN** a background tab with a card navigates to a page without media
- **THEN** its card goes within 2.5 seconds

### Requirement: Back to the tab
Clicking the card's favicon, or its title while it shows, SHALL select the card's tab, switching the window to the tab's Space when it shows another. It SHALL do so in the window whose card was clicked, without bringing another window forward; a window that was showing the tab SHALL keep a still of it (`spaces`, `A tab shows in one window at a time`). A click SHALL count once the button is released where it was pressed. The favicon's tooltip SHALL read "Back to Tab".

#### Scenario: Back to the tab
- **WHEN** the user clicks the favicon on a card
- **THEN** the card's tab is selected and shows, and its card goes

#### Scenario: By the title
- **WHEN** the pointer is over a card and the user clicks the tab's title
- **THEN** the card's tab is selected and shows, and its card goes

#### Scenario: Released elsewhere
- **WHEN** the user presses the title, moves the pointer off its row and releases the button
- **THEN** nothing happens

#### Scenario: A tab in another Space
- **WHEN** the user clicks the favicon on the card of a tab in a Space the window doesn't show
- **THEN** the window switches to that Space and selects the tab

#### Scenario: A tab another window shows
- **WHEN** window A shows a tab that plays and the user clicks the favicon on its card in window B
- **THEN** B switches to the tab's Space and shows the tab, still playing, and A shows a faded still of it and its card

### Requirement: Several players
With cards for several tabs, the sidebar at rest SHALL show only the card of the tab whose media started last, with the edges of up to two more behind its top, each 7 points above the one before it and narrower. While the pointer is over the stack, it SHALL fan out upward into one card per tab, each with its title and close button, the newest at the bottom, and it SHALL close back when the pointer leaves.

#### Scenario: Two tabs at rest
- **WHEN** two background tabs have cards and the pointer is elsewhere
- **THEN** one card shows, for the tab whose media started last, with another card's edge behind it

#### Scenario: Four tabs at rest
- **WHEN** four background tabs have cards and the pointer is elsewhere
- **THEN** one card shows, with the edges of the two next ones behind it, and nothing of the fourth

#### Scenario: Fanned out
- **WHEN** the pointer moves onto the stack
- **THEN** both cards show, one above the other, each with its tab's title, close button and controls

#### Scenario: Acting on the card behind
- **WHEN** the user fans the stack out and clicks play on the upper card
- **THEN** that card's tab resumes, and the other tab's playback doesn't change

#### Scenario: More cards than fit
- **WHEN** more tabs have cards than fit between the sidebar's top controls and its footer
- **THEN** the fanned stack shows the newest cards that fit, and no card leaves the sidebar
