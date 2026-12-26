# Design

## Context

Why a split's card looks as it does today:

- **Blurry.** `TabSwitcher.requestPreviews` asks for each page at half the card's width, and `RequestPreview` scales it to that width: 158 pixels on a Retina display. A page kept at 3:2 is then 158 × 105 pixels, and `SwitcherPreviewView` draws it at the card's height, 315 × 210 pixels, twice its size.
- **Badly cropped.** `pageFrames(aspects:in:)` gives each page the width its preview has at the card's height. Two such pages overflow the card, which shows only their inner halves.
- **Less of the page than there was.** `ClairTabPreview::Keep` cuts a hidden page's copy to 3:2, the shape of a whole card. A narrow pane loses most of what's below its top there, so filling a tall thumbnail from what's left cuts off its sides.

The two thumbnails share 145.5 × 97 points, which is 3:2, so a thumbnail's shape is 3:2 times its pane's share of the split: 3:4 for equal panes.

## Goals / Non-Goals

**Goals:** a split's card whose pages are sharp and recognizable, for shown and hidden splits alike.

**Non-Goals:** a page without a favicon, the panel's own corners and shadow, and splits of more than two panes, which Clair doesn't have.

## Decisions

### The widths come from the split's ratio, in `SwitcherLayout`

`SwitcherCard` gains the leading pane's share, from `ClairTab.splitRatio`. A pure function in `SwitcherLayout` turns it into the two thumbnails' widths: the inset and the gap come off the preview's width, and each takes its share of the rest, cut to half points so that it's whole pixels on a Retina display and its preview is drawn as it was taken. The up to half a point left over goes to the gap, so equal panes stay equal. The view's constraints and `requestPreviews` both use it, so each page is asked for at the size it's drawn at. `pageFrames(aspects:in:)` goes.

Alternatives:
- **Widths from the previews' shapes,** as now. Rejected: they change as previews arrive and don't show the split's division.
- **Equal halves.** Rejected by the author: Arc's follow the split.

### A page fills its thumbnail

`Page` scales its preview to cover its bounds, centred across and from the top. A single tab's preview follows the same rule.

### The engine keeps a pane at its thumbnail's shape

`KeepPreviews` passes `Keep` the pane's share of the split, from `ClairSplits::RatioOf`, or 1 outside a split. `Keep` cuts the page to 3:2 times that share, at most 315 pixels wide and 420 tall. That is always enough for the thumbnail at two pixels to a point, 291 pixels times the share by 194, and a single tab's preview stays as it is. A split's ratio changes only while the window shows it, so the share at the time it's hidden is the one its card draws.

Alternatives:
- **Fix it in `ClairUI` alone.** Asking for a larger preview would cure most of the blur, but not the cropping of a hidden narrow pane: the engine has already dropped the rest of the page.
- **Keep every page whole.** Rejected: it costs memory for every hidden tab, and a narrow pane at 315 pixels wide would take well over 1 MB.

### The engine cuts to the shape on both sides, then scales

`CutFromTop` takes the size in pixels. It cuts a page taller in shape at its bottom, as now, and one wider at both its sides, then scales what's left to that size. Scaled to the width alone, a wider page comes out too short and `ClairUI` enlarges it, which is the blur above.

### A history entry's icon is nil until it has its own

`BackForwardMenuModel` answers with Chromium's default favicon for an entry without one, which `ClairHost.h` says is nil. The bridge still asks, since that starts the fetch, and passes the icon on only once the entry's favicon is valid.

### The favicons are placed under their thumbnails

Each favicon's centre is constrained to its own thumbnail's, at the height the label row has now. The centres are always more than 70 points apart, so the favicons never meet, however narrow a pane is. The title stays in that row for a single tab.

### The shadow and the frame follow the appearance

They're set where the card already sets its other colours, on an appearance change.

## Risks / Trade-offs

- [A hidden pane's preview can take twice the memory, 315 × 420 pixels at most] → Accepted: about 265 KB more for each, freed with the tab, and only for pages in a split.
- [A hidden split is separated, and a pane that was narrower than half has a preview too small for a whole card, so it's soft] → Accepted: it's captured anew the next time the window shows and hides it.
- [A very narrow pane's thumbnail is narrower than the 24 point icon of a blank page] → The thumbnail clips it.
- [The new shadow is lighter in Light Mode than the 26 %, 7.5 points and 2.5 points down that `docs/reference/arc-tab-switcher.md` has] → The author chose the new values. The note keeps the earlier reading beside them.
- [A page kept before this change is still 3:2] → None is: previews last only as long as the page.
