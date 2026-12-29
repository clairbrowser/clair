## MODIFIED Requirements

### Requirement: When a card goes
A tab's card SHALL stay while its media is paused. It SHALL go when the tab closes, when another page takes the place of the one that played, and while the tab shows. When the media ends on its page, or the page stops offering it, the card SHALL show as paused and SHALL go 2.5 seconds later, unless the tab has media again by then, as a playlist's next track, which SHALL keep the card and its place.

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
- **WHEN** a background tab with a card goes to another page, without media
- **THEN** its card goes at once
