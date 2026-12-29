# Proposal

## Why

A press on a tab's row opens the tab at once, before Clair knows whether it's a click or the start of a drag. So a tab can't be dragged from the list without leaving the page first: a split on screen is gone before the drag reaches it, and its panes can't take the tab.

## What Changes

- **A plain click on a row opens it on the release:** a Today tab's row, a pinned tab's and a split's, named or not. A press that becomes a drag opens nothing. Folders' rows, "New Tab", favorites' tiles and rows selected together already wait for the release.
- **The page stays as it is under a drag from the list,** a split included, whose pane under the tab takes the ring and the drop.
- **A plain press on a row outside the selection ends the selection on the release too,** and not when it becomes a drag.

**Out of scope:** every other click in the window. Cmd+click and Shift+click still pick a row on the press.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: "Opening on the release" and "The row a release acts on" replace "Selecting on the press"; "Scrolling to the active tab" follows them.
- `tab-selection`: when the selection ends, and what a drag of a row outside it does.
- `split-view`: a tab dragged from the list onto a split on screen.

## Impact

`TabListPress` and the tab list's coordinator (`TabListTable`), whose two timings become one. No engine change.
