# Design

## Context

See `proposal.md` for the differences from Arc and `arc-reference/README.md` for the measurements.

Today (`native/ClairUI/SpaceSwitcher.swift`):

- `SpaceSwitcherView` is a stack of `SpaceSwitcherItemView`s whose widths follow one layout guide, 36 pt down to 10, 34 pt high, overlapping by 2 pt. In `layout()` it tells its items whether the strip is compact, from the strip's room (`isCompact(stripWidth:items:)`), at 24 pt or narrower.
- The current Space's item has its own width constraints (at least the guide's, at least 24 pt), switched on `item.isCurrent`.
- An item draws its icon or dot as a bitmap into one `content` layer, with every implicit animation off, and shows its hover fill at once. It sets `toolTip`, which never shows.
- `TooltipCenter` shows one tooltip, `Tooltip(text:shortcut:)`, below and after the pointer, after 470 ms, and hides it at once when the pointer leaves the control. Moving to another control hides it and starts the delay again.
- A Space has a `profileID`; a profile has only a name (`ClairHost.h`).
- With more Spaces than fit at 10 pt each, the footer's row grows past the footer: its trailing constraint is below required (`SidebarFooterView`, `end`), so the plus button goes out past the sidebar's edge and the last items with it.

## Goals / Non-Goals

**Goals:**

- The switcher behaves as the recordings show, at the sizes they show.
- The tooltip's new chip and its place are options of `Tooltip` any control can use.

**Non-Goals:**

- The fade-out of Arc's tooltip as the pointer leaves, about 250 ms: Clair's tooltips hide at once, everywhere.
- Arc's tooltip colours, and a profile icon: Clair's profiles have none.
- The New Space form's dot, the extra dot after the items while a Space is being made: it is as wide as an item at its widest, now 34 pt, takes no clicks, and gets no tooltip, no hover and no new motion.
- The reorder drag in a strip that scrolls: it works among the items in sight and doesn't scroll the strip.
- A fade at the strip's clipped ends: the owner describes none in Arc.
- Any change to `ClairHost.h` or the engine.

## Decisions

### D1: The tooltip's place is an option of `Tooltip`

`Tooltip` gains `placement`, `.pointer` by default, or `.above(NSRect)`, a rectangle in screen coordinates: the capsule centred over the rectangle, its bottom edge `Tooltip.gapAbove` (3 pt) above the rectangle's top. `TooltipWindow.show` places the capsule from it, then keeps it on the screen as it does today.

A switcher item gives its own frame, on the screen. That is Arc's place: over the item, 3 pt above the 32 pt items (D3a), which is 19 pt above the strip's middle. Arc centres it there and moves it only to stay on the screen, as the owner made clear: in the recording the window was at the screen's edge, so every tooltip started at the same place. Clair's tooltip window is already kept inside the screen's visible frame, the capsule 14 pt in by its shadow's margin, where Arc's is about 8 pt in.

The item is the wide one in a compact strip, and its frame changes as it widens (D4, D5). It gives its tooltip again after its layout, which `TooltipCenter` already follows for a control whose tooltip changes, so the tooltip, shown after its delay, is over the item where it ended. Centred over the item, not the pointer: it then doesn't depend on where in the item the pointer came to rest.

*Alternatives:* a closure on `Tooltip` that answers the origin (not `Equatable`, and the centre compares tooltips to follow a changing label); a second tooltip window for the switcher (two of everything D18 of `replace-browser-window` is careful about). The owner left this choice open.

### D1a: Tooltips of one group change at once

`Tooltip` gains `group: String?`, nil by default. `TooltipCenter` remembers the group of the tooltip that shows. When the control that owns it stops being the owner and the one that takes over has a tooltip of the same group, the centre skips the delay: it shows the new tooltip in the window that is already up, at the new tooltip's place, with no fade, as it already does for a control whose label changes.

The pointer can leave one control before it enters the next, by an event or by a gap between them. So when the owner of a showing, grouped tooltip leaves and nothing of its group takes over, the centre keeps the tooltip up for a grace of 0.1 s (`TooltipCenter.groupGrace`), then hides it; an owner of the same group arriving within it takes the window over. A tooltip without a group hides at once, as today, and so does any tooltip on a click. Only a tooltip that shows passes its window on: crossing items before the delay has run shows nothing early.

The switcher's items share the group `"clair.spaceSwitcher"`. Nothing else has one yet; the top row's buttons or a row's buttons can take one later without more code.

*Alternatives:* the switcher as one hovered control whose tooltip changes with the item under the pointer, which the centre follows today (no new code in the centre, but the switcher would track the pointer itself beside its items' trackers, and no other controls could reuse it); a group as the common superview (the footer's buttons would then join the switcher's, and Arc's don't).

### D2: The profile chip is a field of `Tooltip`

`Tooltip` gains `chip: String?`. `TooltipContentView` shows it between the text and the keys: a 22 pt capsule, the name in the tooltip's ink at 12 pt medium, 8 pt of padding each side, on a fill a step darker than the tooltip's (the ink at about 12%). It is shown as it comes, the name being the user's. The row's spacing stays 6 pt.

`SpacesLogic.SwitcherItem` gains `profileName: String?`, nil with one profile, and `shortcut: [String]`, `["⌃", "1"]` to `["⌃", "9"]` for the first nine and empty after, spelled as the tooltip's other shortcuts are. `SidebarFooterView.update()` already reads the Spaces in `updateConstraints()`; it reads the profiles there too, so a renamed profile or a second one lays the footer out again.

The chip shows only with more than one profile: with one, it says nothing, as the rest of Clair hides its profile controls then (profiles spec, "one profile"). This is the design's call, not the recording's, which had two.

### D3: Compact below 22 pt, the wide item 22.5 pt

`compactItemWidth` becomes 22, and `isCompact(stripWidth:items:)` answers whether the even share is below it, less the same tolerance: Arc's strip is whole at exactly 22 pt. A new `wideItemWidth` is 22.5 pt, what the wide item keeps. `minimumItemWidth` becomes 7 pt: with a 22.5 pt wide item and no overlap (D3a), eight others share 57.5 of the narrowest sidebar's 80 pt, 7.2 pt each, so nine Spaces still fit there, as `nineSpacesFitBetweenTheButtons` checks. Arc's own minimum isn't known: its seven Spaces had 9.5 pt each at 164 pt. A 4 pt dot every 7 pt leaves 3 pt between dots.

### D3a: An item is 34 × 32 pt, and the items touch

The owner chose the new recordings' measurement over the earlier probe's: the hover fill is as wide as the item and 32 pt high, 34 pt wide where the items have room, with nothing between two items. So `itemWidth` becomes 34, `itemHeight` 32 and `spacing` 0: the same 34 pt from one item to the next, and the same strip width, as 36 pt items overlapping by 2. The fill is the item's bounds with a corner radius of 6 pt, `Metrics.IconButton.cornerRadius`, as the 32 pt buttons beside it; Arc's measures 6 to 7. Its colour stays `SidebarFill.hoverColor`, the sidebar's own, which is close to Arc's 8% black. The focus ring follows the same shape.

A press is the item's box, so it is 2 pt shorter and, at the strip's two ends, 1 pt narrower than today; between items the boxes meet where they overlapped. `isCompact(stripWidth:items:)` and the tests' `expectEvenlySpaced` lose their overlap term.

### D3b: An icon is 15 pt across, on the dots' line

The owner found Clair's emoji larger than Arc's. Measured with the recordings' own emoji in a strip of seven Spaces at the recording's width (`width 4 hover`), Clair's were 19 pt across where Arc's are 14 to 15.5: the switcher drew them with a 15 pt font, and an emoji is drawn about a quarter larger than its font size. `iconFontSize` is 12.5 pt, which gives 14.5 to 15.5 pt, within a pixel of Arc's for each of the five. Arc's sit 1 pt above the dots' centre line; Clair's stay centred on it, which the owner prefers to a pixel match. The Space header's emoji, which the owner also found larger than Arc's, is another view's, and no recording shows Arc's header; the owner sent a screenshot of it and asked for it in this change (D3c).

### D3c: The Space header's emoji is Arc's size and place

In the owner's screenshot of Arc's header (a briefcase, at 2x), the emoji's dark pixels span 33 × 29 px from 36 px in, the name starts 88 px in, and the emoji's middle is 1 px under the name's. Clair's, from an 18 pt font in a 26 pt box 16 pt in, spanned 40 × 35 px from 39 px, 9 px before the name, 3 px under its middle. The header's emoji is now a 14 pt font's (33 × 29 px), in room 20 pt wide from 16 pt in with an 8 pt gap to the name, which still starts 44 pt in, and lifted 1 pt: it measures from 35 px, 1 px under the name's middle. The dashed square that shows while the icon is picked keeps its 26 pt, centred on the emoji, so it starts 13 pt in instead of 16.

### D4: The wide item is the hovered one, or the current one

`SpaceSwitcherView` owns the answer. Each item reports its hover to the switcher, which sets `isWide` on one item: in a compact strip, the hovered item if there is one, else the current Space's. `isWide` replaces `isCurrent` in the width constraints (`updateWidthConstraints`) and in `isCompact`'s `!isCurrent`. Outside a compact strip the wide item is always the current one, as today, so a whole strip's layout doesn't change under the pointer.

What an item draws comes from three inputs: `isCurrent`, `isHovered`, and whether the strip is compact.

| | whole strip | compact strip |
|---|---|---|
| wide (hovered, or current at rest) | n/a | icon in full colour, or the 8 pt dot at the current dot's opacity |
| current, hovered or not | full colour, or the dark 8 pt dot | wide unless another is hovered; then a 4 pt dot |
| another Space, hovered | full colour, or the 8 pt dot at a middle opacity (0.45); the fill | the wide item; no fill |
| another Space | grey icon, or the light 8 pt dot | 4 pt dot |

The pointer stays inside the item that widens: the strip's width is constant, and the items that move are those between the old wide item and the new one, so the hovered item keeps one edge and moves the other outwards. It never leaves the pointer, and the hover can't flicker.

While a press or a reorder drag lasts, the wide item doesn't change: the switcher ignores hover changes until the release.

*Alternative:* each item deciding from its own hover (the current Space's item can't know another is hovered).

### D5: Layers that animate, in place of one bitmap

An item's `content` layer becomes three: the grey icon, the full-colour icon over it, and the dot, a layer with a corner radius. Then each change is a property Core Animation animates: the colour is the top icon's opacity; the dot's size is its bounds and radius, its colour its background; an icon turning into a dot is the icon's opacity and scale with the dot's opacity. The fill's colour fades. One duration, `SpaceSwitcherView.motion` (0.18 s, ease-out), as Arc's are 150 to 200 ms; the fill fades out in 0.12 s.

An icon that arrives, as the wide item's or under the pointer, shows at its full size and only fades in, as Arc's; only the one that leaves shrinks towards its dot.

The slide is the strip's layout animated: when the wide item changes, the switcher changes the constraints and runs `layoutSubtreeIfNeeded()` in an `NSAnimationContext` group with `allowsImplicitAnimation`, the same duration and curve. The layers follow their views.

Nothing animates when the strip turns compact or whole as it's resized (Arc changes in one frame), when an item first appears, or with Reduce Motion on, read through a `reducesMotion` closure as the folder popover's, so tests can set it.

*Alternative:* a cross-fade (`CATransition`) of the one bitmap layer. Less code, but the dots would fade between sizes where Arc's grow, and a fade can't slide.

### D6: The strip scrolls in the switcher's own room

`SpaceSwitcherView` holds its strip in a horizontal `NSScrollView` with no scrollers, no background and no vertical scrolling, in place of holding it directly. The strip, the document view, is at least as wide as the clip view at a priority below the items' narrowing, and never narrower than its items at `minimumItemWidth`: while the Spaces fit, it is exactly the clip view's width and everything lays out as today; with more, it is wider and scrolls. The switcher's own width no longer follows its items past the room it has, so the footer's row always ends at the footer's edge: `end` becomes a required constraint, and the plus keeps its place.

When the current Space changes, `show(_:)` scrolls its item into view after the layout (`scrollToVisible`), inside the same animation group as the slide (D5), at once with Reduce Motion on. A resize keeps the current item in view the same way, without an animation.

`isCompact(stripWidth:items:)` takes the document's width, so a scrolling strip is always compact. The tooltip's rectangle (D1) is the item's frame; an item scrolled away from the pointer is no longer hovered, and its tooltip hides. The New Space form's dot stays the strip's last view and scrolls with it; the form scrolls the strip to its end as it opens.

*Alternatives:* narrowing the items below 10 pt (nothing left to click on, and no end to it); wrapping to a second line (the footer is one 50 pt band); hand-rolled scrolling by translating the strip's layer (no elasticity or momentum, and the tracking areas wouldn't follow).

## Risks / Trade-offs

- [A layout animated inside a layout pass] → The wide item changes from a hover or a model change, not from `layout()`: the switcher marks itself and animates in the hover callback and in `show(_:)`, never while laying out, and `isInCompactStrip` is still set in `layout()` without an animation.
- [Hover while the sidebar is being resized, or as the strip turns compact under the pointer] → `isWide` is worked out again in `layout()` from the same three inputs, without an animation.
- [The tooltip, above the footer, covers the last tab rows] → Only while the pointer rests on the switcher, as Arc's; it takes no clicks.
- [A scroll view takes the scroll wheel from the tab list above it] → It only takes events over the footer's switcher, and passes vertical ones on, having no vertical scrolling.
- [Scrolling moves the items under a resting pointer, so the hovered, wide item changes as the strip moves] → That is the compact hover working as specified; the tooltip, if it shows, follows to the item now under the pointer (D1a).
- [The grace keeps a grouped tooltip up for 0.1 s after the pointer leaves the switcher] → Arc's fades for 0.25 s there; a click still hides it at once.
- [Existing tests pin 24 pt] → `nineSpacesTurnCompactInANarrowSidebar` and `anotherSpaceShownInACompactStripTakesTheWideItem` move to 22 and 22.5 pt with the change that needs them.
- [Three layers per item cost more than one] → At most a dozen items; the icons are still drawn once per change of icon, size or appearance.

