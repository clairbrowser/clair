# Tasks

Tasks marked **(owner)** need the repository owner, because they are a visual judgment or a legal text.

## 1. Decisions

- [x] 1.1 **(owner)** Choose candidate A or B (design D1) after trying both in the Dock, and for B decide on its three suggested adjustments. Verify that design D1 records the choice and its date, and that the "A or B" and "B's three adjustments" open questions are gone from `design.md`.
- [x] 1.2 **(owner)** Confirm or change the in-app logos of design D5. Verify that D5 no longer says the owner hasn't reviewed it, and that the delta spec's "Product logo inside the app", "Single-color product logo" and "Clair wordmark" requirements say what was decided.

## 2. Artwork

- [x] 2.1 Turn the chosen candidate's drawing in `resources/icon/concepts/make_cabbit.py` into `resources/icon/make_icon.py` (design D4), writing the five drawings of design D2, and delete `resources/icon/concepts/`, `resources/icon/AppIcon.icon/`, `resources/icon/geometry.svg` and `resources/icon/make_layers.py`, moving the number formatter that `resources/dmg/make_background.py` and `resources/icon/make_wordmark.py` import. Verify that each of the five drawings, before task 2.3 adds the tile's shadow, renders with `rsvg-convert` to the same pixels as the concept generator's drawing of the chosen candidate, and that running `resources/dmg/make_background.py` leaves `resources/dmg/background.svg` unchanged.
- [x] 2.2 Add `resources/icon/AppIcon.appiconset/` (design D3): its `Contents.json` and the ten PNGs, rendered by `scripts/assets/render-icon-images.sh` from the five drawings as `resources/icon/app-icon-images.txt` lists them, with the script's test covering the icon set. Verify that `scripts/assets/render-icon-images.test.sh` passes and that each PNG's pixel size is the one its `Contents.json` entry names.
- [x] 2.3 Try a drawn shadow under the tile for macOS 15 (design's open question): render the icon set with and without it and ask `NSWorkspace` for a test bundle's icon at 16, 32, 128 and 512 px on macOS 26 or later. Verify that the version kept shows no grey tile at any of those sizes, and record the outcome in `design.md` in place of the open question.
- [x] 2.4 Rewrite `resources/icon/README.md` for the cabbit: what the mark is, the files and what makes each, how to change the drawing or the background colours and regenerate, and how to check the compiled icon. Verify that every command in it runs as written from the repository root.
- [x] 2.5 **(owner)** Reword the scope paragraph of `resources/icon/LICENSE` for the icon set, the drawings and `make_icon.py`. Verify that it names no file that no longer exists.

## 3. Build steps

- [x] 3.1 Make `engine/steps/compile-icon.sh` compile `AppIcon.appiconset` (design D3), with `actool` for `Assets.car` and `iconutil` for `app.icns`, refusing an icon set that lacks a size or has a PNG of the wrong size, and update `engine/steps/compile-icon.test.sh`. Verify that the test passes, including that `Assets.car` holds an `AppIcon`, that `app.icns` converts back to an icon set with every size, and that it is what `iconutil` makes of the icon set's ten files, each under its own size, rather than scaled copies of one.
- [x] 3.2 Update `engine/steps/replace-icon-resources.sh`, `scripts/engine/engine-key.sh` and their tests for the icon set. Verify that both tests pass and that the engine key changes when one PNG in `AppIcon.appiconset` changes and doesn't when a file outside the engine's inputs does.
- [x] 3.3 Add a runtime test to `tests/runtime/` that asks `NSWorkspace` for the packaged app's icon at 16, 32 and 128 px and fails when the pixels just inside the tile's edges are grey instead of the background's colours (spec "Icon whole on its tile on macOS 26 and later"), in `AppTests`, which `.github/scripts/quality/runtime-test-group.sh` already lists. Verify that it passes against the package and fails against a copy of it whose `Info.plist` has no `CFBundleIconName`. Checked on 2026-12-04: the test passed against the package in the merge queue's run for #340. The copy without `CFBundleIconName` was measured on macOS 27.2.1 with the test's own function, run from a script: its edge values were 0.00 to 0.01 at 16 and 32 px, under the test's 0.12 threshold, so the test fails on it; the unchanged package gave 0.23 to 0.79.

## 4. Logos

- [x] 4.1 Have `make_icon.py` write the colour logo, the one-colour and white logos, `webui-product-icon.svg` and the nine vector icons (design D5), point `resources/icon/product-logos.txt` at the cropped drawing each rendered size uses, and render `resources/icon/logos/`. Verify with `rsvg-convert` and `make_icon.py --preview` that every PNG and every vector icon at 16 to 32 px shows the cabbit, with its two ears and two eyes distinct in the one-colour forms.
- [x] 4.2 Regenerate `resources/icon/wordmark.svg` and `resources/icon/wordmark-white.svg` with `resources/icon/make_wordmark.py`. Verify that both render to the cabbit on its tile followed by "Clair", on Chromium's 171 × 32 canvas.
- [x] 4.3 Replace the path in `engine/patches/helium/webui-logo-icons.patch` and `engine/patches/clair/settings-logo-icons.patch` with the new `webui-product-icon.svg` path. Verify that the old path appears nowhere in `engine/`.

## 5. Engine and release

- [x] 5.1 Add the Changie fragment for the new icon with `changie new`. Verify that the merge gate's Changie check passes.
- [x] 5.2 Build the engine for the branch with `engine.yml`. Verify that the patch check applies both logo patches and compiles the icon, and that the engine for the branch's key is published.
- [ ] 5.3 On a package of that engine, started with `tests/probe/launch-clair.sh`, look at the Dock, a Finder list view at 16 pt, the Finder sidebar, Get Info, the Cmd+Tab switcher and the About window. Verify that each shows the cabbit whole on its tile with no grey around it, and that the Cmd+Tab switcher shows the "large" drawing, with whiskers, and the 16 pt list the "small" one.
- [x] 5.4 On the same package, open `chrome://settings/help`, `chrome://version`, the menu of `chrome://settings` and `chrome://extensions` in a wide window, in Light and in Dark Mode. Verify that each shows the colour logo, the wordmark or the one-colour cabbit's head as the delta spec says, and no Chromium logo.
- [ ] 5.5 **(owner)** Install the package in a macOS 15.6 virtual machine. Verify that the Dock and Finder show the cabbit on its rounded-square tile, and that a Finder list view at 16 px shows the two ears and the two eyes distinct.

## Workflow follow-up

- After the implementation pull request merges, one documentation-only pull request ticks the remaining tasks, syncs the delta spec into `openspec/specs/app-icon/spec.md` and archives the change.
