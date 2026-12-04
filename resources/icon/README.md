# Clair icon and logos

Everything here is drawn from one geometry: a disc in twilight colours holding a white letter C, open to the right, with a small yellow sun in the C's counter. In the app icon the C and the sun are Liquid Glass over the flat disc; in one colour the mark is the C and the sun alone. The decisions behind it are in `openspec/changes/archive/2026-11-30-design-app-icon/`, and the behaviour it must have in `openspec/specs/app-icon/spec.md`.

The artwork here (the icon, logos, wordmarks and their rendered and vector forms) is not under the GPLv3: it is all rights reserved, under the terms in `LICENSE` in this directory. The scripts that generate it are GPLv3, like the rest of Clair's code.

## Files

| File | What it is | Made by |
|---|---|---|
| `geometry.svg` | Reference drawing of the mark on Icon Composer's 1024 px canvas | hand |
| `make_layers.py` | Draws the geometry in every vector form below | hand |
| `AppIcon.icon/` | Icon Composer document: `icon.json` plus the `orb.svg`, `c.svg` and `disc.svg` layers | `icon.json` in Icon Composer, layers by `make_layers.py` |
| `logo.svg` | In-app colour logo: the disc, a white C and the sun, flat | `make_layers.py` |
| `logo-mono.svg` | The one-colour mark: the C and the sun, without the disc | `make_layers.py` |
| `logo-mono-white.svg` | The one-colour mark in white, for WebUI's dark-mode logo | `make_layers.py` |
| `vector_icons/` | Chromium `.icon` vector icons, at the same paths as Chromium's | `make_layers.py` |
| `webui-product-icon.svg` | The one-colour mark on a 24 px canvas, for WebUI's inline `chrome-product` icon | `make_layers.py` |
| `make_wordmark.py` | Writes the wordmark: the mark plus "Clair" in Albert Sans, as outlines | hand |
| `wordmark.svg`, `wordmark-white.svg` | Wordmark with dark text, and with white text | `make_wordmark.py` |
| `product-logos.txt` | Every Chromium file Clair replaces, and its source and size | hand |
| `logos/` | Rendered PNGs, at the same paths as Chromium's | `scripts/assets/render-icon-images.sh` |
| `concepts/` | The two candidate icons of the `redesign-app-icon-as-cabbit` change, until one is chosen (see its `README.md`) | `concepts/make_cabbit.py` |

The app icon itself (`Assets.car` and `app.icns`) is not committed. `./build.sh prepare` runs `engine/steps/replace-icon-resources.sh`, which compiles it from `AppIcon.icon` with `engine/steps/compile-icon.sh` into `chrome/app/theme/chromium/mac/`, then copies every `product-logos.txt` entry over its Chromium file. If a destination no longer exists in Chromium, `prepare` fails and names the path; update `product-logos.txt` for the new Chromium version.

## Changing the mark

The geometry lives in two places that must agree: the shapes in `geometry.svg` and the constants at the top of `make_layers.py`. Change both, then regenerate everything, from the repository root:

```sh
python3 resources/icon/make_layers.py
python3 -m venv /tmp/clair-fonttools && /tmp/clair-fonttools/bin/pip install fonttools
/tmp/clair-fonttools/bin/python resources/icon/make_wordmark.py
scripts/assets/render-icon-images.sh resources/icon/product-logos.txt resources/icon resources/icon/logos
```

- **Previews:** `make_layers.py --preview <dir>` also writes each `.icon` file back out as an SVG you can open.
- **Font:** `make_wordmark.py` downloads Albert Sans (SIL Open Font License 1.1) from a pinned `google/fonts` commit into `resources/icon/.font-cache/`, which git ignores.
- **Tools:** the render script needs `rsvg-convert` (`brew install librsvg`).

WebUI's `chrome-product` icon is drawn from SVG paths written into Chromium's TypeScript, so no file is copied for it. `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the paths from `webui-product-icon.svg`; after regenerating, replace the paths in both patches with the new ones.

Commit the regenerated files together with the geometry change.

## Editing the icon's look

Open `AppIcon.icon` in Icon Composer (Xcode 26 or later) to tune the glass, the colours, the shadows and the light, dark, tinted and clear appearances. The C and the sun are Liquid Glass; the disc is flat. The disc's colours are drawn into `disc.svg`, so change them in `make_layers.py`; the C's and the sun's come from `icon.json`. Save it from Icon Composer and commit `icon.json`. Icon Composer's 1024 px canvas is the icon tile itself, and the layers fill it at scale 1, so don't move or rescale them there. Size and position belong to the geometry.

The concepts this mark was chosen from are on the owner's private concept page, linked from the change's `design.md`. Rendering a document in any appearance without Icon Composer's window works with its command-line tool, `"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" resources/icon/AppIcon.icon --export-image --output-file out.png --platform macOS --rendition Default --width 1024 --height 1024 --scale 1` (renditions include `Dark`, `ClearLight`, `ClearDark`, `TintedLight` and `TintedDark`). `xcrun ictool` is a different tool.

## Checking the compiled icon

```sh
engine/steps/compile-icon.sh resources/icon/AppIcon.icon /tmp/clair-icon
iconutil -c iconset -o /tmp/clair-icon/app.iconset /tmp/clair-icon/app.icns
open /tmp/clair-icon/app.iconset/icon_128x128@2x.png
```

The disc should be 77% to 79% of the tile's width, 635 to 651 px of the 824 px tile in the 1024 px image, and centred.
