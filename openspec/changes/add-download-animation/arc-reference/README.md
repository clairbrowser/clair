# Arc's download animation: reference frames

Probed on 2026-12-12 in Arc 1.177.0, in Light Mode, in a 963 × 976 pt window with a sidebar about 228 pt wide. A page's link to a file was clicked with the probe (`tests/probe/`), with Arc set to save downloads without asking, and the window recorded at 60 fps. The frames are 2 px per point; measurements were taken with `build/probe/bin/measure bbox … accent` per frame and are accurate to about ±2 pt and one frame (17 ms). The glyph's first frames are too faint to measure, so where and when it starts is read from the frames by eye.

Not probed: Arc asking where to save (it needs a setting changed in the owner's profile), Dark Mode, and a pointer outside the window.

Keep these screenshots. They move with the change when it's archived.

| File | Shows |
|---|---|
| flight-frames.jpg | The window below its toolbar, every 33 to 50 ms from the glyph's first frame to its landing, sidebar shown. |
| glyph-closeups.jpg | The glyph as it appears (g1, g2), at the top of its path (g3), on its way down (g4), and Arc's library button after it landed (g5 to g7). |
| hidden-sidebar-frames.jpg | The same with the sidebar hidden: a tile slides in from the window's leading edge, the glyph lands on it, and the tile slides out. |

## What Arc does

**The path is a toss.** The glyph appears just above the pointer, rises, and falls into the library button at the sidebar's bottom-leading corner.

| | Measured |
|---|---|
| Length | About 1.05 s, from the first faint frame to the landing |
| Across | A constant speed, about 505 pt/s here, from start to landing |
| Up and down | A parabola: the top of the path is about 0.3 s in, and about 135 pt above where the glyph started |
| Start | About 40 pt above the pointer and 17 pt towards the button, not on the pointer |
| Landing | The library button's top-trailing corner, where its badge sits |

Positions of the glyph's centre in this recording, in points from the window's top-left corner, with the click at (577, 390):

| Time from the first frame | Centre | Size |
|---|---|---|
| 0 ms | about (560, 350) | faint |
| 67 ms | (527, 306) | 30 × 40 |
| 300 ms, the top | (410, 234) | 47 |
| 533 ms | (291, 301) | 36 |
| 783 ms | (173, 509) | 24 |
| 1000 ms | (55, 858) | 11 |
| 1050 ms | lands at about (40, 930) | |

**The glyph** is a circled down arrow in the accent colour, white inside, with a soft accent glow around it.

- **Coming in:** it fades in over about 4 frames (70 ms). It starts narrower than it is tall, about three quarters as wide, with its arrow tilted about 25° towards the button, and is round and upright by the top of the path.
- **Size:** about 30 pt across at first, 47 pt at the top, 11 pt as it lands.

**The button.** A small ring with the arrow, showing the download's progress, appears on the library button about 70 ms after the glyph does, well before the glyph lands. Nothing pulses or bounces when it lands.

**Sidebar hidden.** A rounded tile, about 33 pt square with the library icon, slides in from the window's leading edge over the page as the flight starts, about 22 pt from the edge and 34 pt above the window's bottom. The glyph lands on it, drops a little past it and settles on its top-trailing corner as its badge. The tile slides out about 1 s after the landing, 2.1 s after it came in.

## What Clair takes from it

Clair copies the toss, where it starts, the glyph and its coming in, at about 0.8 s (`design.md` D4 and D5). It doesn't copy the tile: with the sidebar hidden, the glyph flies to the window's leading edge (D6). Clair's downloads button already draws the progress on its own ring, so it has no badge to land on, and the glyph shrinks to the button's glyph instead, which dips to catch it (D8), a movement Arc doesn't have.
