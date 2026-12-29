## Why

The downloads list opens in a popover over the page, shows no picture of a file, and loses a file that was moved. The flight of a starting download ends at nothing while the sidebar is hidden.

## What Changes

- Pointing at the downloads button shows the newest four downloads over the bottom of the tab list; clicking it shows the latest one in Finder.
- Rows show the file's picture, how long ago it came or the time left, and can be dragged out.
- Files that were moved or renamed are followed, across relaunches; files that are gone are struck through.
- The flight falls as under gravity, starts at the pointer, and lands on a button over the page while the sidebar is hidden.
- A tip explains the button once.

## Capabilities

### Modified Capabilities

- `sidebar`: the downloads button, its list and the download start animation.

## Impact

`ClairUI` (footer, sidebar root, overlays), the contract `ClairHost.h` and `ClairDownloads` in the overlay, so a new engine; the probe's states; one profile preference, `clair.downloads.files`.
