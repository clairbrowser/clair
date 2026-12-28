## Why

The toolbar is one grey on every page, so a dark page has a light band across its top in Light Mode, and a white one a dark band in Dark Mode. Taking the page's own colour makes the toolbar and the page read as one surface.

## What Changes

- The toolbar's background, a split's pane headers' and the Peek's toolbar's is the page's colour, read at the page's top-right corner once a load ends. Until then it's the colour the tab last had, else white, or black while websites are dark.
- The background fades to a new colour, and changes at once on a tab switch and with Reduce Motion on.
- The toolbar's text, symbols, fills, line and badges take their Light or Dark Mode values by how light the toolbar is, not by the app's appearance. So does the loading indicator where it lies over the toolbar.
- With no tab, the toolbar keeps its grey.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `page-toolbar`: the toolbar's background and what decides its light or dark look.
- `browser-window`: the loading indicator's colour over the toolbar.

## Impact

`ClairUI` only: the page headers, the cards' toolbar lines, menus and popovers opened from a header, the loading indicator, and a new record of the pages' colours. No change to `ClairHost.h` or the engine.
