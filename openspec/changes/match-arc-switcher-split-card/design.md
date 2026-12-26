# Design

## Context

Why a split's card looks as it does today:

- **Blurry.** `TabSwitcher.requestPreviews` asks for each page at half the card's width, and `RequestPreview` scales it to that width: 158 pixels on a Retina display. A page kept at 3:2 is then 158 × 105 pixels, and `SwitcherPreviewView` draws it at the card's height, 315 × 210 pixels, twice its size.
- **Badly cropped.** `pageFrames(aspects:in:)` gives each page the width its preview has at the card's height. Two such pages overflow the card, which shows only their inner halves.
- **Less of the page than there was.** `ClairTabPreview::Keep` cuts a hidden page's copy to 3:2, the shape of a whole card. A narrow pane loses most of what's below its top there, so filling a tall thumbnail from what's left cuts off its sides.

A half of the new card is 72.75 × 97 points, which is 3:4.

## Goals / Non-Goals

**Goals:** a split's card whose pages are sharp and recognizable, for shown and hidden splits alike.

**Non-Goals:** the thumbnails following the split's division, a page without a favicon, the panel's own corners and shadow, and splits of more than two panes, which Clair doesn't have.

## Decisions

### Fixed halves, in `SwitcherLayout`

The frame's inset, the gap and a thumbnail's size are constants of `SwitcherLayout`. Constraints place the thumbnails, and `requestPreviews` asks for each page at that size. `pageFrames(aspects:in:)` and the widths it sets in `layout()` go.

Alternative: widths that follow the split, as Arc's do, from `ClairTab.splitRatio`. Rejected by the author: a narrow pane's page would be hard to recognize.

### A page fills its thumbnail

`Page` scales its preview to cover its bounds, centred across and from the top. A single tab's preview follows the same rule.

### The engine keeps previews at 3:4

`Keep` cuts a hidden page to 3:4, the tallest shape any card draws, in place of 3:2, still at most 315 pixels wide. `RequestPreview` already cuts what's kept to the shape asked for, so a single tab's card doesn't change.

Alternatives:
- **Fix it in `ClairUI` alone.** Asking for a larger preview would cure most of the blur, but not the cropping of a hidden narrow pane: the engine has already dropped the rest of the page.
- **Keep the whole page.** Rejected: nothing draws more than 3:4, and a tall window's previews would have no limit but the window's.
- **Keep 3:4 only for a page in a split.** Rejected: a tab split later would lack it, for little memory saved.

### The engine scales to cover, not to the width

`RequestPreview` scales a page wider than the shape asked for so that it covers the height too. Scaled to the width alone, it comes out too short and `ClairUI` enlarges it, which is the blur above.

### The favicons are placed under their thumbnails

Each favicon's leading edge is constrained to its own thumbnail's, at the height the label row has now. The title stays in that row for a single tab.

### The shadow and the frame follow the appearance

They're set where the card already sets its other colours, on an appearance change.

## Risks / Trade-offs

- [A hidden tab's preview can take twice the memory, 315 × 420 pixels at most] → Accepted: about 265 KB more for each hidden tab at worst, freed with the tab.
- [The new shadow is lighter in Light Mode than the 26 %, 7.5 points and 2.5 points down that `docs/reference/arc-tab-switcher.md` has] → The author chose the new values. The note keeps the earlier reading beside them.
- [A page kept before this change is still 3:2] → None is: previews last only as long as the page.
