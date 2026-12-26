# Arc: the tab switcher

Seen on 2026-11-26 in Arc, in Light Mode, in a 963 × 976 pt window at the top left of a 1920 × 1080 pt screen, with real key events and 60 fps recordings.

The window held:
- **Space "Probe A":**
  - Favorites: Reuters and Ars Technica.
  - Pinned: AP News (open) and AccuWeather (page closed).
  - Today: a split of The New York Times and The Verge, then Apple, GitHub, Hacker News, Wikipedia "Cat", MDN, Example Domain and BBC.
- **Space "Probe B":** Weather.com and IMDb.

## What Arc does

- **Contents.** Ctrl+Tab shows the window's 5 most recently shown tabs, the shown tab first, the second selected. Seven visited tabs gave five cards.
- **Scope.** Recents span Spaces: from "Probe A", Weather.com of "Probe B" was listed, and choosing it switched the window to "Probe B". Favorites (Reuters) and open pinned tabs (AP News) are listed.
- **Closed pages.** Closing a pinned tab's page (Cmd+W, Close and Keep Pinned) took it off the list.
- **Splits.** A split is one card with no title. Each page is a thumbnail of its own in a frame that takes the preview's place, as wide as its pane's share of the split, with its favicon centred below it.
- **No favicon.** A page without a favicon has a faint rounded square in its place, not a globe: 16 pt with corners of about 4.5, black at 10 % in Light Mode and white at 14 % in Dark Mode.
- **Stepping.** Each Tab, Ctrl held, selects the next card. Tab on the last card wraps to the first. Ctrl+Shift+Tab opens with the last card selected, and Tab then wraps to the first.
- **Committing.** Releasing Ctrl shows the selected tab, and a quick Ctrl+Tab shows the previous tab without the panel. Recorded at 60 fps with Ctrl released about 50, 90, 130, 180 and 280 ms after Tab: no panel at 50 or 90 ms; at 130 ms it showed for 3 frames, at 180 ms for 5, at 280 ms for 13. The delay is therefore between 90 and 130 ms.
- **Cancelling.** Esc, Ctrl still held, closes the panel and keeps the tab.
- **The pointer.** Clicking a card chooses it (the owner checked by hand).
- **Animation.** None. In a 60 fps recording, the panel appears in one frame, the selection moves in one frame, and the panel is gone in the frame after Ctrl is released.
- **Two tabs.** In a window with two recent tabs, the panel held two cards and was centred on the window.
- **Position.** Measured again on 2026-11-27 with a 964 × 976 pt window and five cards: centred on the window (within 0.5 pt) with the window at x 30, 60, 413 and 900, but with the window at x 10 or 0 the panel's left edge stopped 40 pt from the screen's, and at x 955 its right edge 40.5 pt from the screen's. Arc keeps the panel 40 pt from the screen's sides; that margin is the 29 pt offset below. A 1920 pt wide window centred it too.

## Measurements (points)

![The whole panel, overhanging the window's right edge](pictures/switcher-whole-panel.jpg)

| What | Value |
|---|---|
| Panel, five cards | 938 × 189, x 41–979, y 424–612 on screen. The window spans x 0–963, y 30–1006, so the panel is vertically centred on the window, but sits about 29 pt right of the window's centre, 40 pt from the screen's left edge (see Position), and overhangs the window's right edge. |
| Panel padding | 27 to a card's preview; the selection highlight comes 15–16 from the panel's edges |
| Panel corners | about 22, hairline grey border, soft shadow, background #FBFBFB, and #171717 in Dark Mode (from a compressed recording, so within a few levels) |
| Card preview | 157.5 × 105 (3:2), the page's top edge, fitted to width, corners about 6.5 |
| Split's thumbnails | 4 in from the frame's edges and 4 apart, corners about 4.5; the frame #161616 in Dark Mode, selected or not |
| Card pitch | 181.5 (24 between previews) |
| Label | 16 favicon, then the title in about the sidebar's title size, one line, with an ellipsis: 14 medium, and semibold and darker when selected. |
| Label's place | The favicon starts 2 from the preview's left edge, on every card, and the title 8 after it. Their middle is about 20 below the preview, halfway to the highlight's bottom edge. |
| Title colour | Selected: black, on the highlight. Not selected: about #454545 on #FBFBFB, so black at 72 %. |
| Preview shadow | Black, 15 % in Light Mode and 40 % in Dark Mode, 7 blur radius (Core Animation's), 3 down, on every card, selected or not. An earlier fit to a Light Mode screenshot gave about 26 %, 7.5 and 2.5. |
| Selection highlight | 181.5 × 157.5, 12 around the preview, about 12 corners, the Space's light accent (lavender here) |

## The recording dot on a card

Measured on 2026-12-16 from the owner's screen recording of Arc, 1870 × 856 px at 2 px per point, 3.75 s, in Light Mode. Ctrl+Tab is held with the first card, a Google Meet call, selected. An earlier recording the same day, with the call's card second, gave the same sizes, place and pulse. A third, in Dark Mode with the next card selected, is described under "Dark Mode, not selected". The crops show only the call's card, without its title.

| Picture | Shows |
|---|---|
| [switcher-dot-full.png](pictures/switcher-dot-full.png) | The selected card's whole preview in the selection's highlight, cropped above the title, with the dot at full red over the top-left corner. |
| [switcher-dot-faded.png](pictures/switcher-dot-faded.png) | The same at the dot's palest. The white ring is unchanged. |
| — | The same card in Dark Mode, not selected, with the dot at full red. |

### Measurements

In the recording's pixels, the highlight's left and top edges are at x = 182 and y = 282, and the preview's at x = 206 and y = 306.

**The dot.** The white disc spans x = 194 to 234 and y = 294 to 334: 20 pt across. The red core spans 28 px each way: 14 pt, so a 3 pt white ring. The red reads (255, 1, 0) in the recording, whose colours are compressed and not colour-matched; the sidebar's lossless (255, 27, 26) is the one to use.

**Its place.** Its centre is 4 pt in from the preview's left edge and 4 pt down from its top edge, so it overhangs the preview by 6 pt on both sides and stays 6 pt inside the highlight's edges. It lies over the preview and isn't clipped by it. The favicon and the title have the same places as on the other cards.

**The shadow.** Soft, faint and cast a little downward. Beside the disc, the highlight darkens by about 9 % at the edge and is back to its own colour about 4 pt away; just above the disc it hardly darkens. The core casts one like it on the ring: the white below the core drops to about 90 % and is back 2 to 3 pt lower, with none above the core, and it fades with the core. The cards' previews have a shadow of their own in Arc, which adds to the disc's.

**The pulse.** Only the core, with its shadow, fades over the white disc, with the sidebar dot's shape: from 1 to about 0.36 and back. Full red comes at about 965 and 2365 ms and the palest at about 265, 1665 and 3065 ms, so a period of about 1.4 s, where [Arc's sidebar](arc-sidebar-rows.md#the-recording-dot) measured 1.5 s.

**Dark Mode, not selected.** The dot is the same: the same 20 pt white disc and 14 pt red core, in the same place, with the same colours. The core's shadow shows on the ring as in Light Mode; the disc's is lost on the dark panel, whose background reads (23, 23, 23). The pulse has the same 1.4 s period and the same palest red.

Not observed: a split's card, the dot's tooltip, and a capture that starts or stops while the panel shows.
