# Design

## Context

The mark is drawn from one geometry in `resources/icon/make_layers.py`, mirrored by `geometry.svg` (design D1 of the archived `design-app-icon` change). Before this change the sky was the disc above a horizon a third of its radius below the centre, with three bands below it, and the sun, half the disc's size and sharing its centre, was cut by the same bands. In one colour, the sun is set apart from the sky by a ring-shaped gap out to a halo radius. Below 32 px, the vector icons already used two wider bands.

Icon Composer documents can vary a layer by appearance, idiom (square or circular icons), localization and text direction, but not by size: the system renders every size of the app icon from the one design. Only the in-app forms of the mark, which `make_layers.py` writes per size, can change with size.

## Goals / Non-Goals

**Goals:** the disc reads as a balanced C with the sun in its counter, in every form of the mark; the sun is whole; the sea is two even lines that never touch the sun; small in-app logos stay clean.

**Non-Goals:** changing the colours or the size of the mark; size-specific artwork for the app icon.

## Decisions

### D1. The sea

In `make_layers.py`, `SEAS` maps a number of lines to (horizon, bands), where the horizon is the top of the first line and each band is (the line above it, its height), the last ending at the disc's bottom edge:

| Lines | Used for | Line thickness | First line | Bands |
|---|---|---|---|---|
| 2 | the app icon at every size; in-app logos at 48 px and up | 0.065 of the radius (26 px on the 1024 px tile) | 0.065 below the sun | 0.165, 0.14 |
| 1 | in-app logos at 20 to 32 px | 0.11 | 0.11 below the sun | the rest of the disc |
| 0 | in-app logos at 16 px and below | none | none | none |

- **Equal lines.** When the sea took a third of the disc, lines that widened toward the bottom suggested perspective. In a narrow sea, a difference of a few pixels reads as a mistake, so both lines are the same. The lower band stays a little thinner; it is a curved segment of the disc, so the sea still thins toward the bottom.
- **The first line clear of the sun.** A line touching or nearly touching the sun reads as its bottom cut off by accident, and a strip of sky narrower than a line closes at Dock sizes. So the sky under the sun is as tall as a line.
- **26 px lines.** 30 px lines were tried too. At 128 px and up the thinner lines leave fuller bands, and below 64 px either thickness merges into one light strip.
- **Fewer lines when small.** `lines_for(size)` gives 2 at 48 px and up, 1 from 20 px, and 0 below, counted at 1x: a 200 percent image takes its 100 percent size's mark. The one line is wider, as the small gaps were before, so it is still more than a pixel at 20 px. The wordmark's mark is 28 px, so it has one line; the one-colour logos, shown at 22 to 32 px, also have one.

### D2. The opening

The sky is cut away right of the disc's vertical centre line, from `SLOT_TOP`, 0.29 of the radius above the centre, to as far below it (on the 1024 px canvas: x ≥ 512, y 396 to 628). The sky between the opening and the horizon is the C's lower arm. The sky is drawn as one path that turns in at the opening's top, runs down its inner edge, out along its bottom to the disc's edge, and round to the horizon, or with no lines, round the bottom of the disc.

- **Mirrored about the sun's centre.** Each arm meets the opening at mirrored heights, so the letter is balanced whatever the sea. A thin sliver under the opening made the C lopsided, and running the opening down to the horizon made the bands its lower arm.
- **0.29 of the radius.** Wider than a quarter of the radius, so the mouth reads clearly at 32 and 16 px, without thinning the arms much.
- **Inner edge behind the sun.** At every height of the opening the sun is wider than the centre line, so the opening's inner edge is always hidden and its visible edge is the sun's own outline.

### D3. One colour

The silhouette's halo is cut by the same opening, so where the halo and the opening overlap nothing is filled and the ring-shaped gap round the sun opens into the C. Below the sun the ring reaches the first line and joins it.

## Risks / Trade-offs

- **Lines at Dock sizes.** Around 48 to 64 px a 26 px line is between one and two pixels, so it shows as a soft gap; at 32 px and below the two lines merge into one light strip under the sun. The C and the sun stay clear at every size.
- **The sunset reads less.** The sun no longer dips into the water, so the mark reads as a C holding the sun above the sea; the twilight colours and the sea still carry the horizon.
- **Icon Composer document.** Only `disc.svg` and `sun.svg` change; `icon.json` is untouched, so the appearances behave as before.
