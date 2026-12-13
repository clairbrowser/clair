# Design

## Context

`SidebarRevealController` revealed the hidden sidebar after `revealRest`, 80 ms without a mouse move, restarted by every move in the leading inset's tracking area and by every move the local monitor saw beside the window (`reveal-sidebar-beside-window` D1). That design reasoned that 80 ms of rest gives Arc's 100–117 ms from arrival "once the slide starts", which holds for the probe's hover, a single jump to the edge. A real pointer doesn't stop at once: it slows into the edge over several moves, and with the window against the screen's left edge, as a window filling the screen is, a hand still pushing sends moves whose location doesn't change. Each one put the reveal off by another 80 ms.

## Decisions

### D1. The inset reveals 100 ms after arrival

Entering the leading inset's tracking area starts `revealDelay`, 100 ms, and moves in the inset no longer restart it; a move there only starts the wait should the entry have gone unreported. Leaving the inset onto the page cancels it, as before, so a pointer crossing the 10 pt inset quickly, or moving along the page near it, doesn't reveal the sidebar. 100 ms is the low end of Arc's measured 100–117 ms from arrival.

*Alternative:* keep the rest and ignore moves that go nowhere. Rejected: it fixes only the window against the screen's edge, and still adds the pointer's slowing down, which Arc doesn't wait for.

### D2. Beside the window, the rest stays, without moves that go nowhere

Beside the window, where a pointer may be on its way to something further left, the reveal still waits for `revealRest`, 80 ms without a move, but the monitor restarts it only when the pointer's location changes. A pointer that crosses the inset and leaves the window keeps the inset's wait under way until a move beside the window restarts it as a rest.

## Risks / Trade-offs

- [A pointer moving slowly along the leading edge reveals the sidebar] → as in Arc, which reveals 100–117 ms after arrival whatever the pointer does next; leaving the inset hides it again 100 ms later.
- [Arc's behaviour with moves in the inset wasn't measured with real events] → the owner's Arc window couldn't be driven into a hidden sidebar by posted events on 2026-12-12 (it stayed revealed, its window not key); the measurement from arrival is the one `reveal-sidebar-beside-window` recorded.
