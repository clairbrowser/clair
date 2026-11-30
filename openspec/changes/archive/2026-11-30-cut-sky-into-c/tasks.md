# Tasks

Tasks marked **(owner)** need the repository owner, because they need Icon Composer, a visual judgment, or a Mac running a specific macOS version.

## 1. Artwork

- [x] 1.1 Draw the sea from `SEAS` with two, one or no lines (design D1), the mirrored opening (D2) and the halo cut with it (D3) in `make_layers.py`, `geometry.svg`, `make_wordmark.py` and `product-logos.txt`. Verify that the regenerated `disc.svg` turns in at (512, 396) and runs down to (512, 628), that its lines start at y 738 and 830, each 26 px, that `sun.svg` is a whole circle, and that a render of `geometry.svg` matches the layers. Done 2026-11-30.
- [x] 1.2 Regenerate the layers, logos, wordmark, PNGs and vector icons, and copy the new `webui-product-icon.svg` path into `helium/webui-logo-icons.patch` and `clair/settings-logo-icons.patch`. Verify, with `ictool` and `rsvg-convert`, that the light, dark, tinted and clear renders show the C with a whole sun and two lines, that the 48 px and larger logos have two lines, the 20 to 32 px forms (24 and 32 px logos, 22 px mono logo, wordmark, 24 and 32 px vector icons, WebUI icon) one, and the 15 and 16 px forms none, and that the old path appears nowhere in `engine/`. Done 2026-11-30.
- [x] 1.3 **(owner)** Open `AppIcon.icon` in Icon Composer and check the light, dark, tinted and clear previews. Verify that it opens without warnings and that the disc reads as a C. Done by the owner 2026-11-30.

## 2. Engine

- [x] 2.1 Build the engine for the branch with `engine.yml`. Verify that both patches apply in the patch check and the engine builds. Done 2026-11-30: run 46522311863 applied `webui-logo-icons.patch` and `settings-logo-icons.patch`, compiled the icon and published `chromium-engine-c806d1e33642d9dd`; the patch check passed. After the merge, `main`'s engine (`chromium-engine-4502ca216078ee5a`, run 46535401129) built too.
- [x] 2.2 On a package of that engine, open About Clair, `chrome://settings/help`, `chrome://version` and the settings menu's About Clair item. Verify that each shows the C-shaped mark (colour, wordmark or one-colour silhouette, as before) and no Chromium logo. Done 2026-11-30 on a test copy of `main` (`tests/probe/launch-clair.sh`): About Clair shows the new app icon, `chrome://settings/help` the colour logo, `chrome://version` the wordmark, and the settings menu the one-colour mark in its header and About Clair item; none shows Chromium's logo. A copy launched before from the same path with the same build number first showed the old icon from macOS's icon cache, until its registration was refreshed (`lsregister -f`).
