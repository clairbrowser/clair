# Arc: downloads and updates

## The download animation

Recorded on 2026-12-12 in Arc 1.177.0 at 60 fps, in Light Mode, in a 963 × 976 pt window with a sidebar about 228 pt wide, with Arc set to save downloads without asking. Measurements are accurate to about ±2 pt and one frame (17 ms). The glyph's first frames are too faint to measure, so where and when it starts is read by eye.

Not observed: Arc asking where to save, Dark Mode, and a pointer outside the window.

| Picture | Shows |
|---|---|
| [download-glyph-closeups.jpg](pictures/download-glyph-closeups.jpg) | The glyph as it appears (g1, g2), at the top of its path (g3), on its way down (g4), and Arc's library button after it landed (g5 to g7). |
| [download-hidden-sidebar-frames.jpg](pictures/download-hidden-sidebar-frames.jpg) | The same with the sidebar hidden: a tile slides in from the window's leading edge, the glyph lands on it, and the tile slides out. |

### What Arc does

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

## The update banners

Seen on 2026-11-20: the waiting banner in Arc 1.173.1 with 1.174.0 downloaded, and the "Update Complete!" card in 1.174.0, after clicking Restart and Update.

In Light Mode, in a 963 × 976 pt window with a 228 pt sidebar. Measurements are accurate to about ±1 pt. Arc showed neither banner in Dark Mode, so Dark Mode wasn't measured.

| Picture | Shows |
|---|---|
| [update-banner-pill.jpg](pictures/update-banner-pill.jpg) | The waiting banner: a capsule reading "New Arc Version Available", 212 × 24 pt including a 1 pt border, inset 8 pt from both sidebar edges. Its bottom is 8 pt above the 50 pt footer. The fill is about 3 % darker than the sidebar (233 against 241) and the border about 9 % darker (219). The text is about 13 pt, regular, near black and centred. The accessibility tree has only a static text, with no button. |
| [update-banner-hover.jpg](pictures/update-banner-hover.jpg) | The pointer on the pill. It has grown upward into a white card, 212 × 85 pt, with its bottom on the pill's bottom. The card holds the title, a hairline, an "Automatic Updates" checkbox, and a full-width accent-filled "Restart and Update" button, about 21 pt tall with white text. The card covers the tab list and doesn't move it. |
| — | Frames of the hover: in at 1350–1700 ms, and out after the pointer leaves at about 2480 ms. The card is fully drawn within about 120 ms, overshoots by about 2 pt, and settles by about 300 ms. While it animates in, the button shows a blue-to-purple gradient that settles to solid accent. Collapsing takes about 150 ms, as the card shrinks and fades into the pill, which then settles about 8 pt lower. |
| [update-complete.jpg](pictures/update-complete.jpg) | The first launch after the update. An open white card, 212 × 80 pt, sits in the same place: "Update Complete!" centred, with a close × (20 × 20 pt) at the trailing edge; a hairline; "See What's New" with a heart-in-circle glyph, in accent colour; and "Gift Arc" with a gift glyph, in grey. Small four-point sparkles twinkle along the top edge and around the title. |
| — | The card over 5 s, at first with the pointer on it. It stays open, the sparkles keep twinkling, and the heart and "See What's New" keep cycling between blue and pink. |
| — | Clicking the ×: the × gets a rounded grey hover highlight, and then the card slides down about 15 pt and fades out in about 120 ms. Moving the pointer away first (not shown) leaves the card open. |
| — | After closing it: nothing between the tab list and the footer. Arc then had `autoUpdateBannerDismissalCount = 1` in its defaults. |

The accessibility tree had these:
- the waiting pill: `StaticText` "New Arc Version Available";
- the update complete card: `StaticText` "Update Complete!", `Button` identifier `xmark`, label "Close", and the rows as unlabelled 196 × 16 buttons;
- the Arc menu's item: "Update Available…, 1 update".
