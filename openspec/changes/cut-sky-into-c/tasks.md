# Tasks

Tasks marked **(owner)** need the repository owner, because they need Icon Composer, a visual judgment, or a Mac running a specific macOS version.

## 1. Artwork

- [x] 1.1 Change `BANDS` to two bands (design D1), cut the opening and the sliver (D2) in `make_layers.py` and `geometry.svg`, and cut the silhouette's halo with them (D3). Verify that the regenerated `disc.svg` turns in at (512, 412), runs down to (512, 615.33) and out to the disc's edge, that it has two bands, and that a render of `geometry.svg` matches the layers. Done 2026-11-30.
- [x] 1.2 Regenerate the layers, logos, wordmark, PNGs and vector icons, and copy the new `webui-product-icon.svg` path into `helium/webui-logo-icons.patch` and `clair/settings-logo-icons.patch`. Verify, with `ictool` and `rsvg-convert`, that the light, dark, tinted and clear renders, the colour and one-colour logos, and the 16 px and 24 px vector icons all show the C with the sun in its counter, the sliver under the opening and two bands, and that the old path appears nowhere in `engine/`. Done 2026-11-30.
- [ ] 1.3 **(owner)** Open `AppIcon.icon` in Icon Composer and check the light, dark, tinted and clear previews. Verify that it opens without warnings and that the disc reads as a C.

## 2. Engine

- [ ] 2.1 Build the engine for the branch with `engine.yml`. Verify that both patches apply in the patch check and the engine builds.
- [ ] 2.2 On a package of that engine, open About Clair, `chrome://settings/help`, `chrome://version` and the settings menu's About Clair item. Verify that each shows the C-shaped mark (colour, wordmark or one-colour silhouette, as before) and no Chromium logo.

## 3. Checks on the built app

- [ ] 3.1 **(owner)** On macOS 26, install the package and check the Dock, Finder (including list view at 16 px) and Cmd+Tab in the light, dark, tinted and clear appearances. Verify the "C-shaped disc" scenarios at 32 px and larger, the two bands, and that the sun stays distinct from the disc at 16 px.
