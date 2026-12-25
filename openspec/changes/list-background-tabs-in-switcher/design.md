# Design

## Context

`ClairUI` hears of tabs only as whole lists, in which a new tab looks like a restored, imported or moved one.

## Decisions

- **The engine says which tabs are new.** `ClairSpaceTabs::Insert` knows: a restored, imported or moved tab joins with its place, a new one without. It tells the holding window after the list that adds the tab. The alternative, comparing lists in `ClairUI`, would have to guess which tabs a launch restored, since each Space's list arrives on its own.
- **Every new tab is reported, active or not.** One that opens to be shown moves to the front by `-activeTabDidChange:` anyway.
- **Opened isn't shown.** `RecentTabs` remembers which entries the window hasn't shown: dragging the shown tab onto its page splits it with the tab shown before, never with one opened since.

## Risks

- A tab an extension opens in a hidden window of another profile isn't in the recents after a swap, as the shown window's list replaces its own.
