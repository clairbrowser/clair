# Proposal

## Why

A tab that plays music or a video in the background can only be paused or skipped by going back to it: the sidebar's speaker mutes it and nothing more. Arc shows a small player at the bottom of its sidebar for such a tab, and marks music with animated notes, so playback is one click away from any tab.

## What Changes

- A tab that plays media the page lets the browser control, while it isn't the tab its window shows, gets a player card at the bottom of the sidebar, above the update banner and the footer: the site's favicon, previous track, play or pause, next track and a mute toggle.
- The favicon goes back to the tab. Previous and next are dimmed when the page doesn't offer them. A paused tab keeps its card, with the play glyph.
- Under the pointer, the card grows upward with the tab's title and a close button that dismisses it.
- Several playing tabs stack: the newest card shows at rest with the next one's edge behind it, and the stack fans out under the pointer, one card per tab.
- Audio and video get the same card. Arc moves a background video into picture-in-picture instead, which Clair doesn't have.
- While a tab on a music site plays, animated notes rise from its card, and from its tile when it is a favorite, selected or not. The music sites are `bandcamp.com`, `music.apple.com`, `nts.live`, `pandora.com`, `soundcloud.com`, `spotify.com`, `tidal.com` (the seven in Arc 1.174.1's binary) and `music.youtube.com`.
- When the update banner below opens into its card, the players move up at once to make room, as in Arc.
- The tab list ends 8 points above the topmost player card, or above the update banner when no card shows, so a list that scrolls leaves that much between its line and the card, as in Arc. Today the line touches the update banner's top edge.
- `native/ClairHost.h` gains each tab's media playback state, the track actions its page offers, and calls to play, pause and change track.

Not in this change: picture-in-picture, Arc's "Adjust Tab Volume" (the mute toggle stands in for it), controls for calls (microphone and camera toggles), a player for a tab's Peek, artwork, the artist or a scrolling title, and notes on tab rows.

## Capabilities

### New Capabilities

- `media-player`: the sidebar's player cards for tabs that play in the background: when a card shows, its controls, its hover and stacked states, the music notes, and its place among the sidebar's bottom views.

### Modified Capabilities

- `favorites`: a favorite's tile shows the music notes while its page plays on a music site.
- `native-layer`: the contract covers each tab's media playback and its controls.
- `software-updates`: the tab list ends 8 points above the update banner, with its line there while it scrolls.

## Impact

- `native/ClairHost.h`: new tab properties and host calls, so the engine key changes and a new engine is built.
- `engine/overlay/chrome/browser/clair/`: a per-tab observer of Chromium's media session, and the bridge that reports it and carries the calls.
- `native/ClairUI`: new player views and their model, `SidebarViewController` (a slot above the banner's), `UpdateBannerView` (the room above it), `FavoriteTileView` (the notes), `Metrics`, and `Localizable.xcstrings` (six new strings).
- `native/ClairUITests`: the fake host and browser, and new logic, layout and observation tests.
- `tests/probe`: a media page, music-site host names for the test copy, and `compare.sh` and `resize-walk.sh` states. `tests/runtime`: one class for the player.
- `docs/native-window.md`, and a Changie fragment, since the change is user-facing.
