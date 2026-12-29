# Clair icon and logos

The mark is Clair the cabbit, a cat with a rabbit's ears, on a colourful tile: a wide cat's head with cheek tufts and forehead stripes, two long rabbit's ears, and a cat's body whose front paws rest on the tile's bottom edge. The app icon is five drawings of it, simpler as they get smaller, and macOS shows each size its own. In one colour the mark is the head and ears as a silhouette, with the eyes cut out. The behaviour it must have is in `openspec/specs/app-icon/spec.md`.

The artwork here (the icon, logos, wordmarks and their rendered and vector forms) is not under the GPLv3: it is all rights reserved, under the terms in `LICENSE` in this directory. The scripts that generate it are GPLv3, like the rest of Clair's code.

## Files

| File | What it is | Made by |
|---|---|---|
| `make_icon.py` | Draws the mark in every vector form below. The only source of its geometry and colours | hand |
| `drawings/` | The app icon's five drawings on its 1024 px canvas: `large.svg`, `dock.svg`, `mid.svg`, `small.svg` and `tiny.svg` | `make_icon.py` |
| `app-icon-images.txt` | The app icon's ten images, and the drawing and size of each | hand |
| `AppIcon.appiconset/` | The app icon: `Contents.json` and the ten PNGs it names | `Contents.json` by hand, PNGs by `scripts/assets/render-icon-images.sh` |
| `logo-large.svg`, `logo.svg`, `logo-mid.svg`, `logo-small.svg`, `logo-tiny.svg` | In-app colour logo: the "large", "dock", "mid", "small" and "tiny" drawings, cropped to the tile | `make_icon.py` |
| `logo-mono.svg` | The one-colour mark: the head and ears, with the eyes cut out | `make_icon.py` |
| `logo-mono-white.svg` | The one-colour mark in white, for WebUI's dark-mode logo | `make_icon.py` |
| `logo-mono-large.svg` | The `large` drawing in one colour, without its tile: the outline of the body, paws, head, ears and the whiskers' tips, with the details cut out. The new tab page shows it as a template image in Dark Mode | `make_icon.py` |
| `logo-mono-tile.svg` | `logo-mono-large.svg` the other way round: the tile in one colour, with the character cut out of it. The new tab page shows it as a template image in Light Mode | `make_icon.py` |
| `logo-mono-sunglasses.svg` | `logo-mono-large.svg` with sunglasses over the eyes. The new tab page shows it as a template image in an incognito window, which is always dark, so it has no tile version | `make_icon.py` |
| `vector_icons/` | Chromium `.icon` vector icons, at the same paths as Chromium's | `make_icon.py` |
| `webui-product-icon.svg` | The one-colour mark on a 24 px canvas, for WebUI's inline `chrome-product` icon | `make_icon.py` |
| `make_wordmark.py` | Writes the wordmark: the colour logo plus "Clair" in Albert Sans, as outlines | hand |
| `wordmark.svg`, `wordmark-white.svg` | Wordmark with dark text, and with white text | `make_wordmark.py` |
| `product-logos.txt` | Every Chromium file Clair replaces, and its source and size | hand |
| `logos/` | Rendered PNGs, at the same paths as Chromium's | `scripts/assets/render-icon-images.sh` |

The compiled app icon (`Assets.car` and `app.icns`) is not committed. `./build.sh prepare` runs `engine/steps/replace-icon-resources.sh`, which compiles it from `AppIcon.appiconset` with `engine/steps/compile-icon.sh` into `chrome/app/theme/chromium/mac/`, then copies every `product-logos.txt` entry over its Chromium file. If a destination no longer exists in Chromium, `prepare` fails and names the path; update `product-logos.txt` for the new Chromium version.

## The five drawings

| Drawing | Icon sizes | What it shows |
|---|---|---|
| `large` | 256, 512 and 1024 px | Everything: whiskers, toe lines, two highlights in each eye |
| `dock` | 128 px | No whiskers or toe lines, one highlight, a bolder face |
| `mid` | 64 px | The same, bolder again |
| `small` | 32 px | The head and ears alone, grown to fill the tile |
| `tiny` | 16 px | The same without the nose or the pink in the ears |

The Cmd+Tab app switcher shows icons at 128 pt, which is the 256 px image on a Retina display, so it and everything larger get the `large` drawing. A Retina Dock at up to 64 pt draws from the 128 px image, the `dock` drawing; a larger one draws from the 256 px image. The in-app logos use the drawing nearest their size, as `product-logos.txt` lists.

## Changing the mark

Everything is in `make_icon.py`:

- **The tile's colours:** `BASE` and `BLOBS` at the top, a pale base under five soft blobs of colour. Changing them recolours every drawing and logo.
- **The character:** the head and ears are the `HEAD_…` and `EAR_…` constants, which the one-colour mark shares, and the rest is in `cabbit()`.
- **What each size shows:** `DRAWINGS`.

Why the character is drawn as it is, for whoever redraws it: the head and paws alone read as a rabbit at Dock size, because the ears take half the height, and the cat's body under the head does more for "cat" than any feature of the face. The ears are one piece of fur with the head, with no shadow of the head on them, or they read as standing behind it. The whole figure holds down to 64 px; below that the body and paws only crowd the face.

Then regenerate everything, from the repository root:

```sh
python3 resources/icon/make_icon.py
python3 -m venv /tmp/clair-fonttools && /tmp/clair-fonttools/bin/pip install fonttools
/tmp/clair-fonttools/bin/python resources/icon/make_wordmark.py
scripts/assets/render-icon-images.sh resources/icon/app-icon-images.txt resources/icon resources/icon/AppIcon.appiconset
scripts/assets/render-icon-images.sh resources/icon/product-logos.txt resources/icon resources/icon/logos
```

- **Previews:** `make_icon.py --preview <dir>` also writes each `.icon` file back out as an SVG you can open.
- **Font:** `make_wordmark.py` downloads Albert Sans (SIL Open Font License 1.1) from a pinned `google/fonts` commit into `resources/icon/.font-cache/`, which git ignores.
- **Tools:** the render script needs `rsvg-convert` (`brew install librsvg`).

WebUI's `chrome-product` icon is drawn from SVG paths written into Chromium's TypeScript, so no file is copied for it. `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` carry the path from `webui-product-icon.svg`; after regenerating, replace the path in both patches with the new one. The path needs the non-zero fill rule, SVG's default, so the patches give it no `fill-rule`.

Commit the regenerated files together with the change to `make_icon.py`.

## What macOS does with the icon

Measured on macOS 27. macOS 15, Clair's minimum, was never measured: the icon's look there, and the shadow drawn for it, are expectations.

- **Nothing is drawn outside the tile**, except the tile's own shadow. The tile is the middle 824 px of the 1024 px canvas. macOS 26 and later shrink an icon whose artwork leaves the tile onto a grey tile, at every size. The drawings clip the cabbit to the tile.
- **The icon ships in an asset catalog.** macOS 26 and later show a bundle that has only an `.icns` shrunk onto a grey tile at 16 and 32 px. `Assets.car` holds the same ten images, and with it each size shows its own image, whole.
- **The corners, edge light and shadow are the system's** on macOS 26 and later, which mask the tile to their own rounder corners. The shadow drawn under the tile is for macOS 15, which shows the icon as drawn.
- **There are no dark, tinted or clear versions.** In those settings macOS applies its own treatment, which was never looked at.
- **The icon is bitmaps, not an Icon Composer document,** which draws one design at every size: a face can't survive from 1024 px to 16 px. So the icon gave up Liquid Glass. If that turns out badly, an Icon Composer document for macOS 26 and later can sit beside the icon set, as Chromium's own does, with one design for every size there.

## Checking the compiled icon

```sh
engine/steps/compile-icon.sh resources/icon/AppIcon.appiconset /tmp/clair-icon
iconutil -c iconset -o /tmp/clair-icon/app.iconset /tmp/clair-icon/app.icns
open /tmp/clair-icon/app.iconset
```

The ten images should be the five drawings at their sizes: `icon_16x16.png` the outline and the eyes, `icon_128x128.png` the whole cabbit without whiskers, `icon_128x128@2x.png` with them. To see the icon as macOS shows it, look at a packaged Clair in the Dock and in a Finder list view. The runtime suite's `AppTests.testAppIconFillsItsTile` fails when macOS puts the icon on a grey tile. Icon Services caches icons by bundle ID, which once hid a new icon in the About window: look at a freshly built test copy, and at one with a fresh bundle ID where the cache still wins. macOS decides the masking, the edge light and the grey-tile rule for a bitmap icon, so check the icon again on each new major macOS.
