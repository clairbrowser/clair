## Why

The tab list jumps where it could move. A tab that becomes active out of view stays there, rows come and go in a tenth of a second, a drag turns every row it passes into a split, and a closed pinned tab's row gives no sign. The author reviewed these one by one and chose how each should behave.

## What Changes

- The list scrolls to the tab that becomes active, to one opened behind it and to a new folder being named.
- Tabs' rows come and go in 0.22 seconds, a closing row fading over those that move up.
- The − on a pinned tab's row kicks the row, and the second press of a double-click shrinks no tab.
- A dragged row floats at rest on a slightly clear pill, and its place in the list fades.
- A drag makes a split once it has rested 0.2 seconds on a row's middle. The preview slides, with a slot in the text's colour.
- A Today tab dropped on a pinned tab's row makes a pinned split in its place, where it made a Today split with a copy.
- Any folder takes a drop on its row's middle half, and all of "New Tab" is the top of Today.
- Cmd+click on the active tab's row takes it out of the selection.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: a dragged row's look, where Today starts for a drag, double-click presses, rows coming and going, scrolling to the active tab.
- `pinned-tabs`: the − kicks the row; drops that make a split.
- `split-view`: resting before a split, its preview, a drop on a pinned tab's row.
- `tab-folders`: drops on a folder's row, a new folder out of view.
- `tab-selection`: the active tab's row can be taken out.

## Impact

`ClairUI`'s tab list, split preview and selection, and the drop that makes a split. No change to the engine or its contract. Out of scope: animating reorders, pinning and unpinning, which stay at once.
