# Proposal

## Why

The sidebar's rows leave small things unsaid or unfinished. With the command bar open for a new tab, two rows are lit. The line under the tab list shows even when nothing is hidden below it. A pinned tab on another site shows the pinned page's icon beside the other page's title, and does nothing on a middle-click. A folder is renamed only from its menu, and its popover splits a split in two.

## What Changes

- **"New Tab" is the lit row** while the command bar is open for a new tab, and the active tab's row isn't.
- **A line at each edge of the tab list** only while rows are hidden past it, fading in and out, in place of one under the list whenever it scrolls.
- **Rows spring** as they're pressed, "New Tab" without fading, and a pinned split's row springs as its − closes its pages.
- **A pinned tab away from its pinned URL** shows the current page's icon, and the pinned page's under the pointer. A middle-click on a pinned tab does what its button does.
- **A shared tab's row has a yellow ring** in place of the recording dot, which is left to the camera and the microphone.
- **Favicons** on rows have rounded corners, and one of a single colour that would be lost is recoloured.
- **A title ends earlier**, clear of the row's button. A rename field takes the room of the speaker, the button and the Peek's badge.
- **Folders:** a smaller, shaded icon, grey in Dark Mode; a medium name; two quick clicks on the name rename it. The popover lists a split in one row, and stays once it's used.
- **Split rows:** chips 4 points apart, in one shade, with titles closer to their ends.

**Out of scope:** the favorites; the motion of rows that come, go and are dragged; the recording dot in a split's chip, on a favorite and in the tab switcher, which still shows for a shared page.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: the lit row, the lines at the list's edges, the press, the ring, the row's favicon and the title's end.
- `tab-names`: what a row hides while it's renamed.
- `pinned-tabs`: the icon away from the pinned URL, and the middle-click.
- `tab-folders`: the icon, renaming with a double-click, and the popover's splits and when it goes.
- `split-view`: the chips' gap, and the pinned split's row as its pages close.

## Impact

`ClairUI` only: the tab list's cells and table, the folder popover, and the lines that the footer, the update banner and the media player drew, which the list now draws itself. No engine input changes. `TabSharingTests` looks for the ring.
