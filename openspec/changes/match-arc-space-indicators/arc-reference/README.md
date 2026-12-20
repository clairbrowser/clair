# Arc's Space switcher, from the owner's recordings

Nine screen recordings of Arc, made by the owner on 2026-12-19 and measured frame by frame. The recordings aren't in the repository. They are Retina captures, so 2 pixels are a point, and every size below is in points. Arc had seven Spaces: the first and the last without an icon, the others with an emoji. The owner's Arc switches Spaces with ⌘1 to ⌘9.

| Recording | What it shows |
|---|---|
| `hover tooltip` | the tooltip over three items of a compact strip |
| `resize breakpoints` | the sidebar narrowed from 366 to 164 pt |
| `width 1 hover` | the pointer over the strip at about 165 pt |
| `width 1 keyboard switch` | Spaces switched from the keyboard at about 211 pt |
| `width 2 hover`, `width 2 hover 2` | the pointer over a compact strip at about 224 and 207 pt, showing the first and the fourth Space |
| `width 2 keyboard switch` | Spaces switched from the keyboard at about 274 pt |
| `width 3 hover`, `width 4 hover` | the pointer over a whole strip at about 268 and 327 pt |

Widths marked "about" are estimates: those recordings are cropped to the footer.

## The strip and the sidebar's width

- The strip's room is about the sidebar's width less 83 pt, between the two buttons, which keep their places at every width.
- Whole strip: each item has min(34, room ÷ Spaces) pt, and the items touch. At 34 pt the strip is centred between the buttons. Measured pitch: 34 pt from 366 down to 321 pt, 31.5 at 304, 28.5 at 282, 27 at 274, 26.5 at about 268, 23 at 246, 22 at 238.
- The strip is whole at 237 pt, with items of exactly 22 pt, and compact at 236. The change takes one frame, with no animation. Only narrowing was recorded.
- Compact strip: one wide item of 22.5 pt, and the others share the rest evenly: 20.5 pt each at about 224 pt, 17 at about 207, 9.5 at about 165. All seven Spaces fit at 164 pt, with no clipping and no scrolling. The strip's width doesn't change with which item is the wide one.
- Icons are 15 to 16 pt, the large dot 8 pt and the small dot 4 pt, at every width.
- The current Space's icon has its full colour; the others are grey and dimmed. On a footer of rgb(182, 176, 193), the current Space's dot is rgb(83, 81, 86) and another's rgb(133, 127, 138).

## Under the pointer

Whole strip:

- A rounded fill covers the item, as wide as the item (34 pt at 327 pt, 26.5 at 268) and 32 pt high, with a corner radius of 6 to 7 pt, about 8% black.
- The icon under the pointer takes its full colour; a dot darkens, from rgb(133, 127, 138) to about rgb(105, …).
- Nothing moves or changes size. The current Space's item doesn't change.
- The fill fades in over 150 to 200 ms and out over 120 to 150 ms; the icon takes its colour over about 200 ms, slowing.

Compact strip:

- No fill.
- The item under the pointer takes the wide slot: an icon appears at full size and colour, fading in over the dot in 200 to 250 ms; a Space without an icon shows the large dark dot, growing from the small one.
- The current Space's item gives the wide slot up and becomes a small dot at the same time; an icon scales down to the dot while it fades, in about 150 ms.
- The items between the two slide as the slots change, in 150 to 200 ms, slowing. The others stay.
- Over the current Space's item, the strip is as it is at rest. When the pointer leaves the strip, it goes back to rest the same way.

## The tooltip

- One line in a capsule about 28 pt high, with a soft shadow and no arrow: the Space's name, a chip with a round profile icon and the profile's name, and two key caps, ⌘ and the number.
- About 11 pt before the name, 7.5 between the name and the chip, 6 between the chip and the keys, 3 between the keys, 10 after them. The chip is about 22 pt high.
- It sits above the strip: its bottom edge about 16 pt above the top of the large dot, 20 pt above the strip's middle. Its leading edge is about 8 pt from the window's edge whichever item is under the pointer; it isn't centred on the item or the pointer.
- It appears, in one frame, 400 to 600 ms after the pointer last moved. From one item to the next its content changes in one frame, without hiding. When the pointer leaves, it fades out over about 250 ms.

## Switching Spaces from the keyboard

Whole strip (about 274 pt): nothing moves. The old Space's icon fades to grey as the new one's takes its colour, together, in 180 to 200 ms, slowing; a dot keeps its 8 pt and only changes colour.

Compact strip (about 211 pt):

- The new Space's icon appears at once, at full size and colour.
- The old Space's icon becomes a grey dot of about 7.5 pt, which shrinks to 4 pt in 150 to 180 ms.
- A Space without an icon that becomes current has its dot grow from 4 to 8 pt and darken, in about 150 ms.
- The items between slide about 4 pt as the slots change.

## More Spaces than fit

Not recorded: the owner's description. With more Spaces than the sidebar has room for, the strip is clipped and scrolls sideways, with no scroller showing.

## What the recordings leave open

- **The change from compact to whole while the sidebar is dragged wider.** `resize breakpoints` only narrows: none of its frames is wider than the one before. The recordings at fixed widths show the same strip at each width as the drag does on its way down, whole at about 268 pt and compact at about 224, so the strip follows the width alone; what isn't shown is the frame where a widening drag crosses 22 pt.
- **The tooltip's delay.** Bounded, not measured: 400 to 600 ms after the pointer last moved in `hover tooltip`, where the pointer was on the item as the recording began, and between 330 and 720 ms after the pointer arrived in `width 1 hover`, which has no frames in between. Both agree with Clair's 470 ms.
- **The easing.** Every animation is fastest at its start and slows; the colour's fade was sampled frame by frame (0.13, 0.30, 0.46, 0.61, 0.73, 0.81, 0.87, 0.93, 0.97, 1 of the way). No curve was fitted to it.
- **Another number of Spaces.** Every recording has seven, so that the strip turns compact at 22 pt an item, and not at a sidebar of 237 pt, is inferred.
- **The tooltip near the trailing edge of the screen.**
