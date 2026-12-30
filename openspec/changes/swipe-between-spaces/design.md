# Design

## Context

See proposal.md for the motivation and `specs/spaces/spec.md` for the rules.

`SpacePagerView` holds one live `SpacePageView`, which always shows the window's Space. A switch calls `-[ClairBrowser showSpace:]`; the engine answers with `shownSpaceDidChange`, which sets `BrowserWindowModel.spaceSlide`, and the pager then draws the earlier Space in an inert page that slides out as the live page slides in. Slides are additive layer animations: the views stay where layout puts them.

The engine answers within the call, except when the Space's profile has no window in the group yet: it then loads the profile first. For another profile, a different `NSWindow` with its own pager and model draws the slide.

Every scroll over the tab list goes to its `NSScrollView`, which takes sideways gestures too, though it has nothing to scroll sideways.

## Goals / Non-Goals

**Goals:**

- The rules (axis, resistance, half, flick) are in a value type that tests need no view for.
- A swipe ends in the slide a switch already has, for one profile or two.

**Non-Goals:**

- Swiping between more than two Spaces in one gesture, a setting to turn it off, haptics.
- Any change to the engine or to history swipes over the page.

## Decisions

- **Clair reads the gesture's scroll events itself,** as the notice popup does. `NSEvent.trackSwipeEvent` was the alternative: it is meant to follow the Mac's "Swipe between pages" setting, which is about history, ends on its own animation and can't be driven by a unit test.
- **The sidebar's root gets the events by the responder chain,** answering `wantsScrollEventsForSwipeTracking(on: .horizontal)`, for which AppKit's scroll views pass on sideways gestures they can't use. A local event monitor was the alternative: it would have to choose the axis before the list sees the gesture, and leave the list with half of one.
- **`SpaceSwipe` holds the rules.** Offsets are in points, positive to the right. The content goes half as far as the fingers scroll, as Arc's does: macOS speeds up a quick swipe's deltas, so at the full rate a flick would carry the content a whole Space before the lift and leave nothing to slide. It follows the fingers with natural scrolling on or off and is held within one sidebar's width. The speed is over the last 0.1 s before the lift, so fingers that rest have none. A flick is 0.8 sidebar's widths a second.
- **The neighbour is a second inert `SpacePageView`,** the same view that slides out, drawn from `SpacesModel`. The live page only moves. Making the live page show the neighbour early was the alternative: every reader of the model's Space would have to know about two.
- **A handoff carries the swipe into the slide.** As the fingers lift, the pager leaves `BrowserWindowModel.spaceSwipe` (the Space, how far the content is, the list's scroll position) and calls `showSpace`. `shownSpaceDidChange` takes it from the window's model, or from the outgoing window's for another profile, and puts it in the `SpaceSlide`, which starts from there.
- **While a profile loads,** the pager slides the neighbour in and waits up to 2 seconds. If the Space hasn't shown by then, it slides back.
- **A page of a fixed Space has its own collapse,** passed in, not the window's, which has already changed when it slides out.

## Risks / Trade-offs

- [The development Mac is a virtual machine with no trackpad] → Synthetic gesture events, with phases, drive the unit tests and the running app. The feel (the flick's speed, the resistance) needs a person on a real trackpad; both are constants in `SpaceSwipe`.
- [The live list may scroll to its active row at the switch, where the neighbour's page didn't] → Only in a list longer than the sidebar; the neighbour starts from the same scroll position as the live list, so the rest matches.
