# Design

## Context

The sidebar is a column whose tab list takes the room the other sections leave (`adopt-idiomatic-appkit-window` D6). The update banner has a slot in it, between the list and the footer, 32 points tall while a banner shows: the pill's 24 and 8 below it. `add-update-banners` D4 drew the open cards over the list from that slot, as Arc does, and accepted that they cover the last tabs. "Update Complete!" is 59 points tall and the waiting card 63, so they covered 35 and 39 points of the list, about a tab.

## Decisions

### D1. The slot is as tall as what the banner shows

`UpdateBannerView.room` is the height of its pill or card as it's drawn, with the 8 points below. `SidebarRootView` gives the slot that height, and the list, which takes what's left, ends at the card's top edge. The line that shows while the list scrolls follows it there.

- **The waiting card** changes its height a frame at a time, from its own animation driver. Each frame sets the slot's height too, outside a layout pass, so the list's end follows the card's top edge as it opens and closes.
- **With Reduce Motion** the card fades at its full height, so the slot takes that height as it starts to open, and gives it back once it has faded out.
- **"Update Complete!"** has its whole height from the start, and slides in and out with its slot as before. When the pill replaces it, the slot shrinks in the same animation group as a slide.

*Alternative:* keep the fixed slot and give the list a bottom inset as tall as the card. Tabs would still be drawn behind the card at any scroll position but the end.

*Alternative:* open the waiting card without hover, or downward. Neither has room: the footer is below the pill.

### D2. A list that shows its last tab keeps showing it

A shorter list cuts off its last rows, which would hide the same tabs the card covered, and the waiting card closes before the pointer can scroll to them. So when the slot grows and the last row is in view, the list scrolls to its end in the layout that makes it shorter. As the slot shrinks, AppKit scrolls the list back, since it leaves no room below the rows that it can fill.

- A list whose last row is out of view stays where it is.
- Rows that come in the same layout, as restored tabs do at launch, don't scroll the list: it compares where the rows ended before and after.
- Only the banner does this. A window made shorter cuts the list off at its end, as before.

## Risks / Trade-offs

- [Hovering the pill moves a full list] → by at most 39 points, with the card's own motion, and only when its last tab shows. A list with room to spare doesn't move.
- [The sidebar lays out on each frame of the card's opening] → for about 0.3 s, and the rows that stay don't change.
