# Refine the Spaces and the sidebar's footer

## Why

An audit of the main window found that the Space switch is too abrupt to follow, that the New Space form and the footer's controls change without motion or feedback, and that a Space's name stays in edit when the user goes on to something else.

## What Changes

- The Space switch slides about 2.5 times slower. The New Space form comes in and goes with a slide of its own.
- The Space header is as tall as a tab row's pill.
- A Space's name is kept, and its field closed, when the keyboard leaves it. Rename Space… no longer docks a hidden sidebar.
- The Space switcher: a pressed item shrinks, a dragged one stops at the strip's ends, hovers fade over 0.25 seconds, and the compact strip's widths are 8 and 22 points, its wide item moving at once on a change of Space.
- The footer's plus springs into a × and keeps its fill while its menu is open; Up and Down work there with no row highlighted.
- The New Space form's icon button shows the pointer, and its Profile row has a layout for a narrow sidebar.

## Impact

- Specs: `spaces`, `sidebar`.
- Code: `ClairUI` only. No engine change.
- Nine Spaces no longer fit in the narrowest sidebar, whose switcher then scrolls: eight do.
