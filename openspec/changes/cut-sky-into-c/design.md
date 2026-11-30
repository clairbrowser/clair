# Design

## Context

The mark is drawn from one geometry in `resources/icon/make_layers.py`, mirrored by `geometry.svg` (design D1 of the archived `design-app-icon` change). The sky is the disc above the horizon, a third of its radius below the centre; below it are three bands. The sun, half the disc's size, shares its centre and is cut by the same bands. In one colour, the sun is set apart from the sky by a ring-shaped gap out to a halo radius.

## Goals / Non-Goals

**Goals:** the disc reads as a C, with the sun in its counter, in every form of the mark; the right side of the disc shows only the three bands below the opening.

**Non-Goals:** changing the bands, the sun, the colours or the size of the mark.

## Decisions

### D1. The opening

The sky is cut away right of the disc's vertical centre line, from 0.25 disc radii above the centre down to the horizon (on the 1024 px canvas: x ≥ 512, y 412 to 645.33). In `make_layers.py` these are `SLOT_X` and `SLOT_TOP`, and the sky is drawn as one path that turns in at the opening's top, runs down its inner edge to the horizon, and back across.

- **Down to the horizon.** The opening's bottom is the horizon, so it runs into the first gap and the bands form the C's lower arm. Leaving a sliver of sky under the opening would add a fourth line on the right, over the three bands.
- **Inner edge behind the sun.** At every height of the opening the sun is wider than the centre line (its half-width is 0.37 disc radii even at the horizon), so the opening's inner edge is always hidden and its visible edge is the sun's own outline. An inner edge further right would show a wedge of sky between the sun and the opening near the horizon.
- **Top at 0.25 radii above the centre.** It matches the owner's sketch, leaves the C's upper arm about as thick as the sky left of the sun, and keeps the opening a little taller than the sun's radius, so it holds at 32 px.

### D2. One colour

The silhouette's halo is cut by the same opening, so where the halo and the opening overlap nothing is filled, and the ring-shaped gap round the sun opens into the C's opening. The small (below 32 px) silhouette uses the same opening with its wider gaps.

## Risks / Trade-offs

- **The C's lower arm is broken into bands.** It reads as a C at 32 px and larger; at 16 px the bands blur into one lower arm, which still reads as a C.
- **Icon Composer document.** Only `disc.svg` changes; `icon.json` is untouched, so the appearances behave as before.
