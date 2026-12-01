# Clair icon and logos

Everything here is drawn from one geometry: the twilight sun, a disc in twilight colours cut into the letter C, with a whole yellow sun half its size in the C's counter, and below the sun the sea, two lines across the disc. The C's opening is mirrored about the sun's centre. In-app logos shown at 20 to 32 px draw one line, and at 16 px none; the app icon draws two at every size, since Icon Composer takes one design for all sizes. The decisions behind it are in `openspec/changes/archive/2026-11-29-design-app-icon/`, and the behaviour it must have in `openspec/specs/app-icon/spec.md`.

The artwork here (the icon, logos, wordmarks and their rendered and vector forms) is not under the GPLv3: it is all rights reserved, under the terms in `LICENSE` in this directory. The scripts that generate it are GPLv3, like the rest of Clair's code.

## Files

| File | What it is | Made by |
|---|---|---|
| `geometry.svg` | Reference drawing of the mark on Icon Composer's 1024 px canvas | hand |
| `make_layers.py` | Draws the geometry in every vector form below | hand |
| `AppIcon.icon/` | Icon Composer document: `icon.json` plus the `sun.svg` and `disc.svg` layers | `icon.json` by hand, layers by `make_layers.py` |
| `logo.svg`, `logo-one-line.svg`, `logo-no-lines.svg` | In-app colour logo at 48 px and up, at 20 to 32 px, and at 16 px | `make_layers.py` |
| `logo-mono.svg` | The one-colour silhouette, with one line, for the 22 px mono logo | `make_layers.py` |
| `logo-mono-white.svg` | The silhouette in white, for WebUI's dark-mode logo | `make_layers.py` |
| `vector_icons/` | Chromium `.icon` vector icons, at the same paths as Chromium's | `make_layers.py` |
| `webui-product-icon.svg` | The one-colour silhouette on a 24 px canvas, for WebUI's inline `chrome-product` icon | `make_layers.py` |
| `make_wordmark.py` | Writes the wordmark: the mark plus "Clair" in Albert Sans, as outlines | hand |
| `wordmark.svg`, `wordmark-white.svg` | Wordmark with dark text, and with white text | `make_wordmark.py` |
| `product-logos.txt` | Every Chromium file Clair replaces, and its source and size | hand |
| `logos/` | Rendered PNGs, at the same paths as Chromium's | `scripts/render-icon-images.sh` |

The app icon itself (`Assets.car` and `app.icns`) is not committed. `./build.sh prepare` runs `engine/steps/replace-icon-resources.sh`, which compiles it from `AppIcon.icon` with `engine/steps/compile-icon.sh` into `chrome/app/theme/chromium/mac/`, then copies every `product-logos.txt` entry over its Chromium file. If a destination no longer exists in Chromium, `prepare` fails and names the path; update `product-logos.txt` for the new Chromium version.

## Changing the mark

The geometry lives in two places that must agree: the shapes in `geometry.svg` and the constants at the top of `make_layers.py`. Change both, then regenerate everything, from the repository root:

```sh
python3 resources/icon/make_layers.py
python3 -m venv /tmp/clair-fonttools && /tmp/clair-fonttools/bin/pip install fonttools
/tmp/clair-fonttools/bin/python resources/icon/make_wordmark.py
scripts/render-icon-images.sh resources/icon/product-logos.txt resources/icon resources/icon/logos
```

- **Previews:** `make_layers.py --preview <dir>` also writes each `.icon` file back out as an SVG you can open.
- **Font:** `make_wordmark.py` downloads Albert Sans (SIL Open Font License 1.1) from a pinned `google/fonts` commit into `resources/icon/.font-cache/`, which git ignores.
- **Tools:** the render script needs `rsvg-convert` (`brew install librsvg`).

WebUI's `chrome-product` icon is drawn from SVG paths written into Chromium's TypeScript, so no file is copied for it. `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the paths from `webui-product-icon.svg`; after regenerating, replace the paths in both patches with the new ones.

Commit the regenerated files together with the geometry change.

## Editing the icon's look

Open `AppIcon.icon` in Icon Composer (Xcode 26 or later) to tune the sun's gradient, shadows and the light, dark, tinted and clear appearances. Both layers are flat (glass off). The disc's colours are drawn into `disc.svg`, so change them in `make_layers.py`; the sun's come from `icon.json`. Save it from Icon Composer and commit `icon.json`. Icon Composer's 1024 px canvas is the icon tile itself, and the layers fill it at scale 1, so don't move or rescale them there. Size and position belong to the geometry.

The concepts this mark was chosen from are on the owner's private concept page, linked from the change's `design.md`. Rendering a document in any appearance without Icon Composer's window works with its command-line tool, `"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" resources/icon/AppIcon.icon --export-image --output-file out.png --platform macOS --rendition Default --width 1024 --height 1024 --scale 1` (renditions include `Dark`, `ClearLight`, `ClearDark`, `TintedLight` and `TintedDark`). `xcrun ictool` is a different tool.

## Checking the compiled icon

```sh
engine/steps/compile-icon.sh resources/icon/AppIcon.icon /tmp/clair-icon
iconutil -c iconset -o /tmp/clair-icon/app.iconset /tmp/clair-icon/app.icns
open /tmp/clair-icon/app.iconset/icon_128x128@2x.png
```

The disc should be 77% to 79% of the tile's width, 635 to 651 px of the 824 px tile in the 1024 px image, and centred.
