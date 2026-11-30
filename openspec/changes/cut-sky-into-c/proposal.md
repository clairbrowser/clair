# Proposal

## Why

The twilight sun says *clair*, light at the horizon, but nothing in it points to the name itself. On 2026-11-30 the owner asked for the sky to be cut into the letter C around the sun, from their own sketch, and after comparing versions on the concept page chose one with a simpler sea of two bands and a thin sliver of sky under the C's opening (round 27).

## What Changes

- Cut the twilight disc's sky away on the right, from the sun out to the disc's edge, from a quarter of the disc's radius above the centre down to a thin sliver of sky above the horizon. The disc then reads as a C: the sky above the opening is its upper arm, the sky left of the sun its back, and the sliver its lower arm. The sun fills the C's counter.
- Simplify the sea from three bands to two, still thinner toward the bottom, so the right side of the disc shows three lines in all: the sliver and the two bands.
- The sun, the colours and the proportions are unchanged.
- Every form of the mark changes with it: the Icon Composer layers, the colour and one-colour logos, the wordmark, the rendered PNGs, the Chromium vector icons and WebUI's inline product icon.

## Capabilities

### Modified Capabilities
- `app-icon`: the mark has two bands instead of three, and a new requirement cuts the disc into a C.

## Impact

- `resources/icon/make_layers.py` and `geometry.svg`, and every file they generate.
- `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the new WebUI path, so the engine key changes and the engine needs a rebuild.
