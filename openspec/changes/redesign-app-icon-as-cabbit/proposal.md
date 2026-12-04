# Proposal

## Why

Clair's icon is a letter C with a sun, which says nothing about what Clair is. On 2026-12-03 the owner decided that Clair is the name of a mascot, a cabbit: a cat with a rabbit's ears. The icon becomes that character, drawn simply enough to be recognised at once in the Dock, as Rex's dinosaur is.

The cabbit can't be one drawing at every size, because a face loses its features when it shrinks. Icon Composer draws one design at every size, so the icon leaves it and is drawn once per size as bitmaps.

## What Changes

- **The mark is Clair the cabbit.** A pale cat with a rabbit's ears on a colourful tile, replacing the glass C on the twilight disc: a wide cat's head with cheek tufts and three forehead stripes, dark eyes with white highlights, a pink nose and a smiling mouth, and a standing cat's body whose front paws rest on the tile's bottom edge.
- **One drawing per size.** The icon is simpler as it gets smaller: whiskers and toes only at 512 px and above, a bolder face at Dock sizes, the head alone at 32 px, and the outline and the eyes at 16 px.
- **Bitmaps, not Icon Composer.** The icon is a set of PNGs, one per size, compiled into the asset catalog and the `.icns`. It has no Liquid Glass layers and no dark, tinted or clear versions of its own: in those settings macOS applies its own treatment, which the owner accepted on 2026-12-03.
- **Everything stays inside the tile.** macOS 26 and later shrink an icon that draws outside its tile onto a grey tile, so nothing does, and a plain `.icns` gets the same grey tile at 16 and 32 px, so the icon ships in an asset catalog.
- **The in-app logos follow.** The colour logo is the cabbit on its tile, as the app icon draws it at that size. The one-colour logo is the cabbit's head as a silhouette. The wordmark is the colour logo followed by "Clair".
- **Two candidates stay open.** They differ only in the ears: in A the ears end inside the tile, and in B longer ears are cut off by the tile's top edge. Both are in [`resources/icon/concepts/`](../../../resources/icon/concepts/); the owner chooses one before this change's pull request leaves draft, and the other is deleted.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app-icon`: the mark becomes the cabbit; a requirement gives each size its own drawing, and another keeps the icon whole on its tile on macOS 26 and later; the macOS 15 fallback, small-size legibility, the in-app logos and the wordmark are restated for it; the requirements for the mark's proportions, the system icon appearances and the dawn colours around the C are removed.

## Impact

- **Artwork:** [`resources/icon/`](../../../resources/icon/). `AppIcon.icon/`, `geometry.svg` and `make_layers.py` go; a generator for the cabbit and its rendered PNGs replace them, and the logos, wordmarks, rendered images and vector icons are redrawn. [`resources/dmg/make_background.py`](../../../resources/dmg/make_background.py) imports a number formatter from `make_layers.py` and needs it from elsewhere.
- **Build steps:** [`engine/steps/compile-icon.sh`](../../../engine/steps/compile-icon.sh) compiles an icon set of PNGs instead of an Icon Composer document, and [`engine/steps/replace-icon-resources.sh`](../../../engine/steps/replace-icon-resources.sh), [`scripts/engine/engine-key.sh`](../../../scripts/engine/engine-key.sh) and their tests follow.
- **Engine:** [`engine/patches/helium/webui-logo-icons.patch`](../../../engine/patches/helium/webui-logo-icons.patch) and [`engine/patches/clair/settings-logo-icons.patch`](../../../engine/patches/clair/settings-logo-icons.patch) carry the one-colour logo's path, so the engine key changes and the engine needs a rebuild.
- **Licence:** [`resources/icon/LICENSE`](../../../resources/icon/LICENSE) names the Icon Composer document and the two old generator scripts in its scope, and the owner rewords it for the new files.
- **Release notes:** a Changie fragment, since users see a new icon.
