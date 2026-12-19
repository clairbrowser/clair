# Proposal

## Why

The owner's screenshots of Arc's recording dot on pinned rows (`arc-reference/`) show one thing Clair does differently. Under the pointer, a pinned split's row shows its − or × and, in Arc, the trailing chip alone narrows to make its room; in Clair both chips narrow by half of it, so the leading chip's title jumps too. In a narrow sidebar Arc's narrowed chip then has no room for a title and shows its recording dot and favicon alone, where Clair would draw a cut ellipsis.

The owner's recording of a pinned tab away from its pinned URL shows more: under the pointer, a row that isn't selected fills only after its icon and loses its "/"; Back to Pinned URL is the leading end of the row's pill, not a square that reaches past it; the row's − goes while the pointer is on it; and the "/" is heavier than Clair's.

The other screenshots match what Clair does already, and the specs didn't say so: a pinned tab away from its pinned URL shows the dot before its favicon and "/", and a named split's row shows no dot.

## What Changes

- Under the pointer, a pinned split's row narrows only its trailing chip for the row's − or ×. The leading chip keeps its place and its width.
- A split's chip with less room after its favicon than an ellipsis takes shows no title: its recording dot, if any, and its favicon alone.
- A pinned tab away from its pinned URL looks under the pointer as Arc's does: the fill after the icon on a row that isn't selected, Back to Pinned URL as the pill's leading 36 points, tinted on the selected row with a straight edge after the icon, no − or × beside it, and a medium-weight "/".
- Hovering the icon slides the title up and fades "Back to Pinned URL" in, in about 0.1 s, and back; the button is darker while the mouse is down on it.
- A hovered tab's or pinned tab's title runs up to its button's frame, 7 points before the glyph, where it ended 16 points earlier. The − of Close and Keep Pinned is 13 points across and 2 thick, as Arc's, where it was 10.
- The specs say where the dot goes on a pinned tab that is away from its pinned URL, and that a named split shows none. No change in behaviour.

Not in this change: a Today split's row, whose ×s lie over its chips' ends and narrow nothing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `split-view`: new requirements for the room the pinned split row's button takes, from the trailing chip, and for a chip without room for its title; a named split shows no recording dot.
- `pinned-tabs`: new requirements for the look of a row away from its pinned URL under the pointer, and for the motion and the press of Back to Pinned URL.
- `sidebar`: a new requirement for where a hovered row's title ends.
- `sidebar`: a new requirement for the recording dot on a pinned tab away from its pinned URL.

## Impact

- `native/ClairUI`: `SplitCell` and `SplitChipView` (`SplitCell.swift`), `PinCell` and `PillView` (`TabListCells.swift`, `TabListCell.swift`), `Metrics.PinnedRow`, `PinFill`.
- `native/ClairUITests`: `TabListRowLayoutTests`, `NamedSplitTests`, `TabListPressTests`.
- `tests/probe`: two states in `compare.sh`'s `recording` group, for a pinned split's row at rest and under the pointer, and four in `sidebar` for the row away from its pinned URL: hovered while selected, and at rest, hovered and under Back to Pinned URL while another tab shows.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
