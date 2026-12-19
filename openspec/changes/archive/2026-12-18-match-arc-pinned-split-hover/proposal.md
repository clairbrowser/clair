# Proposal

## Why

The owner's screenshots of Arc's recording dot on pinned rows (`arc-reference/`) show one thing Clair does differently. Under the pointer, a pinned split's row shows its − or × and, in Arc, the trailing chip alone narrows to make its room; in Clair both chips narrow by half of it, so the leading chip's title jumps too. In a narrow sidebar Arc's narrowed chip then has no room for a title and shows its recording dot and favicon alone, where Clair would draw a cut ellipsis.

The other screenshots match what Clair does already, and the specs didn't say so: a pinned tab away from its pinned URL shows the dot before its favicon and "/", and a named split's row shows no dot.

## What Changes

- Under the pointer, a pinned split's row narrows only its trailing chip for the row's − or ×. The leading chip keeps its place and its width.
- A split's chip with less room after its favicon than an ellipsis takes shows no title: its recording dot, if any, and its favicon alone.
- The specs say where the dot goes on a pinned tab that is away from its pinned URL, and that a named split shows none. No change in behaviour.

Not in this change: a Today split's row, whose ×s lie over its chips' ends and narrow nothing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `split-view`: new requirements for the room the pinned split row's button takes, from the trailing chip, and for a chip without room for its title; a named split shows no recording dot.
- `sidebar`: a new requirement for the recording dot on a pinned tab away from its pinned URL.

## Impact

- `native/ClairUI`: `SplitCell` and `SplitChipView` (`SplitCell.swift`).
- `native/ClairUITests`: `TabListRowLayoutTests`, `NamedSplitTests`.
- `tests/probe`: two states in `compare.sh`'s `recording` group, for a pinned split's row at rest and under the pointer.
- No change to `native/ClairHost.h` or `engine/`, so the engine key stays the same.
- A Changie fragment, since the change is user-facing.
