# Arc's folder popover in motion: reference frames and measurements

Probed on 2026-12-20 in Arc 1.177.0 with `tests/probe/`, at 2 px per point, Light Mode, in a 1030 × 975 pt window with a 228 pt sidebar. The closed folder "1" is the author's, with two tabs. The page under the popover is `tests/probe/pages/colour.html`, whose blue (122, 185, 240) shows how much of the page comes through. Each hover was a real pointer move with `tools/mouse`, recorded with `record.sh`; its time zero is the frame where the folder's row first shows its hover. The recordings' frames come about every 33 to 50 ms where the screen changes.

Keep these. They move with the change when it's archived.

| File | Shows |
|---|---|
| motion.jpg | Top: the last frame before the popover, its first frame (smaller and about 70% opaque) and the popover grown. Bottom: the popover at rest, shrinking away after the pointer left, and gone. |
| popover-over-blue.jpg | The popover at rest over the blue page. |

## Measurements

| What | Value |
|---|---|
| The row's hover to the popover's first frame | 416, 466, 450 and 483 ms over four recordings, about 450 |
| Its first frames | 14% opaque at 416 ms, 87% 50 ms later, whole 100 ms later; or 44%, 92%, whole, 50 ms apart |
| Its size as it grows | 86% of its width and 83% of its height at 44% opacity, 98% at 92%: from about three quarters, with its scale following its opacity |
| Where it grows from | its leading edge, beside the sidebar, about level with the row: its leading edge moved 3 pt while its trailing edge moved 31 |
| The pointer leaving the row to the fade's start | 83 to 133 ms |
| The fade | 81%, 29% and gone, about 35 ms apart: about 0.1 s, shrinking as it fades |
| The surface over the blue page | (231, 246, 251): about 70% white over the material's (175, 225, 242), or 85% white over the page |
| The line under the field to the first row's pill | 4 pt; the last pill to the bottom edge, 2.5 to 4 pt |

## Clair before this change, measured the same way

| What | Value |
|---|---|
| The row's hover to the popover's first frame | 784 to 984 ms, already whole: no animation reached the screen |
| The pointer leaving to the popover gone | 430 to 500 ms |
| The surface over the blue page | (175, 225, 242) |
| The gaps | 7 pt above the first pill, 3 pt below the last |

## Not observed

- Dark Mode.
- The motion when the popover moves straight from one folder to another.
