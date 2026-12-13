# Tasks

## 1. Reveal on arrival

- [x] 1.1 Reveal 100 ms after the pointer enters the leading inset, without restarting on moves there, and restart the rest beside the window only on moves that change the pointer's location (design D1, D2). Verify with `SidebarPaneTests.movesInTheLeadingInsetDontPutTheRevealOff`, which fails before the change, and `ClairUI`'s unit tests passing.
- [x] 1.2 Add `mouse path` to the probe's tools, a timed path of real pointer moves, for timing a reveal against a recording. Verify that it builds with `tests/probe/tools/build.sh`.
- [x] 1.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
