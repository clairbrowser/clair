# Tasks

## 1. The slot's height (design D1)

- [x] 1.1 Give `UpdateBannerView` its `room`, from its card's drawn height, and have `SidebarRootView` size the slot by it, as a banner comes, changes and leaves and on each frame of the waiting card; verified by `SidebarRootTests.theCompleteCardTakesItsRoomFromTheList` and `theOpenWaitingCardTakesItsRoomFromTheList`
- [x] 1.2 Lay the sidebar out soundly with each card at the window's least height and the sidebar's least and greatest widths; verified by `SidebarRootTests.theSidebarLaysOutSoundly`

## 2. The list's end (design D2)

- [x] 2.1 Keep the last tab in view as the slot grows; verified by `SidebarRootTests.theListsLastTabStaysInViewAboveTheCard`, `aListScrolledElsewhereStaysWhereItIs` and `tabsThatComeWithTheCardDontScrollTheList`

## 3. Documentation and checks

- [x] 3.1 Describe the slot in `docs/native-window.md`, and add a Changie fragment
- [x] 3.2 Compare the banner's states with `main` (`tests/probe/compare.sh --states banner-complete,banner-overflow,banner-waiting,banner-open`), and walk the window's sizes (`tests/probe/resize-walk.sh --states shown`) — only `banner-overflow` differs, where the list now ends above the card, with no element differing; the walk found no faults
