# Arc's recording dot: reference

Probed on 2026-12-12 in Arc 1.174.1 with `tests/probe/` (`probe.sh` for the tree, `record.sh` for a 6 s recording at 60 fps, `measure line` and `measure pixel` for the numbers), in Light Mode, from the owner's 960 × 1050 pt window with a 201 pt sidebar. The tab was a Google Meet call using the camera and the microphone. Captures are at 2 px per point, cropped to leave out the tab's title.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| row-dot-full.png | The Meet tab's row, not selected, with the dot at full red, left of the favicon. |
| row-dot-faded.png | The same row 0.75 s later, the red core at its palest. The white ring is unchanged. |
| split-row-dot.png | The owner's screenshot of a selected split's row whose trailing page records: the dot in that page's chip, left of its favicon. The leading chip has none. |
| favorite-tile-dot.png | The owner's screenshot of a selected favorite's tile whose page records: the dot at the tile's bottom-trailing corner. |

## Measurements

**The dot.** 8 pt across: a white disc with a 6 pt red core, so a 1 pt white ring. On the tile's lossless screenshot the red is sRGB (255, 27, 26) and the ring (255, 255, 255).

**On a row.** The accessibility tree gives the favicon's 18 pt frame at x = 17 pt on a row without the dot and at x = 31 pt on the row with it, and the title at 43 pt and 57 pt: both move 14 pt. The dot spans x = 17 to 25 pt, so its leading edge is where the favicon's frame was, with 6 pt from the dot to the frame. It is centred on the row's height. The speaker's button keeps its place after the favicon.

**In a split's chip.** From the owner's screenshot: the dot's leading edge is 5 pt into the chip, where the other chip's favicon frame starts 6 pt in, and the recording page's favicon frame starts about 19 pt in, so 6 pt after the dot and about 13 pt further in than without it. The dot is centred on the chip's height.

**On a favorite's tile.** The dot's centre is 10 pt from the tile's trailing edge and 10 pt from its bottom edge, measured from the outer edge of the selected tile's ring.

**The pulse.** Only the red core fades, over the white disc. Its opacity goes from 1 to about 0.36 and back in 1.5 s: 0.75 s each way, slow at both ends (ease in, ease out), without a pause at either end. The ring's pixels stay the same through the recording. Nothing moves or changes size.

| Time (ms) | 500 | 650 | 800 | 950 | 1100 | 1250 | 1400 | 1550 | 1700 | 1850 | 2000 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Green channel at the dot's centre | 2 | 24 | 73 | 118 | 155 | 161 | 148 | 115 | 68 | 21 | 1 |

**A favorited split's tile.** It shows no dot while one of its pages records (confirmed in Arc by the owner, 2026-12-12).

**What shows it.** The camera, the microphone or both: the dot's tooltip in Arc names both (confirmed by the owner, 2026-12-12).

**Appearing.** The owner confirmed that the favicon and title don't slide when the dot comes or goes.

Not observed: Dark Mode, a pinned tab's row, a Peek that records, and whether several dots pulse together.
