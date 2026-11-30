# Design

## Context

The mark is drawn from one geometry in `resources/icon/make_layers.py`, mirrored by `geometry.svg` (design D1 of the archived `design-app-icon` change). The sky is the disc above the horizon, a third of its radius below the centre; below it were three bands. The sun, half the disc's size, shares its centre and is cut by the same bands. In one colour, the sun is set apart from the sky by a ring-shaped gap out to a halo radius. Below 32 px, the vector icons already use two wider bands (`SMALL_BANDS`).

## Goals / Non-Goals

**Goals:** the disc reads as a C, with the sun in its counter, in every form of the mark; the sea is simpler, with two bands.

**Non-Goals:** changing the horizon, the sun, the colours or the size of the mark.

## Decisions

### D1. Two bands

Below the horizon, `BANDS` is now two (gap, height) pairs in disc radii: (0.075, 0.29) and (0.09, 0.212), the last ending at the disc's bottom edge. The gaps widen and the bands thin toward the bottom, as before, so the sea keeps its perspective. The horizon stays a third of the radius below the centre, so the first band still cuts a clear piece off the bottom of the sun. Lowering the horizon to make the two bands equal (round 30 on the concept page) left only a thin crescent of sun in the first band and flattened the sea. `SMALL_BANDS` is unchanged.

### D2. The opening

The sky is cut away right of the disc's vertical centre line, from 0.25 disc radii above the centre down to `HORIZON - SLIVER`, where `SLIVER` is the first gap (on the 1024 px canvas: x ≥ 512, y 412 to 615.33). The sky between the opening and the horizon is the sliver, the C's lower arm. In `make_layers.py` these are `SLOT_X`, `SLOT_TOP` and `SLIVER`; the sky is drawn as one path that turns in at the opening's top, runs down its inner edge, out along the sliver's top to the disc's edge, and round to the horizon.

- **A sliver under the opening.** It gives the C a lower arm in the sky's own colour, so the letter doesn't rely on the bands. With two bands, the right side still shows three lines. Running the opening down to the horizon instead (round 26) made the bands the C's lower arm and the letter looser.
- **The sliver as thick as the first gap.** Sliver and gap then read as one rhythm. Below 32 px the sliver uses `SMALL_SLIVER`, the small first gap, so it doesn't vanish before the gaps do.
- **Inner edge behind the sun.** At every height of the opening the sun is wider than the centre line, so the opening's inner edge is always hidden and its visible edge is the sun's own outline. No sky shows between the sun and the opening.
- **Top at 0.25 radii above the centre.** It matches the owner's sketch, leaves the C's upper arm about as thick as the sky left of the sun, and keeps the opening taller than the sun's radius, so it holds at 32 px.

### D3. One colour

The silhouette's halo is cut by the same opening, so where the halo and the opening overlap nothing is filled, the ring-shaped gap round the sun opens into the C's opening, and it cuts through the sliver like the sky.

## Risks / Trade-offs

- **The sliver at small sizes.** It is under a pixel thick at 32 px in the app icon, which is rendered from the same source by `actool`; there the C's lower arm merges with the first band, and the mark still reads as a C.
- **Icon Composer document.** Only `disc.svg` and `sun.svg` change; `icon.json` is untouched, so the appearances behave as before.
