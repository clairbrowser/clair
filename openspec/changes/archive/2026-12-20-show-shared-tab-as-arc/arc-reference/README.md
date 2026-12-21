# Arc's border around a shared tab: reference

Measured on 2026-12-20 from the owner's screen recording of Arc, 1842 × 2100 px at 2 px per point, 4.9 s, in Light Mode, with the sidebar shown and the page toolbar hidden. The window shows a favorite whose tab Google Meet shares. Frames were taken every 1/30 s with `tests/probe/`'s `frames` tool, and the line's width is the sum of its yellow's share of each pixel across an edge. The recording shows private pages, so it isn't kept here; the crops show only the card's top-left corner.

Keep these crops. They move with the change when it's archived.

| File | Shows |
|---|---|
| corner-thinnest.png | The card's top-left corner with the line at its thinnest. |
| corner-thickest.png | The same at its thickest. |

## Measurements

**The line.** One solid yellow line all around the page's card, with the card's rounded corners. It reads (254, 198, 2) in the recording, whose colours aren't the screen's: in a recording of Clair made the same way, sRGB (255, 198, 0) reads (255, 191, 1), so Arc's is sRGB (255, 204, 0), macOS's own yellow. Its middle stays at the same place as its width changes, 19.5 px from the window's top and 124 px from the recording's left edge, so it's centred on the card's edge: half lies over the page and half over the window's background and the card's shadow.

**The pulse.** Only the width changes; the colour and the opacity don't. At 1.8 s it's thinnest, about 4.3 px, then 5.1, 6.4, 7.4, 8.7 and 9.8 px at 2.0, 2.2, 2.4, 2.6 and 2.8 s, and back: 2 pt to 5 pt at a steady speed, 1 s each way, 2 s in all. The recording's compression spreads the edges, which adds a few tenths of a pixel.

**The dot.** The shared favorite's tile shows the same recording dot as a tab that uses the camera or the microphone, in the same corner with the same pulse, 1.5 s, which isn't in step with the border's.

**What isn't there.** No bar over the page. The URL field's trailing end, the part of it in the recording, shows no screen-sharing icon.

Not observed: a split, a Peek, page full screen, Reduce Motion, and the tab that shares.
