# Proposal

## Why

The twilight sun says *clair*, light at the horizon, but nothing in it points to the name itself. On 2026-11-30 the owner asked for the sky to be cut into the letter C around the sun, from their own sketch, and after comparing versions on the concept page chose a balanced C holding a whole sun above a sea of two equal lines (round 35, with 26 px lines).

## What Changes

- Cut the twilight disc's sky away on the right, from the sun out to the disc's edge, between 0.29 of the disc's radius above the centre and as far below it. The disc reads as a C, mirrored about the sun's centre: the sky above the opening is its upper arm, the sky left of the sun its back, and the sky below the opening its lower arm. The sun fills the C's counter.
- Make the sun whole: the sea moves below it, so nothing cuts it.
- Simplify the sea to two lines of equal thickness, the first a line's thickness below the sun, so it never touches it. The two bands share the rest of the disc, the lower one a little thinner.
- Draw fewer lines on small in-app logos, where thin lines blur: one wider line at 20 to 32 px, and none at 16 px and below. The app icon keeps two lines at every size, because Icon Composer takes one design for all sizes and has no size-specific artwork.
- The colours and the proportions are unchanged.
- Every form of the mark changes with it: the Icon Composer layers, the colour and one-colour logos, the wordmark, the rendered PNGs, the Chromium vector icons and WebUI's inline product icon.

## Capabilities

### Modified Capabilities
- `app-icon`: the mark's sun is whole and its sea is two equal lines; the disc is cut into a C; small in-app logos draw one line or none; small-size legibility is restated for the new sea.

## Impact

- `resources/icon/make_layers.py`, `make_wordmark.py`, `geometry.svg` and `product-logos.txt`, and every file they generate, including the new `logo-one-line.svg` and `logo-no-lines.svg`.
- `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the new WebUI path, so the engine key changes and the engine needs a rebuild.
