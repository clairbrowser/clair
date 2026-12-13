# Design

## Context

`SpaceSwitcherView` is a row of `SpaceSwitcherItemView`s overlapping by 2 pt, each as wide as a layout guide of 10 to 36 pt (`adopt-idiomatic-appkit-window` D6). Each item drew the Space's icon at 15 pt or an 8 pt dot, whatever its width. The footer's row left 2 pt between the switcher and each button.

## Arc, measured

Measured on 2026-12-13 in Arc's window with the probe (`tests/probe/`), dragging the sidebar's edge with real mouse events from 164 to 500 pt, with three, five and nine Spaces (the extra Spaces made for the run and deleted afterwards). Frames come from Arc's accessibility tree (`SidebarDockItem-…`), dot sizes from screenshots at 2 px per point.

- The downloads button is 8–40 pt and the plus button starts at the sidebar's width less 40. The items start at 41 pt when they fill the room, and reach the plus: nine 35 pt items fill 41–340 in a 380 pt sidebar. Where they fit at 36 pt, the strip is centred on the sidebar.
- Items overlap by 2 pt and are as wide as each other, at most 36 pt, at least 10.
- Once the items are 24 pt or narrower (nine Spaces at 281 pt and below, five at 193 and below; three never, even at 164), the strip is compact: every item but the current one's draws a 4 pt dot in the other Spaces' grey, an icon too, and the current one's is 24 pt wide, drawing its 8 pt dark dot or its whole icon in colour (14 pt of ink). At 283 pt nine Spaces' items are 24.2 pt and whole again.
- At 164 pt nine Spaces' items are 10 pt and the current one's 24; the last item reaches 5 pt under the plus button.

## Decisions

### D1. The current item keeps 24 pt by constraints

Another Space's item is as wide as the guide, as before. The current one's is at least the guide and at least 24 pt, both required, and as wide as the guide at `.sidebarWidth - 50`: above the items' own narrowing (`.sidebarWidth - 100`), so it narrows with them down to 24 pt, and below the end of the footer's row (`.sidebarWidth - 10`), so below that it stays at 24 pt rather than pushing the plus out. A change of the current Space swaps the constraints from `show`, which runs in the footer's `updateConstraints()`.

### D2. The strip turns compact from the guide's width

The switcher decides in its `layout()`, before its items are laid out, whether its strip is compact: whether its room, less the New Space form's dot, shared by its items with their 2 pt overlaps, gives each 24 pt or less (`SpaceSwitcherView.isCompact(stripWidth:items:)`), and tells every item. It reads its room rather than an item's or the guide's frame, which Auto Layout rounds to the backing's pixels: on a 1x display nine Spaces' 24.3 pt items in a 284 pt sidebar come out 24 pt, and would have turned compact where Arc's don't. Another Space's item in a compact strip is compact. A compact item draws a 4 pt dot in the other Spaces' colour and no icon, and doesn't dim, since its icon isn't shown.

### D3. Arc's room

The footer's row leaves 1 pt after the downloads button and none before the plus (`Metrics.Footer.switcherLeadingGap`, `switcherTrailingGap`), so the strip's room is the sidebar's width less 81 pt, as Arc's, and turns compact at Arc's widths.

## Risks / Trade-offs

- [Nine Spaces at the narrowest sidebar need 88 pt and the room is 83] → the plus button moves 5 pt towards the sidebar's edge, still inside it; Arc lets the last item slide under its plus instead, which hides part of it.
- [The current item is wider than the others in a compact strip, so the items' centres aren't evenly apart] → a drop finds its slot from the laid-out centres (`SpacesLogic.dragTarget(from:translation:centers:)`), the nearest one to where the dragged item's centre was let go, rather than from one pitch.
