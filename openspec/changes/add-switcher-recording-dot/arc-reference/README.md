# Arc's recording dot in the tab switcher: reference

Measured on 2026-12-16 from the owner's screen recording of Arc, 1870 × 856 px at 2 px per point, 4.35 s, in Light Mode. Ctrl+Tab is held with the card of a Google Meet call selected. Frames were taken with `tests/probe/`'s `frames` tool and measured with `measure line` and `measure pixel`. The recording shows a private meeting, so neither it nor any crop of it is kept here.

## Measurements

In the recording's pixels, the preview's left and top edges are at x = 253 and y = 286, and the highlight's at x = 229 and y = 262.

**The dot.** The white disc spans x = 241 to 281 and y = 274 to 314: 20 pt across. The red core spans about 28 px each way: 14 pt, so a 3 pt white ring. The red reads (255, 1, 0) in the recording, whose colours are compressed and not colour-matched; the sidebar's lossless (255, 27, 26) is the one to use.

**Its place.** Its centre is 4 pt in from the preview's left edge and 4 pt down from its top edge, so it overhangs the preview by 6 pt on both sides and stays 6 pt inside the highlight's edges. It lies over the preview and isn't clipped by it. The favicon and the title have the same places as on the other cards.

**The shadow.** A soft, faint one around the disc: the highlight darkens by about 9 % at the disc's left edge and is back to its own colour about 3 pt away. The cards' previews have a shadow of their own in Arc, which adds to it.

**The pulse.** Only the core fades, over the white disc, with the sidebar dot's shape: from 1 to about 0.36 and back. Full red comes at about 1425, 2825 and 4225 ms and the palest at about 740, 2135 and 3535 ms, so a period of about 1.4 s, where Arc's sidebar measured 1.5 s (`add-tab-recording-indicator`).

Not observed: Dark Mode, a recording card that isn't selected, a split's card, the dot's tooltip, and a capture that starts or stops while the panel shows.
