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

## Measured while implementing (tasks 1.3 and 1.4)

Probed on 2026-12-20 in the same window, with real pointer moves (`build/probe/bin/mouse`), 60 fps recordings (`record.sh`) and `measure` on their frames. The recordings aren't kept.

**The card's look.** The corners are circular with a 7 pt radius (the first lit pixel of the top rows fits it within half a pixel). The fill is white, 253, 253, 255. The shadow is faint and even all round: the sidebar is about 6 of 255 darker at the card's edge, fading out over about 8 pt, with no offset. The glyphs' ink is 124 on the white card, about half black; the previous and next glyphs are 13 pt wide, the pause glyph 8.5 pt, which SF Symbols draws at about 15 pt semibold. A dimmed glyph is fainter and not half clear as well.

**Dark Mode.** The card is darker than the sidebar (5, 6, 39 on 23, 13, 32 in the owner's tinted Space), with a 1 px lighter edge, about 25 of 255 lighter than the fill. The glyphs are 170, about two thirds white, and dimmed ones 59, about a fifth.

**The card behind.** It shows through: its fill reads 240 at its top on a sidebar of 197, about 72% white. The card behind a music site's newer card shows its own notes, rising from its own top edge.

**Under the pointer.** One card's title row opens in about 200 ms, fast at first and slowing (9, 11, 10, 9, 7, 6, 3, 3, 2 px a frame), and closes in about 180 ms. A stack of two fans out in about 250 ms on the same curve and closes in about 230 ms.

**The hover's curve (from the owner's recording of one card).** The height follows a spring with a response of 0.25 s and a damping fraction of 0.9, the same both ways, with no overshoot that shows; it is within half a point of its end after about 240 ms. Opening, it reads 35, 40.5, 45, 50, 54.5, 58, 60.5, 62, 63.5, 64.5, 65, 65.5 pt a frame. The curve (0.25, 0.1, 0.25, 1) over 0.225 s fits nearly as well, and is what Clair uses. The title and the × ride the card's top edge, 16.5 pt below it, unclipped, so they start over the controls; their opacity is about the square of how far the height has got, so they come late and go early. The controls, the card's sides and its shadow don't move.

**Arriving and leaving.** The card is there, or gone, from one frame to the next: no fade and no slide, both when its tab is left and when it shows.

**The close button.** Its tooltip reads "Close Mini Player". It takes the card away and the media keeps playing. The card came back after its tab was shown and left again while it played, as `media-player`'s "Dismissing a card" says. A return after a pause in the background wasn't probed: nothing in Arc pauses a dismissed tab without showing it.

**Two tabs playing.** Both go on playing: starting one doesn't pause the other. (A pause seen while probing came from the owner's AirPods, which pause whatever plays when they're taken out.)

**The notes.** They aren't a fixed loop: a note appears every 0.6 to 0.9 s, in turn before and after the favicon's middle, a single note and a beamed pair, each about 8 pt tall. It is at its darkest within a frame or two, about a fifth black on the sidebar, then rises about 9 pt and fades out within about 0.45 s. On a favorite's tile they start at the icon's top-leading corner and rise about 12 pt to the tile's top, several showing at once.

**With the sidebar's width (from the owner's recording, 392 pt down to 164 pt).** The card keeps its 33 pt and its 8 pt insets. The controls spread evenly, the favicon and the speaker 22 pt from the card's edges, while the gap between them is 32 to 58 pt. In a sidebar wider than about 292 pt the gap stays 58 pt: previous, pause and next stay together in the card's middle, and the favicon and the speaker stay 22 pt from its edges. In a sidebar of 175 to 188 pt the gap stays 32 pt and the row, centred, comes closer to the card's edges; below 175 pt the favicon goes, from one frame to the next, and the other four spread evenly.

## What Clair does differently

The owner asked for a best effort rather than an exact copy. Clair's notes are one repeating animation, a note every 0.8 s with Arc's rise and fade, in place of Arc's irregular emitter. Its Dark Mode card is a neutral near-black with a light edge, since Clair's Spaces have no tint. A tab without a favicon shows the globe its row shows, where Arc shows a grey square. Clair follows Arc's wide layout, but below 188 pt it keeps all five controls spread evenly down to 164 pt, as `media-player`'s "The card's controls" says, where Arc drops the favicon.
