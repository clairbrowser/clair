# Dia's hidden sidebar, resized while revealed: reference measurements

Seen on 2026-12-22 in the owner's Dia 1.63.0, driven with `tests/probe/` and read from its accessibility tree and from screen captures at 2 px per point, Light Mode. No screenshots are kept. The window was 1168 × 976 pt at the screen's leading edge, with one profile, two favorites and one tab. Arc could no longer be run, so nothing here is checked against it.

Clair takes from Dia that the revealed sidebar resizes at its trailing edge, within the docked sidebar's limits, and that the width chosen there is the sidebar's everywhere afterwards. It doesn't take Dia's grip, which is 2 pt wide where Clair's docked one is 6, nor Dia's closing of the sidebar by a drag far inwards (design D2, D5).

## Measurements

In points from the window's leading edge. "The list" is the sidebar's scroll view in the accessibility tree, which is as wide as the docked sidebar.

| What | Value |
|---|---|
| The revealed panel | from 3 to 245 with a list 248 wide: the list's width less 3 |
| The grip on the revealed panel | a press at 244 resizes; at 243 it moves the window, as a press on the sidebar's empty room does; at 246 to 254 it does nothing |
| The grip on the docked sidebar, its edge at 248 | a press at 246 resizes; at 248 it does nothing; at 244, 250 and 252 it moves the window or does nothing |
| A drag's slack | a drag of 40 widens the sidebar by 33.5 to 37, and one of 4 by nothing |
| The widest, revealed | 480, from a drag to 1100 |
| The widest, docked | 480, from a drag to 1100 |
| The narrowest | 190: what the sidebar came back at after a drag inwards closed it |

## What the probe showed

- **It resizes where it is.** A drag from the revealed panel's grip changes its width as the pointer moves, and the page under it keeps its size.
- **It stays.** After a drag that ended with the pointer on the new edge, the sidebar was still revealed 1.5 s later. After the drag to 1100, with the pointer some 620 pt past the sidebar's edge, it was still revealed 1.5 s later too: Dia hides it only once the pointer next moves.
- **The width is kept.** Dragged to 309 while revealed, the sidebar was 309 at the next reveal and 309 docked with Cmd+S.
- **A drag far inwards closes it.** A drag of the revealed edge to 30 took the sidebar away, and a drag of the docked edge to 30 hid the sidebar, the page starting at 5. Revealed again, it was 190 wide.

Not measured: a window too narrow for the revealed sidebar at its widest beside the page, and a double-click on the revealed edge.
