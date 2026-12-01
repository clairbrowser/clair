# Design

## Context

`resources/icon/make_layers.py` draws every vector form of the mark from one geometry, mirrored by `geometry.svg`. Until now that was a flat twilight sun cut into a C, with a sea of lines and per-size variants of the sea for small in-app logos.

The new mark comes from the owner's concept explorations, rendered with Icon Composer on the owner's private concept page <https://claude.ai/artifact/VSXBfQrCumh1cgcbsYaE9a> (round 17, then a series of variants of it), finished in Icon Composer as `Clair-round17-orb-smaller-10-C110.icon`.

## Goals / Non-Goals

**Goals:** an icon that sits with macOS's Liquid Glass icons in the Dock; a C that reads at once; dawn colours that stay visible at small Dock sizes; one geometry for every form.

**Non-Goals:** size-specific artwork for the app icon, which Icon Composer doesn't support.

## Decisions

### D1. Geometry

In disc radii, centred on the disc, y down (on the 1024 px canvas, radius 400 at (512, 512)):

| Shape | Geometry | On the canvas |
|---|---|---|
| Disc | radius 1, the twilight gradient `#5567CF` → `#E8B69C` | radius 400 |
| C | a ring from 0.4675 to 0.7425 (`C_OUTER`, `C_STROKE`), round ends, open ±46° (`C_OPENING`) | radius 187 to 297, 110 px thick |
| Sun | radius 0.255 (`SUN`) | radius 102 |

The C and the sun share a centre 0.025 radii (10 px) right of the disc's (`C_DX`), the optical nudge round 1 gave the C so its opening doesn't make it look left of centre.

- **Space for the dawn colours.** The owner wanted the disc's colours to show between the sun and the C and outside the C at small Dock sizes. 85 px of disc show between the sun and the C, and 93 to 113 px outside the C, so at 32 px both rings are still more than a pixel wide. A 140 px C hid most of the disc, and a C close to the sun closed the inner ring.
- **Thickness.** 110 px keeps the C bold enough to read at Dock size without covering the disc; it was tried against 80 to 140 px.
- **Ring, not cut.** The C is its own shape over a whole disc, so the disc needs no opening, and the sun sits in front of the C's counter rather than in a hole.

### D2. Icon Composer document

`AppIcon.icon/icon.json` is the owner's, as saved in Icon Composer: three groups, front to back the sun (`orb.svg`, glass, the yellow gradient from `#FFE059` to `#FAA814`, a little brighter in dark mode, shadow 0.5), the C (`c.svg`, glass, white, translucency 0.3, shadow 0.5) and the disc (`disc.svg`, flat, its colours drawn into the SVG, shadow 0.25), on the system tile. `make_layers.py` writes the three SVGs; their fills for the sun and the C are placeholders that `icon.json` overrides. Rendered by `ictool`, the repository's document matches the owner's to within edge anti-aliasing (the SVGs draw circles as arcs).

### D3. In-app logos

- **Colour:** the disc, a white C and the yellow sun, flat. Glass is Icon Composer's and isn't available to SVG or PNG logos.
- **One colour:** the C and the sun alone, centred on the C. In one colour a disc would merge with the sun at small sizes; the C and a dot read cleanly down to 16 px.
- **One form at every size.** With no lines there is nothing to blur, so `lines_for`, `SEAS`, `logo-one-line.svg` and `logo-no-lines.svg` go, and `product-logos.txt` renders every PNG from `logo.svg`.

### D4. Vector icons and WebUI

The Chromium vector icons are the one-colour mark (and, for `product_refresh`, the colour mark with a white C), and WebUI's inline `chrome-product` icon is the one-colour mark on a 24 px canvas, whose path both logo patches carry. The C and the sun don't overlap, so the patches' even-odd fill draws them unchanged.

### D5. Build-time compile and the macOS 15 fallback

`./build.sh prepare` runs `engine/steps/compile-icon.sh <AppIcon.icon> <out-dir>`, which calls `xcrun actool` with `AppIcon` as the app icon, the macOS platform and a minimum deployment target of 15.6. `actool` writes `Assets.car` and `AppIcon.icns`, renamed to `app.icns`, and `engine/steps/replace-icon-resources.sh` copies both into `chrome/app/theme/chromium/mac/`, where Chromium's `app-Info.plist` names them (`CFBundleIconFile = app.icns`, `CFBundleIconName = AppIcon`). Nothing compiled is committed, so the `.icon` source stays the single truth.

`actool`'s output also covers macOS 15: `Assets.car` holds pre-Tahoe images of the light, dark and tintable appearances, and the `.icns` holds the light appearance on the system's light tile at 16 and 128 px, 1x and 2x. So macOS 15.6 shows a rendering of the same source, and Clair ships no hand-made fallback; a committed fallback iconset was considered and rejected, as it adds tooling and files for a difference that only shows at 16 and 32 px on macOS 15. Icon Composer can't vary the artwork by size, so the app icon is one design at every size.

### D6. Replaced Chromium files and the wordmark

`resources/icon/product-logos.txt` lists every Chromium file Clair replaces, with its source and size; the list started from Helium's `resources/helium_resources.txt`, checked against Chromium's tree, without Linux-only paths. `scripts/render-icon-images.sh` renders its PNGs with `rsvg-convert` on the development machine, and they are committed, since they change only when the artwork does. The resource-replacement step copies every entry over its Chromium file, and `prepare` fails, naming the path, if a destination no longer exists.

- **Colour:** `chrome/app/theme/chromium/product_logo_{16,24,48,64,128,256}.png`, `product_logo.svg`, and the `default_{100,200}_percent` `product_logo_{16,32}.png`, from `logo.svg`.
- **One colour:** `product_logo_22_mono.png` from `logo-mono.svg` (`#222222`, the near-black of Chromium's mono logo), and WebUI's Dark Mode logo `ui/webui/resources/images/chrome_logo_dark.svg` from `logo-mono-white.svg`.
- **Wordmark:** `components/resources/default_{100,200}_percent/chromium/product_logo{,_white}.png` from `wordmark.svg` and `wordmark-white.svg`, which `make_wordmark.py` writes on Chromium's 171×32 canvas: the colour mark, 28 px across, then "Clair" in Albert Sans Medium (SIL Open Font License 1.1) converted to outlines with `fontTools`, in `#4A4741` or white. The font is fetched when the wordmark is regenerated and isn't committed.
- **Vector icons:** the nine `.icon` files of D4, which Chromium compiles into C++, so a malformed file fails the build. The WebUI browser's own `chrome-product` definitions in `chrome/browser/resources/webui_browser/icons.html.ts` belong to the experimental WebUI browser, which Clair doesn't ship, and stay as they are.

## Risks / Trade-offs

- **The sun is small.** At a quarter of the disc's diameter it is a dot at 16 px; it stays distinct from the disc because it is yellow on lavender, and the C frames it.
- **The sunset reading goes.** There is no horizon any more: the mark reads as a C holding the sun in a twilight sky, and *clair* is carried by the light and the colours.
- **Glass in the clear and tinted appearances** is the system's; the C, the sun and the disc stay distinguishable because they are separate groups.
