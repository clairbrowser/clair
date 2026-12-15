# Proposal

## Why

The sidebar's update cards cover tabs. The banner takes only the pill's 32 points from the tab list, and draws its taller cards over the list above it, as Arc does. "Update Complete!" stays open until it's closed, and meanwhile hides the Today tabs behind it, which scrolling can't bring out at the list's end; the waiting update's card hides them while the pointer is on it. The author wants neither to cover Today tabs.

## What Changes

- **BREAKING** (specified behavior): the tab list ends above whatever the update banner shows, the pill or an open card, so no tab lies behind it. `software-updates` had the waiting card grow over the tab list without moving it.
- A list that shows its last tab goes on showing it as a card opens: the list moves up as far as that takes, and back as the card closes. A list scrolled elsewhere doesn't move.
- This departs from Arc, whose card covers its tab list (`add-update-banners`, `arc-reference/`).

**Out of scope:** the cards' look, size and motion, and the pill's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `software-updates`: a new requirement, "The update banner covers no tabs", and "The banner opens on hover" no longer has the card grow over the tab list.

## Impact

- `native/ClairUI/UpdateBannerView.swift`, `SidebarViewController.swift`, `SpacePager.swift` and `TabListTable.swift`; `native/ClairUITests/SidebarRootTests.swift`.
- `docs/native-window.md`, where it describes the banner's slot.
- A Changie fragment. No engine input changes.
