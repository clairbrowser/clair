# Design

## Context

See `proposal.md` for the motivation and `arc-reference/README.md` for what Arc does and its numbers.

- The sidebar's bottom is a stack of the tab list, the update banner's slot and the footer (`SidebarViewController`). The slot is as tall as the pill or card it shows, so the list ends above it (`software-updates`, "The banner opens on hover").
- `ClairHost.h` gives each tab `isAudible`, `isMuted` and `setMuted(_:tab:)`, and nothing about what plays or how to control it.
- Chromium keeps one media session per `WebContents` (`content::MediaSession`): whether it is controllable, playing or paused, which actions the page offers, and calls to suspend, resume and change track. Its own global media controls read the same thing.
- A tab belongs to one window, though a Space's tabs list in every window that shows the Space.

## Goals / Non-Goals

**Goals:**
- One card per background tab with controllable media, with Arc's layout, hover and stack.
- The notes on cards and favorites' tiles for the listed music sites.
- A contract small enough that the engine needs no knowledge of cards, sites or notes.

**Non-Goals:**
- Picture-in-picture, tab volume, call controls, artwork and artist, a scrolling title, a Peek's media, and a setting to turn the player off.
- Matching Arc for video: Arc has no card for video.

## Decisions

### D1. The contract carries playback state and track actions per tab, nothing else

`ClairTab` gains `mediaPlayback` (none, playing, paused) and `mediaActions` (an option set: previous track, next track). `ClairHost` gains `playMedia(tab:)`, `pauseMedia(tab:)`, `previousMediaTrack(tab:)` and `nextMediaTrack(tab:)`. A change to either property reaches the native layer as any tab change does.

The card needs no more: its title and favicon are the tab's, mute is `setMuted`, and audio and video get the same card, so whether there is video never crosses the contract. Metadata (title, artist, artwork) stays out until a change shows it.

*Alternative:* a separate list of media sessions with their own identifiers. Rejected: a session is one per tab, so the tab is the identifier, and tab state already has its path to the model.

### D2. The engine reads Chromium's media session per tab, in the overlay

The per-tab observer `ClairSpaceTabs` already keeps for each tab (`ProgressObserver` in `engine/overlay/chrome/browser/clair/clair_space_tabs.mm`) also observes the tab's `content::MediaSession` (`MediaSessionObserver`: info and actions changed) and marks the tab changed; the tab's snapshot reads the session's state and actions when it is made. Playback is `none` unless the session is controllable and active or suspended, which leaves out short sounds and pages with no media, as Chromium's own controls do. The calls use `Resume`, `Suspend`, `PreviousTrack` and `NextTrack` with `SuspendType::kUI`.

This is overlay code in files the build already lists, so it needs no patch: a new file would have to be added to the source list in `native-window-hook.patch`, and `chrome/browser` reaches the media session's types through `content/public/browser/media_session.h`.

*Alternative:* the audio-focus manager's list of sessions, as Chromium's global media controls use. Rejected: it adds a request-identifier-to-tab mapping for nothing the per-tab session lacks.

### D3. Which tabs have a card is logic in `ClairUI`, tested without a window

A pure function takes the window's tabs (playback, shown or not, dismissed or not, when each last started playing) and returns the cards in order. The rules:

- A card for each tab of the window with playback other than `none` that isn't the shown tab or a pane of the shown split, and isn't dismissed.
- Order by the time playback last went from not playing to playing, newest first; the model records that time when it sees the change.
- Dismissing sets a flag on the tab's entry, cleared when playback next goes from paused to playing or when the tab shows.

The tab's own window decides, not the Space: a card for a tab in another Space still shows, and a second window that lists the same Space shows no card for a tab it doesn't own. That keeps one card per tab on screen and needs no rule for which window's card is the real one.

The window is the one the user sees, which the engine keeps as one browser per profile (`add-profiles` D3). The contract names no group, so `ClairUI` learns it as the tab switcher's recents do: the browser swapped in for another takes that one's cards, dismissals included, and counts its tabs as its own from then on. A card's mute goes to the browser that holds its tab, since `-[ClairBrowser setMuted:forTab:]` only reaches its own profile's tabs.

The order is kept as a count that grows with each start rather than a clock's time, which says the same and needs no clock in tests. A Peek has no card (the proposal leaves it out), and the page under a shown Peek counts as shown.

### D4. Music sites are a list in `ClairUI`

A static list of the eight domains and a function from a host to whether it matches: equal to an entry or ending in `.` plus an entry, compared on the tab's current URL's host. No preference and no engine involvement, since only the notes read it.

### D5. Views: a stack in its own slot above the banner's

A `MediaPlayerStackView` sits in the sidebar's vertical stack between the tab list and the banner's slot. Its `intrinsicContentSize` is its height at rest or fanned, so the list ends above it with no constraint of its own. Each card is a `MediaPlayerCardView`: five `IconButton`s whose centres are a ratio of the card's width, by anchors (an `NSStackView` that spreads its views evenly refuses a width less than theirs, and a hidden sidebar has none), and a title row (`NSTextField.label` that truncates, and the close `IconButton`) that the card shows or hides. Cards read the model in `layout()` and `updateLayer()`; hover comes from `HoverTracker`; the fan and the title row are driven by one hovered flag on the stack, so a card under the pointer and a fanned stack are the same state. The cards behind the front one at rest are drawn as edges only and take no clicks.

The buttons use SF Symbols (`backward.end.fill`, `play.fill`, `pause.fill`, `forward.end.fill`, `speaker.wave.2.fill`, `speaker.slash.fill`, `xmark`), as Arc's binary names them.

The fanned stack is capped to the cards that fit between the sidebar's top views and the footer, so no required constraint fails at 500 × 300: the stack holds its height at priority 450, below the window's size (500), the list's least height (998) and the favorites' (900). When layout gives it less than it asked for, it shows the newest cards that fit and asks for exactly their height, so the list still ends 8 pt above the topmost.

The cards are read from the model in `updateConstraints()`. A card comes and goes at once, as Arc's does; only the title row and the fan animate, from the pointer's events.

The stack's height includes 8 pt above its topmost card (`arc-reference/README.md`, "The line above the card"), so the list ends that far above it, and the stack draws the overflow line at its own top edge while `tabListOverflows`. `UpdateBannerView.room` gains the same 8 pt above its pill or card, and draws its line at the top of that room, only while no player card shows; the footer keeps drawing the line only while neither a card nor a banner shows. One view owns the line at a time: the topmost of the stack, the banner and the footer.

### D6. The cards jump, the update card animates

The banner's slot animates its own height today. The player stack takes its place from layout alone, with no animation of its own on position, so when the banner's slot is given its open height at the start of its animation the stack is already in its higher place. The waiting card draws its opening a frame at a time and gave the slot each frame's height, so the list followed the card's top edge. That stays while no player card shows, which keeps the line 8 pt above the card as it grows (`software-updates`, "Room between the tab list and the update banner"). While a player card shows, the banner reserves the open card's height from the moment it starts to open until it has closed (`UpdateBannerView.reservesOpenRoom`), and the card grows inside that room, which is what the owner's recording of Arc shows.

### D7. The notes are one layer-backed view, shared by cards and tiles

`MusicNotesView` draws the two glyphs (`music.note`, `music.quarternote.3` or the nearest SF Symbols to Arc's) as layers and runs a repeating keyframe animation: rise, drift and fade, in turns. It is hidden from accessibility, takes no clicks, and shows nothing under Reduce Motion, following the setting's changes as `RecordingDotView` does. On a card it sits behind the card, above the favicon, so the notes come out from behind the top edge, and the card whose edge shows behind a newer one shows them from its own edge, as in Arc; on a favorite's tile it sits over the tile above the icon, placed by anchors so the icon's frame doesn't change. Its timing and path are the average of task 1.4's recording: Arc's notes come at irregular intervals, and the owner asked for a best effort rather than an exact copy.

### D8. Strings

Six new lookups in `Localizable.xcstrings`: "Back to Tab", "Previous Track", "Next Track", "Play", "Pause" and "Close Mini Player". The mute tooltips reuse the existing "Mute this tab" and "Unmute this tab".

## Risks / Trade-offs

- [The engine key changes, so the pull request's engine check fails until `engine.yml` has built the branch] → build the engine as soon as the contract and overlay compile (task group 2), before the `ClairUI` work, and push docs afterwards.
- [Chromium reports a session as controllable later than Arc shows its card, or for media Arc ignores] → task 2.4 compares the test copy with Arc on the same pages before the views are built.
- [A page that never registers track handlers but is a music site shows dimmed previous and next] → accepted: it is what the page offers.
- [A dismissed card's return differs from Arc's, which wasn't probed] → task 1.3 probes Arc; a difference goes to the author before the spec's "Dismissing a card" is implemented.
- [Background video with a card and no picture-in-picture differs from Arc] → the author's decision; the card is the only control a background video has.
- [A fanned stack of many cards covers the tab list] → it is capped to the sidebar's room (D5) and closes when the pointer leaves.
- [Notes on several tiles and a card animate at once] → one shared animation description, layers only, no timers; stopped while hidden or paused.

## Open Questions

- None. The card's corner radius, shadow and Dark Mode colours, and the timing of the title row, the fan, and a card's arrival and leaving are in `arc-reference/README.md`, "Measured while implementing".
