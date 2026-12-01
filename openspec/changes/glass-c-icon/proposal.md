# Proposal

## Why

The C-cut twilight sun (`cut-sky-into-c`) is flat vector shapes on the system tile, and in the Dock it looks like a cheap sticker next to macOS's own Liquid Glass icons. On 2026-11-30 the owner explored glass versions on the concept page and in Icon Composer, and chose a round 17 variant: the twilight disc with a white glass C and a small glass sun in its counter, the C thin enough and far enough from the sun that the dawn colours still show at small Dock sizes. They saved it in Icon Composer as `Clair-round17-orb-smaller-10-C110.icon`.

## What Changes

- Replace the mark. The disc is whole and flat in its twilight gradient, with no cut and no lines. On it sits a white letter C, a ring with round ends open to the right, and a small yellow sun in the C's counter. The C and the sun are Liquid Glass with soft shadows; the C is a little translucent.
- Proportions: the C's outer radius is about three quarters of the disc's (297 of 400 on the 1024 px canvas), the C is 110 px thick, and the sun's radius is 102 px, leaving 85 px of disc between them and about 100 px outside the C. The C and the sun share a centre 10 px right of the disc's.
- The app icon takes the owner's Icon Composer document as saved: its `icon.json` and its glass, shadow and translucency settings.
- In-app logos: the colour logo is the same mark, flat. The one-colour logo is the C and the sun alone, since a one-colour disc would swallow the sun. With no lines, the small-size variants with one line or none are gone: every form is drawn from one geometry at every size.
- Every form of the mark changes with it: the Icon Composer layers, the colour and one-colour logos, the wordmark, the rendered PNGs, the Chromium vector icons and WebUI's inline product icon.

## Capabilities

### Modified Capabilities
- `app-icon`: the mark becomes the glass C on the twilight disc; its proportions, appearances, small-size legibility, logos and wordmark are restated for it; the C-cut, line and small-line requirements are removed; a requirement keeps the dawn colours visible around the sun and the C.

## Impact

- `resources/icon/make_layers.py`, `make_wordmark.py`, `geometry.svg`, `product-logos.txt` and `AppIcon.icon/`, and every file they generate. `logo-one-line.svg`, `logo-no-lines.svg` and `AppIcon.icon/Assets/sun.svg` are removed; `AppIcon.icon/Assets/c.svg` and `orb.svg` are added.
- `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the new WebUI path, so the engine key changes and the engine needs a rebuild.
