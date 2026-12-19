# Design

## Context

See `proposal.md` for why, and `arc-reference/README.md` for Arc's measurements. `SplitCell` lays its chips out in a stack view with equal widths, beside the row's button in an outer stack: the button, shown, takes its room from all the chips alike. `add-split-view`'s own reference already said "the trailing chip narrows to make room"; the code didn't follow it.

## Decisions

### D1. Every chip but the last holds its share of the pill

The chips' stack fills, no longer equally. Each chip but the last has a width constraint, made with the chips: the pill's width over the number of chips, less its share of the row's two insets and the gaps. A ratio is what anchors are for under the layout rules. The last chip takes what's left: the same share without the button, and that less the button and its gap (26 + 3 points) with it, which is what Arc's trailing chip gives up.

The constraint's priority is 740: below `.control` (760) and a stack view's insets (750), above a title's wish for room (250). In a pill too narrow for it, deep in folders, the last chip's icon and insets win and the chips share what's left, as before (`nest-tab-folders` D5), and no required constraint fails.

*Alternative:* keep equal chips under the button and inset the last chip's content. Rejected: Arc's grey pill itself ends before the button.

### D2. A chip without room for an ellipsis draws no title

`SplitChipView` works out, in `layout()` from its own bounds, the room after its icon: its width less its stack's insets, the icon and the gap. Below the width of "…" in the row's font, the title's alpha is 0; it stays in the stack, so nothing else moves and no layout pass follows from it. The chip's accessibility label and tooltip are the chip's, not the label's, and don't change.

*Alternative:* hide the label. Rejected: a hidden view leaves the stack, which changes the layout from inside a layout pass.

### D3. Rows are shown hovered through `showHover(_:)`

`SplitCell.hoverChanged()` now calls `showHover(box.isHovered)`. The unit tests call `showHover(true)`: their `box.onHover?(true)` never showed the button, since the row's tracker wasn't hovered, so the row's layout with its button was never checked. They check it now, at the sidebar's limits and seven folders deep.

## Risks / Trade-offs

- [The threshold for a title is Clair's: Arc was seen with no title at 2 points of room and "u…" at 31.] → An ellipsis's width is the least that draws something whole.
