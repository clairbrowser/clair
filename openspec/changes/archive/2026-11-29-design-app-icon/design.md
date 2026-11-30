# Design

## Context

The motivation is in `proposal.md` and the required behaviour is in `specs/app-icon/spec.md`.

- **Where Chromium's icon lives.** On macOS, Chromium's bundle icon comes from two files in `chrome/app/theme/chromium/mac/`:
  - `Assets.car`, the compiled asset catalog that macOS 26 uses for its icon appearances
  - `app.icns`, the classic icon file
- **How Helium replaces them.** Helium keeps an Icon Composer source (`AppIcon.icon`: `icon.json` plus an SVG) and commits a precompiled `Assets.car` and `app.icns`. A resource list (`platform_resources.txt`) copies both over Chromium's files at prepare time.
- **Change 1's plan.** `ship-plain-ungoogled-build` design D2 and task 2.4 plan the same approach with a placeholder icon.
- **Tooling.** Compiling a `.icon` document needs `actool` from Xcode 26. The hosted macOS runners and the release runner both have it. The development machine never runs `prepare`. Icon Composer's command-line renderer, `ictool` (inside `Icon Composer.app/Contents/Executables/`, not `xcrun ictool`), exports a document in any appearance, which is how the concepts were compared.
- **Design record.** The mark was chosen twice:
  - **2026-10-27, the gilded ring:** a thick open gold ring with an inner hairline and bead, a curl and a flick, inspired by *Clair Obscur: Expedition 33*. Its concepts are on the owner's private page <https://claude.ai/artifact/3BJdVBWhpfHk7As4UauYFR> ("B1 at 72%"). It shipped through task 3.5.
  - **2026-11-29, the twilight sun:** the owner asked for a redraw in macOS 27's Liquid Glass style that a French speaker would read as *clair*. Twenty-five rounds of Icon Composer renderings are on the owner's private page <https://claude.ai/artifact/VSXBfQrCumh1cgcbsYaE9a>; the chosen one is round 25, "three bands". The page also marks two favourites kept for later, a flat white C with a sun behind it (round 21) and a white glass C on the twilight disc (round 17).

## Goals / Non-Goals

**Goals:**
- One committed vector source for the mark. Every icon file and logo image is generated from it, and the generated files can be regenerated without design work.
- The icon looks right in every macOS 26 appearance without a custom background.

**Non-Goals:**
- Per-size artwork on any macOS version. Icon Composer documents don't support it, and `actool` renders the older-macOS images from the same vector source (D4).
- Animated or seasonal icon variants.

## Decisions

### D1. Canonical geometry

The mark is drawn in units of the disc's radius, centred on the origin with y pointing down, and mapped onto Icon Composer's 1024 px canvas. That canvas is the icon tile itself; the 824 px tile with a 100 px margin exists only in exported icons, such as `actool`'s `.icns` and the spec's 1024 px rendering.

- **Disc:** radius 1, mapped to radius 400 at the canvas centre, so it is 800 px across, 78% of the tile. Measured in `actool`'s output on 2026-11-29: 640 px of the 824 px tile, centred.
- **Sun:** radius 0.5 at the same centre.
- **Horizon:** a third of the radius below the centre. Above it both circles are whole.
- **Bands:** below the horizon, three solid bands, each given as (gap above it, height): (0.065, 0.195), (0.075, 0.147), (0.085, 0.100). The last ends at the disc's bottom edge. The same bands cut the sun, whose bottom falls inside the first band.

`resources/icon/geometry.svg` is the reference drawing. `resources/icon/make_layers.py` (standard-library Python) holds the same numbers and draws every form of the mark as circles cut into horizontal slabs, with exact arcs. Any redraw edits both together, then regenerates everything.

**Alternatives considered:** the first mark, the gilded ring, and the concepts of 2026-11-29 (design record): a white glass C holding a yellow orb on a glass disc, the same C on a flat twilight disc, a C cut into stripes, and the orb behind a flat C. The letter tied the icon to the name but crowded the sun; the owner chose the sun on its own.

### D2. Icon Composer document

`resources/icon/AppIcon.icon/`:
- **`icon.json` background:** the background fill is `automatic` in every appearance, which gives the system's default light and dark backgrounds the owner asked for.
- **Group 1, the sun** (`sun.svg`): glass off, neutral shadow at 0.5. Its fill is a vertical gradient specialized by appearance:
  - light: `#FFE059` to `#FAA814`
  - dark: `#FFE66B` to `#FAB31F`, a little brighter
  - tinted and clear: no fill specialization, so the system recolors the mark
- **Group 2, the disc** (`disc.svg`): glass off, neutral shadow at 0.25. Its colours are drawn into the SVG as a five-stop vertical gradient, `#5567CF`, `#6F7BDE`, `#908DDF`, `#CBA6C4`, `#E8B69C`, because `icon.json` gradients take only two colours and a two-colour indigo-to-peach blend turns grey in the middle.

Both layers are flat because glass dulled the gradient and drew a rim round the sun that fought the bands.

**Alternative considered:** glass on both layers, as macOS's own icons use. Rejected after the renderings: the glass paled the peach on the light background and turned it brown on the dark one.

### D3. Build-time compile instead of committed binaries

`./build.sh prepare` runs `engine/steps/compile-icon.sh <AppIcon.icon> <out-dir>`. It calls `xcrun actool` with `AppIcon` as the app icon, a minimum deployment target of 15.6 and the macOS platform. `actool` writes `Assets.car` and `AppIcon.icns`, and the script renames the latter to `app.icns`. The resource-replacement step from change 1 task 2.4 then copies both files into `chrome/app/theme/chromium/mac/`. At the pinned Chromium 156.0.8078.47, that folder holds exactly these two compiled files, plus Chromium's own `AppIcon.icon` and `Assets.xcassets` sources, which the build doesn't compile. Chromium's `app-Info.plist` names them through `CFBundleIconFile = app.icns` and `CFBundleIconName = AppIcon`, which match `actool`'s output.

**Why compile at build time:** Helium commits `Assets.car` because compiling it "requires a very specific environment". Clair's CI runners already are that environment. Compiling there keeps the source the single truth and avoids a binary that can drift from it.

**Alternative considered:** Helium's way, committing `Assets.car` compiled on the owner's Mac. It is kept as the fallback if `actool` fails on the hosted runners (see Risks). Change 1's D2 and task 2.4 describe committed binaries today, so this change updates them to the compile step.

### D4. macOS 15 fallback and small sizes come from `actool`

Trial compiles on 2026-10-27 and 2026-11-29 (Xcode 27.2, deployment target 15.6) showed what `actool` produces from the `.icon` source:
- **Pre-Tahoe images:** `Assets.car` contains pre-Tahoe icon images for the light, dark and tintable appearances.
- **A matching `.icns`:** `actool` writes an `.icns` with 16 and 128 px images at 1x and 2x, rendered in the light appearance on the system's light tile.
- **Plist keys:** its partial `Info.plist` sets `CFBundleIconName = AppIcon`, so macOS 15 takes its icon from the catalog.

So macOS 15.6 shows `actool`'s rendering of the same source, and Clair ships no hand-made fallback. At 16 px the bands blur together, but the yellow sun stays distinct from the disc, which is what the spec's small-size requirement asks for.

**Alternative considered:** a committed fallback iconset rendered with `rsvg-convert`, with a simplified 16 and 32 px drawing, added to the catalog as an `AppIcon.appiconset` so that macOS 15 would prefer it. Rejected by the owner on 2026-10-27: it adds tooling and files for a difference that only shows at 16 and 32 px on macOS 15.

### D5. Product logos

The file list comes from Helium's `resources/helium_resources.txt`, checked file by file against Chromium 156.0.8078.47 through the GitHub API, without a checkout. Linux-only paths are dropped. Two of Helium's paths, `chrome/app/vector_icons/browser_logo.icon` and `components/omnibox/browser/vector_icons/product_chrome_refresh.icon`, don't exist at this tag and are left out.

| Chromium file(s) | Size | Source |
|---|---|---|
| `chrome/app/theme/chromium/product_logo_{16,24,48,64,128,256}.png` | as named | `logo.svg` |
| `chrome/app/theme/default_100_percent/chromium/product_logo_{16,32}.png` | 16, 32 | `logo.svg` |
| `chrome/app/theme/default_200_percent/chromium/product_logo_{16,32}.png` | 32, 64 | `logo.svg` |
| `chrome/app/theme/chromium/product_logo.svg` | vector | `logo.svg` |
| `chrome/app/theme/chromium/product_logo_22_mono.png` | 22 | `logo-mono.svg` |
| `ui/webui/resources/images/chrome_logo_dark.svg` | vector | `logo-mono-white.svg` |
| `components/resources/default_{100,200}_percent/chromium/product_logo.png` | 171×32, 342×64 | `wordmark.svg` |
| `components/resources/default_{100,200}_percent/chromium/product_logo_white.png` | 171×32, 342×64 | `wordmark-white.svg` |
| nine `.icon` vector icons (D6) | their own canvases | `make_layers.py` |

The source files are:
- **`logo.svg`:** the full mark, the disc's five-stop gradient and the sun's light-appearance gradient baked in, on a transparent background, fitted to its square canvas.
- **`logo-mono.svg`:** the one-colour silhouette in `#222222`, the near-black of Chromium's mono logo. In one colour the sun would merge into the sky, so the silhouette is the disc and its bands with a ring-shaped gap round the sun, out to 0.58 of the disc's radius. It is drawn with the even-odd fill rule: the disc's slabs, the gap's slabs and the sun's slabs, all cut by the same bands.
- **`logo-mono-white.svg`:** the same silhouette in white. WebUI pages (`cr-toolbar`, `cr-drawer`, the extensions page) show the color product logo in Light Mode but switch to Chrome's white logo, `chrome_logo_dark.svg`, in Dark Mode; it isn't in Helium's list and was found on `chrome://settings`'s drawer.

`scripts/render-icon-images.sh` renders the PNGs with `rsvg-convert` from Homebrew, following `resources/icon/product-logos.txt`. The owner chose to render on the development machine and commit the PNGs, because they change only when the artwork does. The resource-replacement step copies them.

### D6. Vector icons

Chromium draws nine of its product icons from `.icon` files, its own vector format, in whatever single color the UI asks for:
- `chrome/app/vector_icons/{browser_logo_old,chrome_product}.icon`
- `components/omnibox/browser/vector_icons/{chrome_product,product_chrome_refresh_old,product_old}.icon`
- `components/vector_icons/chromium/{product,product_refresh}.icon`
- `ui/message_center/vector_icons/{chrome_product,product_old}.icon`

`make_layers.py` writes these from the same geometry. Each file keeps the canvas sizes Chromium's version declares (15, 16, 24, 32 or 96, and both 32 and 16 in `product_old.icon` in the omnibox folder). The mark is fitted to each canvas at 92%.
- **Canvases under 32:** two wider gaps instead of three, at (0.11, 0.25) and (0.12, 0.187), and a wider gap round the sun, out to 0.63 of the radius, because the full mark's gaps would be thinner than a pixel.
- **Canvases of 32 and above:** the full mark's three bands.
- **Colour:** `product_refresh.icon` is Chromium's only colored one, so it gets two paths, the disc in `#8084DE` and the sun in `#F8B42C`, each with `FILL_RULE_NONZERO`. The rest are the one-colour silhouette of D5 in a single colorless path, which takes the UI's color and uses the format's default even-odd fill.

Paths use `MOVE_TO`, `LINE_TO`, `ARC_TO` and `CLOSE`, which all exist in Chromium's vector-icon format. Generated files are committed and copied by the resource-replacement step. Chromium compiles them into C++ during the build, so a malformed file fails the build.

WebUI draws one more single-color product icon, `chrome-product`, from SVG paths written inline in TypeScript rather than from a resource file, so the resource-replacement step can't reach it. It is defined twice in `ui/webui/resources/cr_elements/icons.html.ts` (`cr:chrome-product`, shown by the settings menu's About item, the certificate manager and the context hub) and twice in `chrome/browser/resources/settings/icons.html.ts` (`settings20:chrome-product`, shown by Safety Hub). `make_layers.py` writes `webui-product-icon.svg`, the silhouette fitted to a 24 px canvas as in the 24 px `.icon` files, and two patches put its path, with `fill-rule="evenodd"`, into those four definitions with `viewBox="0 0 24 24"`: `helium/webui-logo-icons.patch`, adapted from Helium's `helium-logo-icons.patch`, and `clair/settings-logo-icons.patch`. The definitions in `chrome/browser/resources/webui_browser/icons.html.ts` belong to the experimental WebUI browser, which Clair doesn't ship, and stay as they are. If the geometry changes, regenerate `webui-product-icon.svg` and update both patches' path with it.

### D7. Wordmark

`resources/icon/make_wordmark.py` writes `wordmark.svg` and `wordmark-white.svg` on a 171×32 canvas:
- **Mark:** the colour mark at the left, its disc 28 px across and centred vertically.
- **Text:** "Clair" set in Albert Sans Medium, with a cap height of about 17 px on the canvas.

The text is converted to outlines with `fontTools`, from the variable Albert Sans font (SIL Open Font License 1.1) instanced at weight 500, so the SVGs contain no `<text>` and render the same anywhere. The text is `#4A4741` in `wordmark.svg` and white in `wordmark-white.svg`, and the mark keeps its colours in both. The font file is fetched by the script when the wordmark is regenerated and is not committed. Albert Sans is credited in `CREDITS.md`.

**Alternatives considered:** Marcellus (the first concept page's display serif) and showing the mark only. The owner chose Albert Sans.

### D8. Originality

The mark's geometry is drawn from scratch in `make_layers.py`. A sun cut by horizontal bands as it sets is a common motif, the "retro sunset" of 1980s posters, album art and stock icon sets, and nobody owns it. The owner shared two reference images while choosing the look: a twilight gradient, whose colours were sampled for the disc, and a striped sun on a pale circle. No artwork from either is used or traced. A web search on 2026-11-29 found no app icon that closely matches the mark; the twilight palette, the sun sinking into the bands and the three bands that get thinner toward the bottom set it apart from the stock versions.

## Risks / Trade-offs

- **[`actool` cannot compile `.icon` on the hosted runner image]** → Fall back to D3's alternative: compile on the owner's Mac and commit `Assets.car`, with the same copy step.
- **[The runner's `actool` renders older-macOS images differently from the trial compile]** → Task 3.1's test checks the compiled outputs on CI, and task 4.5 checks the result on macOS 15.6.
- **[The mark carries no letter]** → Nothing in it says "Clair" or "browser" by itself, and the striped sunset is a familiar motif, so the icon leans on the name beside it. Accepted by the owner for now; the favourite letter concepts are kept on the concept page.
- **[The bands blur at the smallest sizes]** → Below 32 px the vector icons draw two wider gaps (D6), and at 16 px the spec asks only that the sun stays distinct.
- **[Hand-written `icon.json` drifts from Icon Composer's format]** → It follows the format of the document Icon Composer saved for the gilded ring, and `ictool` and `actool` both read it. Task 1.3 has the owner open it in Icon Composer; any later edit made there is saved from there and committed.

## Migration Plan

The gilded ring shipped in releases 0.1.0 to 0.2.0, so updating to the first release with this change swaps the Dock icon and the in-app logos; nothing else moves. If the new icon breaks a build, revert this change's artwork commit, which restores the gilded ring's sources.
