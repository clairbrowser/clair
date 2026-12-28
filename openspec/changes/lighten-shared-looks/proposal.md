## Why

The sidebar's shared looks are heavier than they need to be: in Dark Mode the active tab's row and the fields stand out like buttons, a pressed button fades instead of answering the press, and the active row's shadow shows through its translucent fill as a grey tint.

## What Changes

- Every icon button's press: the fill under it shrinks a little and its glyph darkens, over 0.15 seconds, in place of the whole button dimming at once. In the sidebar, the sidebar button and the URL field's buttons shrink whole.
- Lighter fills, each from one shared constant: the URL field, favorite tiles, pinned-extension tiles and the Site Control Center's tiles in Dark Mode; a hovered row and a hovered icon button; the active tab's row; a selected row in Dark Mode.
- The active tab's row looks the same whether or not its window is key, and casts its shadow in Light Mode only, outside the row.
- Icon buttons' resting grey is a little darker in Light Mode.
- A control's tooltip shows after 0.55 seconds. A tab row's title keeps its 2 seconds.

## Capabilities

### Modified Capabilities
- `sidebar`: a pressed icon control's look, and the active tab's highlight in a window that isn't key.
- `browser-window`: the active tab's highlight in a window that isn't key.

## Impact

`ClairUI` only: `Fills.swift`, `IconButton.swift`, `Tooltip.swift`, `PillView`, and the views that read them. No engine input changes.
