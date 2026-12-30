# Tasks

## 1. The rules

- [x] 1.1 Add `SpaceSwipe` (axis, travel, resistance, step on lifting) with `SpaceSwipeTests`; verify the suite passes

## 2. The pager

- [x] 2.1 Give a page of a fixed Space its own collapse and scroll position, and `SpaceSlide` the earlier Space's collapse; verify with a test that the earlier Space's page keeps its collapse
- [x] 2.2 Make `SpacePagerView` follow a swipe: the neighbour's page, springing back, the handoff to the slide, waiting for a profile, Reduce Motion; verify with tests in `SpacePagerTests`, and in `ProfilesTests` for a swap between profiles

## 3. The gesture

- [x] 3.1 Route sideways gestures from the sidebar's root to the pager, leaving a strip that scrolls alone; verify with tests in `SidebarRootTests` that send scroll events with phases to the tab list
- [x] 3.2 Note in `docs/native-window.md` how the gesture reaches the root, and in `docs/product.md` that a swipe stops at the ends; add a Changie fragment

## 4. Integration

- [x] 4.1 Run the unit suites the change touches and `scripts/check-localization.sh`
- [x] 4.2 Drive a packaged Clair with synthetic trackpad gestures and check in a recording: following, switching, springing back, the ends, vertical scrolling
