# Design

## Context

See `proposal.md` for why. The state at the start, from `main` at `1e22984a` and the engine workspace's patched tree:

- **`chrome://newtab/` loads `chrome://new-tab-page-third-party`** for every regular profile. `restore-google-search.patch` pins that in `NewTabURLDetails::ForProfile` (`chrome/browser/search/search.cc`), whatever the default search engine.
- **That page is one element,** `<cr-most-visited>`, centred on the theme's New Tab background colour (`chrome/browser/resources/new_tab_page_third_party/`). Its script imports the element and hands it the theme. The browser side makes the most-visited handler only when the element asks for it (`NewTabPageThirdPartyUI::CreatePageHandler`).
- **Incognito and guest profiles take another path:** `ForProfile` returns no address for them, and `chrome://newtab/` serves Chromium's incognito or guest page itself.
- **A tab keeps `chrome://newtab/` as its visible address** on that page. The engine's `clair::IsNewTabPageURL` reads it, and `ClairUI` gets it as `ClairTab.isNewTabPage`. The sidebar's URL field, the tab list and the command bar's opening already use it.
- **`PageCardView` is AppKit.** It holds the page's view, and above it the infobars and the crashed-page view, which it lays out in `layoutSurface(in:)`. Its container is filled with `NSColor.textBackgroundColor`. A split has two cards, `card` and `secondCard` in `BrowserRootView`.
- **The command bar** is 764 points wide with its top at 34% of the window's height. Its scrim is invisible. It is a subview of `BrowserRootView`, above both cards.
- **The shortcuts are fixed.** ⌘L is Chromium's `IDC_FOCUS_LOCATION`, which Clair titles "Open Location Bar"; ⇧⌘C is `copy-url-shortcut.patch`; ⌃Tab is the tab switcher; ⌥-click is `split-on-option-click.patch`. Nothing rebinds them.

## Goals / Non-Goals

**Goals:**

- A new tab page that is Clair's, drawn natively, with its text in the string catalog.
- No most-visited code running for a page nobody sees.
- New window code in AppKit, with no SwiftUI import.
- No change to when a new tab page opens, what has the keyboard on it, or how a click in it focuses a split's pane.

**Non-Goals:**

- A WebUI page of Clair's own.
- Reading the shortcuts from the menu bar. They are fixed strings until Clair can rebind keys.
- Sharing a key cap with the tooltip (D5).

## Decisions

### D1. The empty page is Chromium's third-party page without its tiles

A new patch, `engine/patches/clair/empty-new-tab-page.patch`, listed after `restore-google-search.patch`, takes `<cr-most-visited>` and its styles out of `new_tab_page_third_party.html`, and the element's import, lookup and theme hand-off out of `new_tab_page_third_party.ts`, with the `assert` import that only they used. The page keeps its title, "New Tab", and its theme background. The C++ stays as it is: without the element, nothing asks for the most-visited handler, so it is never made.

**As built:** the page's background is the card's own colour, `#fff` in Light Mode and `#1e1e1e` in Dark Mode (AppKit's text background colour), set with `!important` over the theme's colour and image, which the page's script still hands it. The hand check (task 2.8) found the theme's colour, `#393d3e` in Dark Mode, flashing for one frame when the view went before the next page painted (the risk below), and the view now draws no background of its own (D2).

- **Alternative: a Clair WebUI page.** A controller, a config, a registration patch and a resource bundle, for a page that shows nothing.
- **Alternative: `about:blank` as the New Tab address.** Chromium recognises a New Tab page by comparing a page's address with this one (`search::IsNTPOrRelatedURL`), so every blank page and popup would count as one. That is from reading the code, not from running it.
- **Alternative: no address, as incognito does.** `chrome://newtab/` would then serve its own page, which exists only for incognito and guest: `NTPResourceCache` reaches `NOTREACHED()` for a regular profile.
- **Alternative: keep the tiles' page and cover it.** No engine change, but the tiles load, query history and stay reachable by Tab and VoiceOver under the cover. The owner chose to replace the page.

### D2. The logo and shortcuts are one AppKit view in the card, above the page

`NewTabPageView`, a new file in `native/ClairUI/`, is a plain `NSView` that `PageCardView` holds as it holds the crashed-page view: a property, added to the surface directly above the page's view, below the infobars and the crashed-page view, and given the page's frame in `layoutSurface(in:)`. With DevTools docked, that is the page's part of the card.

- **It is opaque,** filled with `NSColor.textBackgroundColor`, the card's own fill. A new tab then looks the same before and after the page beneath paints, and the ink doesn't depend on a Chromium theme colour.
- **It takes no events:** `hitTest(_:)` returns `nil`. Presses, right-clicks and scrolls reach the page's view below, so the page keeps the keyboard, a click still focuses a split's pane, and the page's context menu is Chromium's, all as today.
- **The page's view stays visible** beneath it, unlike under the crashed-page view. Hiding it would take the keyboard from the page.

**As built:** the view is transparent and draws only the logo and the rows; the empty page beneath it is the card's colour (D1). With an opaque fill, docked DevTools on a new tab page painted nothing: the hand check found DevTools blank while the view showed, and painting again when it was hidden, when it drew nothing, or when it drew the logo and rows without the fill. Insetting the fill by a point or moving the view out of the page's container didn't help. The look is the same, since the page and the card are the same colour.

- **Alternative: draw it in the WebUI page.** Its text would come from Chromium's string files, outside the catalog and Crowdin, and its look would follow Chromium's theme.
- **Alternative: a transparent view over the page's own background.** The background is Chromium's New Tab colour, which Clair doesn't choose, and it shows only once the page paints.

### D3. When it shows

One pure function decides, from the card's tab and the window's `profileKind`: the view shows when the kind is regular, the card shows a tab's page (not a still), that tab's `isNewTabPage` is true, and no crashed-page view shows. `BrowserWindowController` applies it to each card in the pass that already sets the card's page and crashed-page view, so a split's panes follow their own tabs.

`isNewTabPage` follows the visible address, which changes when a navigation starts. The view therefore goes at once when the user chooses a page, and comes back when the tab goes back to `chrome://newtab/`.

It shows and goes without animation, and nothing observes the command bar.

### D4. Layout

A pure function takes the page's size and returns what fits and each frame, in whole points:

| Piece | Value |
|---|---|
| Logo | 72 pt square, as a template image: `logo-mono-tile.svg` in Light Mode, `logo-mono-large.svg` in Dark Mode |
| Logo to list | 28 pt |
| List | 280 pt wide: labels leading, key caps trailing |
| Row | 22 pt high, 10 pt apart |
| Label | 13 pt regular |
| Key cap | 22 pt square, 5 pt continuous corners, 4 pt apart |
| Key cap's text and symbol | 12 pt medium |
| Margin | 24 pt on every side |

- **The whole block** is 280 by 218 points and shows when the page is at least 328 by 266.
- **The logo alone** shows when the page is at least 120 by 120.
- **Otherwise nothing shows.**
- **The block is centred in the page's frame,** in both directions. The command bar's top, at 34% of the window, lands on or near the logo: the owner accepts the overlap, as they are separate views.

Colours follow the window's appearance: the logo `tertiaryLabelColor`, the labels and the key caps' text and symbols `secondaryLabelColor`, the key caps' fill `quaternaryLabelColor`. These and the sizes are starting values. The hand check in Light and Dark Mode settles them, and the result is written here as "As built".

**As built:** the sizes and colours above, unchanged after the hand check in Light and Dark Mode, at about 1,000 points and in split panes. The list is 280 points wide unless a row's label and key caps, with 16 points between them, need more, as a translation may: the list and the block then widen, so a row is never clipped or squeezed, and the whole block needs that much more room. A split pane is never narrower than 210 points (`SplitLogic.minimumPageWidth`), and Chromium keeps a page beside docked DevTools at least 150 points wide (measured), so both show the logo alone at their narrowest; nothing shows only in a page that is smaller some other way.

### D5. Its own key cap

The key cap is a small drawing type in `NewTabPageView.swift`: a filled rounded square with a centred SF Symbol or letter. It isn't the tooltip's `KeyCap`, which is SwiftUI, tinted with the accent colour and raised, nor the dialogs' `DialogKeyCap`.

Every cap is 22 points square, so the caps of the four rows line up in columns from the list's trailing edge. The words Tab and Click don't fit a square cap, so every key but a letter is an SF Symbol, drawn at the letters' size and weight and filled with their colour: `command`, `control`, `shift` and `option` for the modifiers, `arrow.right.to.line` for Tab, and `pointer.arrow.rays` for Click. `pointer.arrow.rays` is new in macOS 26, so macOS 15 draws `cursorarrow.rays`. L and C stay letters. VoiceOver still reads each key as its mark or word (D7).

- **Alternative: text glyphs for the modifiers** (⌘ ⌃ ⇧ ⌥ in the system font) beside the two symbols. The owner chose symbols for every non-letter key, so the caps read as one set.
- **Alternative: caps as wide as their text.** "Tab" and "Click" made their caps wider than the rest, and the rows' caps didn't line up.

`migrate-window-to-appkit` adds an AppKit `KeyCapView` for the tooltip in its phase 2. If that has merged when this is built, use it with a neutral style if it takes one cleanly; otherwise keep this one. Neither change waits for the other.

### D6. Text

Six lookups in `Localizable.xcstrings`, all with ClairUI's bundle and a comment for translators:

- **"Open Location Bar"** is the File menu's existing lookup, `MainMenuTitles.focusLocationTitle`, used as it is, so the row and the menu item always read the same.
- **"Switch to a Recent Tab", "Copy Page URL" and "Open Link in Split View"** are new. The Edit menu's item stays "Copy URL"; the row has the owner's wording, which says what is copied.
- **"Tab" and "Click"** are new: the Tab key's name as keyboards label it, and the mouse click. The modifier glyphs and the letters L and C are the keys' own marks and aren't looked up.

### D7. Accessibility

The view is an accessibility group with the identifier `new-tab-page`. Each row is one static-text element whose label is the row's label and whose value is its keys, joined by spaces, as "⌘ L". The logo is hidden from accessibility. The runtime suite finds the view and its rows by these.

### D8. The logo is a bundled resource

`resources/icon/logo-mono-large.svg` and `resources/icon/logo-mono-tile.svg` join `ClairUI`'s resources in `native/ClairUI.xcodeproj`, read from where they are, and load through `NSImage` with ClairUI's bundle as template images. `ClairUI` has no asset catalog and this doesn't add one.

The file is the app icon's most detailed drawing, `large`, in one colour and without its tile, which `resources/icon/make_icon.py` writes from the same geometry as the colour drawings. Its outline is the body, the paws, the head, the ears and the whiskers' tips past the cheeks. Its details are cut out of it with an SVG mask: the ears' insides, the forehead stripes, the eyes with their highlights left in, the nose, the mouth, the whiskers across the cheeks, the toes, a thin gap where the chin meets the body, and a gap in the body around each paw, which keeps its whole outline. The tile's bottom edge still cuts the body and the paws flat.

`logo-mono-tile.svg` is the same mark the other way round: the tile in one colour, with the character cut out of it, so the fur shows the page and the details stay in the tile's colour. That reads as the colour icon does, light fur with dark features. Light Mode shows the tile and Dark Mode the cabbit alone: on a dark page, the cut-out fur would be dark, and the tile a heavy grey block. The owner chose each mode's better look over one logo for both. `NewTabPageView` picks the image from its effective appearance and again whenever that changes.

- **Alternative: the tile in both modes.** In Dark Mode the fur shows the dark page, so the cabbit reads as dark on a grey block, the current look with a heavier frame.
- **Alternative: `logo-mono.svg`,** the head and ears alone with the eyes cut out. The first build used it; the owner chose the detailed drawing.
- **Alternative: `logo-large.svg`,** the same drawing in colour on its tile. Tried, and the owner wanted it in one colour, like the rest of the page.
- **Alternative: a second colour for the cut-out fur,** to keep it light in Dark Mode. The logo would no longer be one colour.
- **Alternative: the path written into Swift.** A second copy of the drawing to keep in step.

**As built:** the project lists the files as `../resources/icon/logo-mono-large.svg` and `../resources/icon/logo-mono-tile.svg` in the `ClairUI/resources` phase. `NSImage` loads both SVGs, their masks included, on CI's runner and on macOS 27, so no PDF is bundled. Unit tests check that the cabbit's eye is cut out and its fur isn't, that in the tile it's the other way round, and that the view switches between them with its appearance.

## Risks / Trade-offs

- **`NSImage` may not load the SVG as wanted on macOS 15.6** → the first task loads it in a unit test on the CI's runner. If it fails, `scripts/assets/` renders a PDF from the SVG and that is bundled instead.
- **Removing the element may leave the page's TypeScript with another unused import or a failing check** → the patch check applies the patch and the engine build compiles the page; fix what the log shows.
- **A flash between the view going and the next page painting,** when the empty page's theme colour differs from `textBackgroundColor` → the hand check looks for it in Light and Dark Mode. If it shows, the patch also sets the page's background to the system's canvas colour.
- **Right-clicking the empty page offers Chromium's page menu** (Back, Reload, Save As…, View Page Source, Inspect) → the same as a blank part of today's page; left alone.
- **The engine key changes** → one engine build. Before queueing, check `main` for engine inputs changed since the branch was cut, as `CLAUDE.md` says: `migrate-window-to-appkit` phase 7 changes one too.
- **A user who relied on the tiles loses them** → favorites and pinned tabs hold the sites a user returns to, and the command bar suggests visited pages as soon as they type.

## Migration Plan

One pull request: the patch first, then the engine build for the branch, then the `ClairUI` commits, which don't change the key. Nothing is stored, so there is nothing to migrate. To roll back, revert the pull request, and build the previous key's engine again if `clairbrowser/engine` has pruned it.
