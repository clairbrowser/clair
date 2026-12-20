# Arc's plus menu: reference stills and measurements

Taken from two screen recordings the author made of Arc on 2026-12-20, one in Light and one in Dark Mode, at 60 frames a second and 2 px per point, of a sidebar 226 pt wide. The stills are frames of those recordings. Arc wasn't probed with `tests/probe/` for this change, so what a recording can't show is listed under "Not known".

Keep these stills. They move with the change when it's archived.

| File | Shows |
|---|---|
| menu-light.jpg | The popover open in Light Mode: six rows in three groups, New Tab highlighted, the arrow over the button, and the button showing a ×. |
| menu-dark.jpg | The same in Dark Mode. |
| opening-light.jpg | Twelve frames in a row, from the frame before the popover shows: it fades in, then the plus turns. |
| closing-light.jpg | Twelve frames in a row as it closes: it fades out, the × still showing. |

## Measurements

In points.

| What | Value |
|---|---|
| The popover's width | 210 |
| Its trailing edge | the plus button's trailing edge |
| Its body's bottom to the button's top | 16 |
| The arrow | about 10 wide and 5 tall, its tip about 3 before the button's centre, 19 from the popover's trailing edge |
| The corners | about 12 |
| Above the first row and below the last | 8 |
| A row | 40 tall |
| Between two groups | 17: 8, a line of 1, and 8 |
| The line | from 12 after the popover's leading edge to 12 before its trailing edge |
| The highlight | the row's height, from 8 after the popover's leading edge to 8 before its trailing edge, with corners of about 8 |
| The icon | about 19 wide, its leading edge 18 from the popover's, centred in the row |
| The title | 13 pt semibold, its leading edge 50 from the popover's |
| The shortcut | 13 pt, its trailing edge 20 from the popover's |
| Six rows in three groups | 290 tall |

## Colours

Arc tints them with the Space's colour, here a violet blue.

| What | Light | Dark |
|---|---|---|
| The surface, opaque | `#FBFBFD` | `#010420` |
| The highlight | `#CBCDFF` | `#282C84` |
| The line | `#CBCCFC` | `#2C2982` |
| The title and the icon | black | white |
| The shortcut | a light tint, about `#B0B3F5` | a grey, about `#5E626D` |
| The button's glyph | `#46414B` | `#97919E` |

## Motion

Counted in frames of 1/60 s.

- **Opening.** The popover shows over about 3 frames: it fades in, and its first frame is a little smaller and lower, growing from the arrow. New Tab's highlight shows from the fourth frame. The plus starts turning about 6 frames after the popover's first, and is a × 3 or 4 frames later, a turn of 45°.
- **While open.** The button's hover fill fades out, though the pointer is still on it.
- **Closing.** The popover fades over about 3 frames, shrinking a little towards the arrow. The × starts turning back 3 or 4 frames after the fade starts and is a plus 2 or 3 frames later, as the hover fill comes back.

## Not known

- Whether the popover opens as the button is pressed or as it's released. The 6 frames before the plus turns could be the length of the click.
- What the keys do, where the highlight goes when the pointer leaves a row, and whether a click outside also reaches what's under it.
- The popover's place in a sidebar narrower than itself.
