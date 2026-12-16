# Arc's recording dot in the tab switcher: reference

Measured on 2026-12-16 from the owner's screen recording of Arc, 1870 × 856 px at 2 px per point, 3.75 s, in Light Mode. Ctrl+Tab is held with the first card, a Google Meet call, selected. Frames were taken with `tests/probe/`'s `frames` tool and measured with `measure line` and `measure pixel`. An earlier recording the same day, with the call's card second, gave the same sizes, place and pulse. A third, in Dark Mode with the next card selected, is described under "Dark Mode, not selected". The recordings show private pages in their other cards, so they aren't kept here; the crops show only the call's card, without its title.

Keep these crops. They move with the change when it's archived.

| File | Shows |
|---|---|
| card-dot-full.png | The selected card's whole preview in the selection's highlight, cropped above the title, with the dot at full red over the top-left corner. |
| card-dot-faded.png | The same at the dot's palest. The white ring is unchanged. |
| card-dot-dark.png | The same card in Dark Mode, not selected, with the dot at full red. |

## Measurements

In the recording's pixels, the highlight's left and top edges are at x = 182 and y = 282, and the preview's at x = 206 and y = 306.

**The dot.** The white disc spans x = 194 to 234 and y = 294 to 334: 20 pt across. The red core spans 28 px each way: 14 pt, so a 3 pt white ring. The red reads (255, 1, 0) in the recording, whose colours are compressed and not colour-matched; the sidebar's lossless (255, 27, 26) is the one to use.

**Its place.** Its centre is 4 pt in from the preview's left edge and 4 pt down from its top edge, so it overhangs the preview by 6 pt on both sides and stays 6 pt inside the highlight's edges. It lies over the preview and isn't clipped by it. The favicon and the title have the same places as on the other cards.

**The shadow.** Soft, faint and cast a little downward. Beside the disc, the highlight darkens by about 9 % at the edge and is back to its own colour about 4 pt away; just above the disc it hardly darkens. The core casts one like it on the ring: the white below the core drops to about 90 % and is back 2 to 3 pt lower, with none above the core, and it fades with the core. The cards' previews have a shadow of their own in Arc, which adds to the disc's.

**The pulse.** Only the core, with its shadow, fades over the white disc, with the sidebar dot's shape: from 1 to about 0.36 and back. Full red comes at about 965 and 2365 ms and the palest at about 265, 1665 and 3065 ms, so a period of about 1.4 s, where Arc's sidebar measured 1.5 s (`add-tab-recording-indicator`).

**Dark Mode, not selected.** The dot is the same: the same 20 pt white disc and 14 pt red core, in the same place, with the same colours. The core's shadow shows on the ring as in Light Mode; the disc's is lost on the dark panel, whose background reads (23, 23, 23). The pulse has the same 1.4 s period and the same palest red.

Not observed: a split's card, the dot's tooltip, and a capture that starts or stops while the panel shows.
