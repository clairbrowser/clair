# Arc's sidebar media player: reference

Probed on 2026-12-20 in Arc 1.174.1 with `tests/probe/` (`probe.sh` to click and hover, `screencapture -R` for the captures, `measure bbox` for the numbers), in Light Mode, from the owner's 1087 × 1050 pt window with a 215 pt sidebar, in a test Space with YouTube Music as a favorite. Captures are at 2 px per point, cropped to the sidebar. The owner's own 60 fps recording of the player above the update pill isn't kept here, since it shows their tabs; what it shows is described below.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| player-rest.png | YouTube Music playing in a background tab: the card above the footer, with notes rising above its favicon. |
| player-hover.png | The same card under the pointer: the title row with the tab's title and ×. No notes. |
| player-paused.png | The card after Pause: the play glyph, no notes. |
| players-stacked.png | Two tabs with players, at rest: the newest card (a plain audio file on `localhost`, no notes, a blank favicon, previous and next dimmed) with the other card's edge behind it. |
| players-fanned.png | The same two under the pointer: one card per tab, the older above, each with its title and ×, and the "Pause" tooltip. |
| favorite-notes.png | The YouTube Music favorite's tile, not selected, with notes above its icon. |

## What was observed

**When a card shows.** None while the playing tab is the one showing; selecting another tab brings it up. A paused tab keeps its card (watched for 10 s). A tab holding only the microphone gets none.

**Video.** A playing `<video>` on `localhost` gets no card: leaving its tab moves it into a picture-in-picture window over the page.

**The notes' trigger.** YouTube Music shows notes; a looping audio file on `localhost`, audio only, shows none. So the site decides, not audio-only playback. Arc's binary holds the array `bandcamp.com`, `music.apple.com`, `nts.live`, `pandora.com`, `soundcloud.com`, `spotify.com`, `tidal.com`, and `music.youtube.com` elsewhere. The notes stop when playback pauses, on the card and on the favorite's tile, and the tile shows them whether or not its tab is selected.

**Calls.** A page that holds the microphone, plays audio and registers the media session's `togglemicrophone` gets the ordinary card, and the owner's Google Meet call showed no controls either. Arc's binary has "Toggle Microphone" and camera strings that nothing probed brought up.

**Tooltips.** "Back to Tab" (favicon), "Previous Track", "Pause" or "Play", "Next Track", "Adjust Tab Volume". The binary also has "Close Mini Player".

## Measurements

**The card at rest.** 8 pt from the sidebar's leading and trailing edges (199 pt wide in the 215 pt sidebar) and 33 pt tall, white, with rounded corners, its bottom 50 pt above the window's bottom edge, directly above the footer's row. The five glyphs are spread evenly, their centres about 30, 68, 107, 146 and 185 pt from the sidebar's leading edge, so about 39 pt apart and 22 pt in from the card's edges.

**Under the pointer.** The card is 66 pt tall: a 33 pt title row above the controls, grown upward with its bottom edge in place. The title is leading-aligned with the favicon's leading edge, and the × is centred above the volume glyph. The hovered control has a rounded grey square behind it.

**Two cards.** At rest the card behind shows about 5 pt of its top edge above the front card, narrower by about 4 pt on each side. Fanned, the two 66 pt cards are 5 pt apart (137 pt together), the newer at the bottom.

**The notes.** Small grey notes, a single note and a beamed pair in turn, rise from behind the card's top edge above the favicon, drift up about 10 pt and fade, about one burst a second. On a favorite's tile they rise from above the icon towards the tile's top-leading corner.

**With the update pill (from the owner's recording).** The card sits directly above the pill. When the pointer opens the pill, the card is in its higher place within one frame, without a slide, and the tab list ends above it at once; the update card then grows upward into the room over about 170 ms. Closing runs the other way with a short cross-fade.

**The line above the card (from the owner's recording, 201 pt sidebar).** When the tab list reaches down to the card, a 1 pt line across the sidebar's width marks where the list ends, and the card's top edge is 8 pt below the line, with the sidebar's background between them. It is the same with the update card open: the line is 8 pt above the raised player card, and the row above is cut at the line. The player card's bottom and the pill's top are about 9 pt apart, with no line between them.

## Not measured yet

The card's corner radius and shadow, its colours in Dark Mode, how a card appears and leaves, how the title row and the fan open, the notes' exact path and timing, the × button's tooltip on screen, and whether a dismissed card comes back when its tab plays again. Tasks 1.3 and 1.4 cover them.
