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

### D4. The row away from its pinned URL

`PinCell.HoverLook` is the rule, apart from the views, for a unit test: from whether the row is selected, away, hovered and under Back to Pinned URL, it says whether the pill fills, whether the fill starts after the icon, and whether the "/" and the row's button show.

- The fill after the icon is a second `PillView`, `awayFill`, made once: from 3.5 points after the icon to the pill's end, the pill's height and corners. The row's own pill takes no hover fill while the row is away and not selected.
- Back to Pinned URL is the pill's leading 36 points (`Metrics.PinnedRow.backButtonSize` is the pill's height, from 9 points before the icon), where it was a 38-point square that reached a point past the pill. Its fill has the pill's corner radius; on the selected row only its leading corners are rounded (`PillView.maskedCorners`), and its colour is a 4.5% tint of the pill, as measured, where a row that isn't selected takes the hovered row's fill. `TabListPress` reads the same metrics, so the press follows.
- Beside the recording dot the button stays what it was, 30 points from the dot's end with corners of its own: Arc wasn't seen there.
- The "/" is a 16-point semibold glyph at 36% of the label colour, a point above the pill's middle: 15 points high, 2 across its stroke and 30% darker than the selected pill, as measured.
- The button's fill is one tint on any row, `PinFill.backButtonColor` (4.7% black, or 10% white in Dark Mode), and `backButtonPressedColor` while the mouse is down (6.5% either way): the screenshots of both rows in both modes agree within half a percent. So the earlier 4.5% for the selected row alone is superseded.

### D5. The title slides for "Back to Pinned URL"

`TabListTitleCell.showLine(_:endingBlock:_:animated:)` takes the change into an animation group when the row is in a visible window and Reduce Motion is off: 0.1 s, ease-out, with implicit animation, in which the block's end moves from the title to the line and the line's alpha goes to 1 or 0. The recording shows five frames each way, slowing down, and the fill changing at once. A change counter lets only the last animation's end hide the line; a change without animation ends one under way.

### D6. The title's end and the −

The title's column ends at the button's frame (`titleEnds[.button]`), not 16 points before it: a sharp screenshot of Arc's hovered tab has the text 7 points before the × glyph, which is the 26-point button's inset. The badge's spacing is unchanged. `RowButton` draws `minus` at 15.5 points, semibold, for Arc's 13 by 2 points; the × already measured the same as Arc's, 10 points across.

## Risks / Trade-offs

- [In the recording, Arc's row that isn't selected shows − under the pointer, where Clair shows ×, as `match-arc-pin-buttons` found in Arc 1.177.0.] → Left as it is; the owner decides.
- [The threshold for a title is Clair's: Arc was seen with no title at 2 points of room and "u…" at 31.] → An ellipsis's width is the least that draws something whole.
