# Design

## Context

The twilight sun's geometry is design D1 of `design-app-icon` (archived in `openspec/changes/archive/2026-11-29-design-app-icon/`): a disc of radius 1, a sun of radius 0.5 at the same centre, a horizon a third of the radius below it, and three bands below the horizon. `resources/icon/make_layers.py` draws every form of the mark from those numbers, and `resources/icon/geometry.svg` is the hand-drawn reference. The owner's sketch for this change (2026-11-30) shows a solid sky with a rectangular slot cut into its right side, ending just above the horizon, and the bands unchanged.

## Goals / Non-Goals

**Goals:**
- The disc reads as a C at every size where the sun is distinct, from the Dock down to the 16 px vector icons.
- One geometry still drives every form of the mark.

**Non-Goals:**
- Changing the bands, the sun or the colours.

## Decisions

### D1. The slot

In disc radii, with y pointing down, the slot removes the sky where x ≥ 0.46 and −0.25 ≤ y ≤ horizon − 0.065:
- **Inner edge, x = 0.46:** just inside the sun's right edge (0.5), so the sun fills the C's counter and no sliver of sky shows between them.
- **Top, y = −0.25:** a quarter of the radius above the centre, which leaves the C's upper arm a little thicker than the sun's top margin, as in the owner's sketch.
- **Bottom, the first gap above the horizon:** the sky left below the slot is a sliver as thick as the first gap (0.065), so it reads as another line above the bands. Below 32 px, where the gaps widen (`SMALL_BANDS`), the sliver uses the wider first gap (0.11) so it doesn't drop under a pixel.

The sun and the bands aren't cut by the slot. On the 1024 px canvas the slot runs from x 696 to the disc's edge, between y 412 and y 619.33.

**Alternatives considered** (rendered 2026-11-30): a ring-shaped C with a gap round the sun, and symmetric wedges cut through the bands. The ring broke the bands into uneven pieces, and the wedges chopped the bands diagonally; the owner's sketch kept them whole.

### D2. The one-colour silhouette

The silhouette fills the disc, the halo and the sun even-odd, so the halo's ring cuts a gap round the sun. The halo is notched by the same slot as the disc. Otherwise the part of the halo inside the slot would fill on its own and show as a fragment in the opening.

### D3. Regeneration

`make_layers.py` draws the sky as one path, round the circle with the slot's three straight edges, and leaves the other slabs as before. `geometry.svg` clips the disc with the slot and the sun without it. Everything else follows `resources/icon/README.md`'s "Changing the mark": regenerate the layers, the wordmark and the PNGs, then copy the new `webui-product-icon.svg` path into both WebUI patches.

## Risks / Trade-offs

- **The C at 16 px** → the slot is about 4 px tall there and the sliver about 1 px. If it blurs, widen `SMALL_NOTCH`'s sliver; the spec already allows the bands to blur at 16 px.
