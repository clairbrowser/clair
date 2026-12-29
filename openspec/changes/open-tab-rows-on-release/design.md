# Design

## Context

`TabListPress.effect` says what a press on a row does, and `TabListTable.Coordinator` runs it. It had two timings for the same effect: on the press for a row outside the selection (`.endsOnPress`), and on the release for a row selected with others (`.endsOnRelease`), so that the press could drag them all.

## Goals / Non-Goals

**Goals:** one timing, in the one place that has it; the page left alone until a click is a click.

**Non-Goals:** a shared helper or option for clicks elsewhere; any other view's timing.

## Decisions

- **The release's path is the only one.** `.endsOnPress` and `.endsOnRelease` become `.ends`, so the effect no longer asks whether the row is selected with others. What a press selects, a row or a chip, becomes `opens`: a click on either chip shows the split with the pane focused last, so nothing read the chip.
- **The press keeps what it is told now.** The coordinator holds the effect of the press until the release, instead of three values worked out from it.
- **The selection ends with the click, not the press.** Ending it on the press would change the list for a drag that may be cancelled. A drag of a row outside the selection carries that row alone and leaves the selection.
- **A double-click's second release shows the tab again before it renames,** as its second press did: the tab is active by then, so nothing changes.

## Risks / Trade-offs

- **A click that moves more than 4 points is a drag,** and opens nothing, where the press had opened the tab. The row's pill lifts as it happens, and the threshold is the one drags already had.
