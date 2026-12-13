# Proposal

## Why

With the sidebar hidden, it took noticeably longer than Arc's to show when the pointer reached the window's leading edge. The reveal waited for the pointer to rest, 80 ms without a move, and every move in the leading inset started that wait over. A real pointer keeps moving as it slows into the edge, and a hand pushing against the screen's edge, with the window against it, keeps sending moves that go nowhere, so the reveal came only once the hand stopped. Arc reveals 100–117 ms after the pointer arrives (`reveal-sidebar-beside-window`'s measurements).

## What Changes

- **The leading inset reveals on arrival.** The sidebar reveals once the pointer has stayed in the key window's leading inset for about 100 ms from when it arrived, whether it still moves there or not. A pointer that leaves the inset sooner, onto the page, doesn't reveal it.
- **Beside the window, a move that goes nowhere doesn't count.** The area beside the window keeps its rest of about 80 ms, so a pointer still heading further out doesn't reveal it, but a move that leaves the pointer where it was, as against the screen's edge, no longer starts the rest over.

**Out of scope:** the slide's own duration, the 100 ms before a revealed sidebar hides, and the overshoot area's size.

## Capabilities

### Modified Capabilities

- `sidebar`: "Revealing the hidden sidebar" reveals about 100 ms after the pointer arrives in the leading inset, moves there included, rather than after 80 ms of rest; "Overshooting the window's edge" keeps the rest beside the window and ignores moves that go nowhere.
