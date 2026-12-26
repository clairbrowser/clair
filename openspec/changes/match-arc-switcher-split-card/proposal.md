# Proposal

## Why

A split's card in the Ctrl+Tab switcher is blurry and badly cropped. Its pages are drawn at up to twice the size they were captured at, and each shows only the half next to the other page, so neither is easy to recognize. Arc shows each page as a thumbnail of its own.

## What Changes

- **Sharp thumbnails.** A split's pages are captured at the size they're drawn at, not enlarged.
- **Better cropping.** Each thumbnail shows its page from the top, at the page's full width when the pane is tall and narrow, and the middle of it when the pane is wider than the thumbnail.
- **Arc's thumbnails.** Each page has its own rounded thumbnail in a frame, 4 points in from the frame's edges and 4 points apart.
- **The split's own division.** Each thumbnail is as wide as its pane's share of the split, as in Arc.
- **A favicon under each page.** Each favicon sits below its own thumbnail, at its leading edge. Today both are together at the card's leading edge; Arc centres each under its thumbnail.
- **Arc's preview style on every card.** Previews have corners of 6.5 points, in place of 5, and Arc's shadow, which is stronger in Dark Mode than in Light Mode.

Unchanged: a split is one card, with no title. What a page without a favicon shows is a pull request of its own (#566).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-switcher`: adds requirements for a split's thumbnails, what they show, their favicons, and the preview's corners and shadow.

## Impact

- `ClairUI`: `TabSwitcher.swift`, `TabSwitcherLogic.swift` and `TabSwitcherTests.swift`.
- The engine's overlay: `clair_tab_preview.h` and `.mm`, and `ClairBrowserWindow`'s `KeepPreviews` and `RequestPreview`. This changes the engine key, so the pull request needs an engine build. `ClairHost.h` doesn't change: `splitRatio` is already in it.
- Memory: the preview of a hidden page in a split takes up to about 530 KB, where it takes up to about 265 KB now. Other tabs' don't change.
- `docs/reference/arc-tab-switcher.md`, `docs/product.md` and a Changie fragment.
