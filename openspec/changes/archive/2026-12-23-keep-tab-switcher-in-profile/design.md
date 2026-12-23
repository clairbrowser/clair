# Design

## Context

Each window keeps one `RecentTabs` list, and the browser swapped in for another profile's takes the list of the one it replaces (`add-tab-switcher-and-tabs-menu` D1). The switcher opened on that list as it was, whatever profile each tab was of. That change's probe of Arc found recents spanning Spaces, but records nothing of Spaces of two profiles; the author says Arc keeps to one.

## Goals / Non-Goals

**Goals:**
- Ctrl+Tab never leaves the shown profile.

**Non-Goals:**
- A setting for the old behavior.

## Decisions

### D1. One list per window, filtered when the switcher opens

The window's list stays as it is, across profiles and handed over on a swap. `recentTabIDs`, which the switcher opens on, keeps only the entries among the tabs of the shown Space's profile: its Spaces' tabs and pinned tabs, and its favorites. The filter comes before the switcher's limit of five cards, so other profiles' tabs take none of them. An incognito or guest window's Space has no profile of the user's, and its list, which only holds its own tabs, isn't filtered.

*Alternative:* a list for each profile, or none handed over on a swap. Rejected: the first needs every place that keeps the list to know each tab's profile, and the second ties the order to each profile's browser, which the window group can replace.

`switcherTabs` still lists every profile's tabs, since the media player's cards span them.

### D2. The window swapped in adds the tab it shows

The engine reports a new active tab only when it changes. A window restored at launch and first shown by a swap keeps the tab it already had, which the list it takes over lacks: that tab would be missing from the switcher, and with only its profile's tabs left to list, Ctrl+Tab would do nothing after the next tab opened. So after taking the list, the window moves its active tab to the front when the Space it now shows lists it. If the engine then shows another tab, that one goes in front as usual.
