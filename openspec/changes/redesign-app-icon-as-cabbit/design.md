# Design

## Context

See [`openspec/changes/redesign-app-icon-as-cabbit/proposal.md`](proposal.md) for why the mark changes.

Today the icon is an Icon Composer document, [`resources/icon/AppIcon.icon/`](../../../resources/icon/AppIcon.icon/), whose three SVG layers `make_layers.py` writes. [`engine/steps/compile-icon.sh`](../../../engine/steps/compile-icon.sh) compiles it with `actool` into `Assets.car` and `app.icns`, and [`engine/steps/replace-icon-resources.sh`](../../../engine/steps/replace-icon-resources.sh) copies both into Chromium's tree with the logos listed in [`resources/icon/product-logos.txt`](../../../resources/icon/product-logos.txt). Chromium's `app-Info.plist` already names both (`CFBundleIconFile = app.icns`, `CFBundleIconName = AppIcon`).

The cabbit was drawn over fourteen rounds on 2026-12-03 and 2026-12-04, each rendered by macOS itself from a throwaway app bundle, on the owner's private concept page <https://claude.ai/artifact/6xHmeA9aY79DsaVeAtA6iW>. The owner's reference drawing and Rex's icon, which set the direction, aren't in the repository.

## Goals / Non-Goals

**Goals:**

- A character that reads as a cat with a rabbit's ears, and as friendly, at Dock size.
- A drawing per size, so that no feature has to survive from 1024 px down to 16 px.
- An icon macOS 26 and later show whole, at every size.
- One generator for every form of the mark, as today.

**Non-Goals:**

- Liquid Glass, and dark, tinted or clear versions of the icon. The owner set these aside on 2026-12-03.
- The mascot anywhere else in the product, such as onboarding or empty states.
- Icons for other platforms.

## Decisions

### D1. The character

On a 1024 px canvas whose tile is the middle 824 px. Each item is what the owner settled, with the round in which they did.

| Part | Drawing | Settled |
|---|---|---|
| Head | A cat's: wider than tall (476 px across, 608 px with the tufts, 376 px tall), with two pointed cheek tufts a side. White at the top, shading to pale lilac at the chin | Rounds 1 and 2 |
| Stripes | Three tapered tabby stripes on the forehead | Round 1 |
| Eyes | Dark plum ovals with two white highlights, lit from the top left | Round 3, after a round without highlights |
| Nose and mouth | A small pink triangle over a smiling "w" | Round 1 |
| Whiskers | Three a side, only at the largest sizes | Round 1 |
| Ears | A rabbit's, pink inside, one piece of fur with the head: no shadow of the head falls on them, and they are the head's white where they join it | Round 7 |
| Body | A standing cat's, 390 px wide at the tile's bottom edge, starting under the chin so the head doesn't look hunched | Round 4 |
| Paws | Two front paws 268 px apart, resting on the tile's bottom edge, which cuts their undersides flat | Rounds 2 and 3 |
| Background | A diagonal pink-to-violet base under seven soft blobs of colour: pink and orange at the top, magenta and violet in the middle, indigo and sky blue at the bottom | Round 1 |

- **Why a body at all.** The first round's head-and-paws drawing read as a rabbit at Dock size, because the ears take half the height. The cat's body under it did more for "cat" than any feature of the face.
- **Why the ears join the head.** With the head's shadow on them, the ears read as standing behind the head. Rabbit's ears grow out of the top of it.
- **Background.** It is separate from the character: a list of colours and positions at the top of the generator, so recolouring the tile is an edit to that list.

**Two candidates for the ears stay open** until the owner chooses, before this change's pull request leaves draft. Both are drawn by [`resources/icon/concepts/make_cabbit.py`](../../../resources/icon/concepts/make_cabbit.py).

| | Ears | State |
|---|---|---|
| A | End inside the tile: a leaf about 100 px wide at the head, leaning 12° outward, its pink following its outline | As the owner left it in round 14 |
| B | A narrow-based blade leaning 12° outward and long enough that the tile's top edge cuts it off about 90 px short of its tip | As the owner left it in round 11 |

For B, three adjustments were suggested and not made: a wider white rim around the pink, which is about 2 px at Dock size; a tilt of 10°, so the tile's corner doesn't slant the cut; and thicker ears at 16 px. The owner decides on them if B is chosen.

### D2. One drawing per size

An icon set has seven pixel sizes. Five drawings cover them:

| Drawing | Sizes | What it shows |
|---|---|---|
| large | 512, 1024 px | Everything |
| dock | 128, 256 px | No whiskers or toe lines; one eye highlight; bolder stripes, eyes, nose and mouth |
| mid | 64 px | The same, bolder again |
| small | 32 px | Head and ears only, grown to fill the tile; one cheek tuft a side; no stripes, mouth or highlights |
| tiny | 16 px | The same without the nose or the pink in the ears |

The Dock on a Retina display draws from 128 and 256 px, so "dock" is the drawing most people see. The whole figure holds down to 64 px; below that the body and paws are a few pixels each and only crowd the face.

### D3. Bitmaps in an asset catalog

The icon is ten PNGs in a classic icon set (`AppIcon.appiconset`), which `actool` compiles into `Assets.car` and `AppIcon.icns`. It is no longer an Icon Composer document.

- **Why not Icon Composer.** It draws one design at every size, which the previous change recorded as a limit. It takes PNG layers as well as SVG, so its vector subset wasn't the reason.
- **Why not a plain `.icns`.** That was the owner's first choice, and macOS 27 rules it out, as the measurements below show.

Measured on macOS 27.2.1 with Xcode 27's `actool`, on 2026-12-03, by asking `NSWorkspace` for the icon of throwaway app bundles at 16 to 1024 px:

| Bundle's icon | What macOS shows |
|---|---|
| A plain `.icns` (`CFBundleIconFile` only) with the tile inset 100 px, as macOS 11 to 15 expect | From 64 px up: the tile masked to macOS 26's rounder corners, with the system's edge light and shadow. At 16 and 32 px: the icon shrunk onto a grey tile. Slack, Cursor, Android Studio and DataGrip, which ship plain `.icns` files, show the same grey tile at those sizes |
| The same PNGs as an icon set in `Assets.car` (`CFBundleIconName`) | Each size its own PNG, checked with a different colour in each. No grey tile at any size. At 16 and 32 px the system enlarges the tile to fill |
| An icon set whose artwork runs 50 px past the top of the tile | The icon shrunk onto a grey tile at every size |
| An icon set of full-bleed squares | The square scaled into the tile and masked |

So the artwork keeps the 100 px inset and macOS 11's corner radius, which macOS 15 shows as it is and macOS 26 and later re-mask, and nothing is drawn outside the tile. Candidate B gets its long ears by letting the tile's top edge cut them, not by drawing past it.

These were read through `NSWorkspace` at one scale, not in the Dock itself, so the tasks check a real package in the Dock and in Finder.

- **The same `actool` step as today.** [`engine/steps/compile-icon.sh`](../../../engine/steps/compile-icon.sh) wraps `AppIcon.appiconset` in a temporary asset catalog and runs `actool` with the same arguments. Its two outputs keep their names, so Chromium's `app-Info.plist` and [`engine/steps/replace-icon-resources.sh`](../../../engine/steps/replace-icon-resources.sh)'s copying don't change.
- **The PNGs are committed**, as the rendered logos are, because `rsvg-convert` is a development-machine tool and the PNGs change only when the artwork does. `Assets.car` and `app.icns` stay uncommitted.

### D4. One generator

`resources/icon/make_icon.py` replaces `make_layers.py`. It grows from the concept generator once a candidate is chosen, and writes every vector form of the mark: the five drawings, the in-app logos of D5 and the Chromium vector icons. [`scripts/assets/render-icon-images.sh`](../../../scripts/assets/render-icon-images.sh) renders the PNGs from them, for the icon set and for `logos/`.

- **Drawings are SVG.** They use gradients, clip paths and drop-shadow filters, which `rsvg-convert` renders. Soft shading is drawn in, since the system adds no glass.
- **`geometry.svg` goes.** It mirrored three circles by hand. The cabbit's geometry is too large to keep in two places, so the generator is its only source and the README says so.
- **The number formatter** that [`resources/dmg/make_background.py`](../../../resources/dmg/make_background.py) and `make_wordmark.py` import from `make_layers.py` moves with it into `make_icon.py`.

### D5. In-app logos

The owner hasn't reviewed this decision yet: the rounds were all about the app icon. It is the proposal this change's specs are written to.

- **Colour logo: the cabbit on its tile.** The previous mark was drawn without the tile, in its own colours. The cabbit is white and pale lilac, which disappears on a light settings page, so the colour logo keeps the tile, cropped to its edges. Each rendered size uses the drawing of D2 nearest to it: "tiny" at 16 px, "small" at 24 and 32 px, "mid" at 48 and 64 px, "dock" at 128 and 256 px and for `product_logo.svg`.
- **One-colour logo: the head as a silhouette.** The ears and the head with one cheek tuft a side, as one shape, with the two eyes cut out, and no tile. It is the "tiny" drawing's outline, the form already made to read at 16 px. The eyes are sub-paths wound the opposite way to the head, so both fill rules cut them out and the two WebUI patches can keep theirs.
- **Under candidate B** the silhouette has no tile to cut its ears, so it draws them to their tips.
- **Wordmark:** the colour logo, then "Clair" in Albert Sans Medium as today.
- **Vector icons:** the eight one-colour ones are the silhouette. `product_refresh.icon`, which Chromium draws in colour, is the white silhouette on a flat rounded square in the tile's pink, since a vector icon has no gradients.

Considered and rejected for the colour logo: the cabbit without its tile, outlined, which adds a line the icon doesn't have and still reads poorly at 16 px.

### D6. What goes with the old mark

`AppIcon.icon/`, `geometry.svg`, `make_layers.py` and the `ictool` instructions in [`resources/icon/README.md`](../../../resources/icon/README.md) are deleted. [`scripts/engine/engine-key.sh`](../../../scripts/engine/engine-key.sh) hashes `AppIcon.appiconset` in place of `AppIcon.icon`. [`resources/icon/LICENSE`](../../../resources/icon/LICENSE) names the Icon Composer document and the two generator scripts in its scope, and the owner rewords it; nobody else edits that file. `resources/icon/concepts/` is deleted when the chosen candidate becomes `make_icon.py`.

## Risks / Trade-offs

- **It can still read as a rabbit first** at Dock size, since the ears are the largest feature. → The cat's body, the wide head and the stripes carry "cat"; the owner judges each candidate in their own Dock before choosing.
- **macOS decides how a bitmap icon is treated**, and a later release can change the masking, the edge light or the grey-tile rule. → The tasks record what a package shows on the current macOS, and the icon is checked again on each new major version.
- **No dark, tinted or clear versions.** In those settings macOS's own treatment applies and wasn't looked at, by the owner's decision. → If it turns out badly, an Icon Composer document for macOS 26 and later can sit beside the icon set, as Chromium's own does, at the cost of one design for every size there.
- **The system's rounder corners cut more than the artwork's own.** The body's lower corners and, in candidate B, the outer edges of the ears lose a few pixels. → Features that matter stay clear of the corners.
- **macOS 15 wasn't measured.** No macOS 15 machine was at hand. There the `.icns` shows as drawn, without a system shadow, and icons there usually carry their own. → A task tries a drawn shadow and checks that macOS 26 and later still show the icon whole with it.
- **Icon Services caches icons per bundle ID**, which hid the new icon in the About window when the last icon change was checked. → Checks use a freshly built test copy, and a fresh bundle ID where the cache still wins.

## Migration Plan

Users get the new icon with the app update that carries it. Nothing is stored that needs converting. To go back, revert the change's pull request; the old key's engine is rebuilt if `clairbrowser/engine` has pruned it by then.

## Open Questions

- **A or B.** The owner chooses before the pull request leaves draft.
- **B's three adjustments** (D1), if B is chosen.
- **A drawn shadow for macOS 15**, which depends on what macOS 26 and later do with one.
