# Tasks

Tasks marked **(owner)** need the repository owner, because they need Icon Composer or a visual judgment.

## 1. Artwork

- [x] 1.1 Draw the disc, the C and the sun (design D1) in `make_layers.py` and `geometry.svg`, and install the owner's `icon.json` (D2). Verify that `AppIcon.icon/Assets/c.svg` matches the C of the owner's `Clair-round17-orb-smaller-10-C110.icon`, and that `ictool` renders the repository's document like the owner's in the light, dark, tinted and clear appearances, apart from edge anti-aliasing. Done 2026-11-30: the C's path is the same to 0.01 px; at most 0.3% of channels differ, by at most 51 of 255, all on circle edges.
- [x] 1.2 Regenerate the logos, wordmark, PNGs and vector icons (D3, D4), drop `logo-one-line.svg`, `logo-no-lines.svg` and `sun.svg`, and copy the new `webui-product-icon.svg` path into `helium/webui-logo-icons.patch` and `clair/settings-logo-icons.patch`. Verify with `rsvg-convert` that the colour logo, the one-colour and white logos, the wordmarks, every PNG and the 16 to 32 px vector icons show the mark, and that the old path appears nowhere in `engine/`. Done 2026-11-30.
- [x] 1.3 **(owner)** Open `resources/icon/AppIcon.icon` in Icon Composer. Verify that it opens without warnings and looks as saved. Done by the owner 2026-11-30.

## 2. Engine

- [x] 2.1 Build the engine for the branch with `engine.yml`. Verify that both patches apply in the patch check and the engine builds. Done 2026-11-30: run 46567203356 applied `webui-logo-icons.patch` and `settings-logo-icons.patch`, compiled the icon and published `chromium-engine-464ac005e2422d73`; the patch check passed.
- [ ] 2.2 On a package of that engine, open About Clair, `chrome://settings/help`, `chrome://version` and the settings menu's About Clair item. Verify that each shows the new mark (app icon, colour logo, wordmark, or one-colour C and sun) and no Chromium logo. Done 2026-11-30 on a test copy (`tests/probe/launch-clair.sh`): `chrome://settings/help` shows the colour logo, `chrome://version` the wordmark, and the settings menu the one-colour C and sun in its header and About Clair item; none shows Chromium's logo. The package's `Assets.car` holds the new `c`, `disc` and `orb` layers and its `app.icns` the new icon, but the test copy's About window showed an old icon that macOS's Icon Services had cached for the bundle ID, which refreshing its registration didn't clear. Open: the About window is still to be seen showing the new icon.
