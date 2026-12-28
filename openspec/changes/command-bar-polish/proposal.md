# Command bar polish

## Why

The author reviewed the command bar row by row and chose how it should look and answer the keyboard and pointer. Today a hovered and a selected row can be lit at once, results that arrive late move the selection from under the arrow keys, the field doesn't say what an arrowed row opens, and there's no way to open several results in a row or one beside the page.

## What Changes

- The pointer selects the row it moves over; there's no separate hover look. Rows have a gap between them that takes no click.
- Up and Down go round the list, show the row's address or query in the field, and hold the list still. With modifier keys they edit the text.
- Command+Return opens a background tab and keeps the bar open. Option+Return opens a split beside the page.
- The icon before the field follows what Return opens.
- A site search has its site's colour: a solid pill, and a glow as it's entered. Esc leaves it before it closes the bar.
- Rows show the page's address with its path, and "Switch to Tab" with an arrow.
- Over a split's pane the bar follows the pane's middle and keeps away from the window's edges.
- New sizes, spacing and colours for the panel and its rows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `command-bar`: appearance, suggestions, keyboard control, site search and deletion.
- `split-view`: the command bar over the focused pane.

## Impact

`CommandBarModel`, `CommandBarPanelView`, `WindowOverlaysView`; `ClairHost.h` and the engine's autocomplete session (a new engine).
