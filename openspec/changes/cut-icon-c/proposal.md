# Proposal

## Why

The twilight sun (`design-app-icon`, archived 2026-11-29) reads as *clair*, light at the horizon, but nothing in it points to the name. The owner asked to cut the right side of the sky out so the disc becomes the letter C, with the sun in its counter, keeping the three bands as they are. Rounds 17 and 21 of the concept page tied a C to the name but crowded the sun. Cutting the C out of the sky itself keeps the sun as it is.

## What Changes

- The disc gets a slot on its right side, above the horizon: from just inside the sun's right edge to the disc's edge, between a quarter of the radius above the centre and a sliver above the horizon. What's left of the sky reads as a C, and the sky below the slot is a thin sliver above the horizon, as thick as the first gap.
- The sun, the bands, the colours, the proportions and the Icon Composer document's settings don't change.
- Every form of the mark is regenerated from `make_layers.py`: the Icon Composer layers, the colour and one-colour logos, the wordmark, the rendered PNGs, Chromium's vector icons, and the WebUI path in `helium/webui-logo-icons.patch` and `clair/settings-logo-icons.patch`.

Out of scope:
- any other change to the mark: band count, sun size or colours
- the concept page and the `.icon` concept files in the owner's Downloads folder

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app-icon`: adds "C-shaped disc", the slot that turns the disc into a C. "Clair mark as the application icon" is unchanged.

## Impact

- **Code:** `resources/icon/` (`make_layers.py`, `geometry.svg`, `README.md` and every generated file) and the two WebUI logo patches.
- **Engine:** the icon and logos are compiled-in branding and the patches are engine inputs, so the engine key changes and the engine needs a rebuild.
- **Release notes:** a Changie fragment, since users see the new icon.
