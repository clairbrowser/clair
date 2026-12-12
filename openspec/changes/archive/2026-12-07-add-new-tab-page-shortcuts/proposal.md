# Proposal

## Why

A new tab page shows Chromium's grid of most-visited sites, the one part of the window that isn't Clair's. The sidebar's favorites and pinned tabs already do that job. The page is also where a new user waits before typing, so it is the place to teach the few shortcuts that make Clair quick to use.

## What Changes

- **A new tab page shows Clair's logo, the cabbit's detailed drawing in grey (cut out of its tile in Light Mode), and four keyboard shortcuts** below it, each as a label with its keys drawn as key caps of one size:
  - Open Location Bar: ⌘ L
  - Switch to a Recent Tab: ⌃ Tab
  - Copy Page URL: ⇧ ⌘ C
  - Open Link in Split View: ⌥ Click
- **The most-visited tiles go.** The new tab page loads an empty page, and Clair draws the logo and the shortcuts over it natively.
- **The logo and shortcuts always show on a new tab page,** centred in it. The command bar opens over them and they don't react to it.
- **A page too small for the list shows the logo alone,** and one too small for the logo shows neither. A narrow split pane is the usual case.
- **Incognito and guest windows keep Chromium's own new tab pages,** which explain those modes.

**Out of scope:**
- Choosing or reordering the shortcuts, or turning the page off.
- Shortcuts that follow a rebinding: Clair has no rebinding.
- A new tab page of the user's choosing, a wallpaper or a search box.
- When a new tab page opens and when the command bar opens over it. `command-bar`, `spaces`, `split-view` and `browser-window` keep deciding that.

## Capabilities

### New Capabilities

- `new-tab-page`: what a new tab page shows: the logo, the shortcuts, when they fit, and in which windows.

### Modified Capabilities

- `search-engine`: the New Tab page is Clair's own, no longer ungoogled-chromium's. It still has no Google logo, search box, Lens or voice search.

## Impact

- **Engine:** one new patch in `engine/patches/clair/` takes the most-visited tiles out of Chromium's `chrome://new-tab-page-third-party` page, which `restore-google-search.patch` already makes every profile's new tab page. That changes the engine key and needs one engine build.
- **`native/ClairUI/`:** one new AppKit view, shown by `PageCardView` over a new tab page; the mono logo from `resources/icon/` bundled as a `ClairUI` resource; five new strings in `Localizable.xcstrings`.
- **Tests:** unit tests for when the view shows and what fits, and a runtime test class for a new window, a visited page and an incognito window.
- **Docs and release notes:** a Changie fragment. `docs/native-window.md` needs no change: it doesn't list features.
- **`migrate-window-to-appkit`:** independent. The new view is AppKit and imports no SwiftUI, so it passes that change's check whichever lands first. Both touch `PageCardView.swift`, so the second to land merges `main` first.
