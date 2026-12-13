# Proposal

## Why

When a tab opens or closes, Arc animates its row in the sidebar: a new tab's row fades in where it goes while the rows below slide down to make room, and a closed tab's row fades out while the rows below slide up into its place. Clair's tab list changed at once for everything but a folder opening or closing and the pinned section collapsing or expanding (`migrate-sidebar-to-appkit` D3), so rows jumped.

## What Changes

- **A tab's row fades in as the tab opens.** The rows below it slide down from where they were, together, in about 0.1 seconds, ease-out, as recorded in Arc.
- **A tab's row fades out as the tab closes.** The rows below it slide up into its place over the same time.
- Both apply to Today tabs, pinned tabs and splits whose rows only come or only go, in the Space shown, with nothing else in the list changing with them. A reorder, a tab replaced by another (as two tabs joining a split), a folder coming or going, a folder or the pinned section toggling, a Space change and Reduce Motion stay at once.

**Out of scope:** the folder and pinned-section slides, which keep their lengths; favorites.

## Capabilities

### Modified Capabilities

- `sidebar`: a new requirement, "Tab rows coming and going", for the animation of a tab's row as the tab opens and closes.
