# Arc's folder opening and closing: reference frames

The author recorded Arc on 2026-12-19, in Light and Dark Mode: the folder "Wiki", holding "Dog", "Cat" and "Cabbit", opened and then closed with a click, "New Tab" below it. The recordings are 378 × 316 px at 2 px per point and 60 fps, and skip the frames in which nothing changed. The recordings and their frames aren't kept in the repository (the author, 2026-12-19: too large); this file holds what was measured from them.

## What they show

- **Opening.** The three tabs come down from under the folder's row as one block, a row's height apart throughout: "Cabbit", the last, shows first, right under the folder's row, with "New Tab" right under it. No tab is drawn over the folder's row. Titles show from the first frame.
- **How fast.** In the first frame that differs, the block has gone about a third of its way; it then moves about a tenth of the way per frame and slows over the last three, done about 10 frames (0.17 s) after the first. That first frame's lead isn't known, since the recording skips still frames, so the whole is about 0.2 s.
- **Closing.** The titles are gone in the first frame, and the favicons alone slide up under the folder's row as one block, "New Tab" following, over about 12 frames (0.2 to 0.25 s). Clair doesn't copy the vanishing titles (`proposal.md`).
- **The icon.** Opening, the front leans out a little further in each frame and is fully open about 9 frames in, as the rows settle. Closing, it swings back over about as many frames, upright by the time the last favicon is half under the row. The back's top edge narrows a little as the front leans.
- **The icon's look.** Filled and tinted with the Space's theme colour, here a blue, T = (13, 23, 254). Light Mode: the outline is T, about 1.5 pt wide; the back's fill (105, 113, 252), T at about 60% over white; the front's (230, 230, 252), T at about 10% over white. Dark Mode: the outline (225, 229, 255), the back's fill (112, 112, 248) and the front's T. The name isn't visibly tinted.
- **The shapes.** The frames are doubled pixels, so they resolve a point, not half of one. Closed, between the outline's centre lines: about 17.1 pt wide and 17.3 pt high, 18.6 by 18.8 pt with the outline; the tab's top runs to about 9.3 pt from the leading side and slopes down 2 pt to the body's top by about 11.3; the front's top edge is about 4.2 pt below the tab's, across the whole width; the outer corners turn over about 3 pt, a radius of 2 to 2.5 pt at the centre line. Open: the back's leading edge leans about 2.6 pt towards the leading side at its top, its tab about 2.2 pt lower than closed and narrower; the front is a parallelogram about 6 pt below the closed tab's top, leaning about 3.7 pt, so it reaches about 3.5 pt past the closed icon's trailing edge.
- **Many tabs.** The author, 2026-12-19: a folder with many tabs opens and closes in the same time as one with few, its rows moving faster; the icon's animation is the same.

## Clair before this change

Recorded the same day with `tests/probe/record.sh` on `sidebar-state.sh`'s "Docs" folder (the recording isn't kept):

- **Opening.** "Counter guide" and "Renamed notes" show at once in their final places, drawn over "Archive" and the split below it, while those slide down over 0.2 s.
- **Closing.** Both vanish in the first frame, leaving a gap under "Docs" that the rows below slide up into.
- **The icon** changes in the first frame.
