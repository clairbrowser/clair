# Tasks

## 1. The compact switcher

- [x] 1.1 Keep the current Space's item at least 24 pt wide, and draw the others as 4 pt dots once the items are 24 pt or narrower (design D1, D2). Verify with `SidebarFooterTests.nineSpacesTurnCompactInANarrowSidebar`, `threeSpacesStayWhole` and `anotherSpaceShownInACompactStripTakesTheWideItem`, and `ClairUI`'s unit tests passing.
- [x] 1.2 Give the switcher Arc's room, 1 pt after the downloads button and up to the plus (design D3). Verify with `SidebarFooterTests.theStripNarrowsBetweenTheButtons` and by comparing the test copy's footer frames with Arc's at 164, 228, 281 and 284 pt with nine Spaces (`tests/probe/sidebar-state.sh --spaces 9 --width <n>`).
- [x] 1.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
