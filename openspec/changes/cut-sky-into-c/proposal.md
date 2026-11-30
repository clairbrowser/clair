# Proposal

## Why

The twilight sun says *clair*, light at the horizon, but nothing in it points to the name itself. On 2026-11-30 the owner asked for the sky to be cut into the letter C around the sun, from their own sketch, with the lines below the horizon kept to three.

## What Changes

- Cut the twilight disc's sky away on the right, from the sun out to the disc's edge, between a quarter of the disc's radius above the centre and the horizon. The disc then reads as a C: the sky above the opening is its upper arm, the sky left of the sun its back, and the three bands its lower arm. The sun fills the C's counter.
- The opening runs straight into the first gap, so no sliver of sky is left under it and the right side shows only the three bands.
- The sun, the bands, the colours and the proportions are unchanged.
- Every form of the mark changes with it: the Icon Composer layers, the colour and one-colour logos, the wordmark, the rendered PNGs, the Chromium vector icons and WebUI's inline product icon.

## Capabilities

### Modified Capabilities
- `app-icon`: adds the requirement that the disc is cut into a C.

## Impact

- `resources/icon/make_layers.py` and `geometry.svg`, and every file they generate.
- `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the new WebUI path, so the engine key changes and the engine needs a rebuild.
