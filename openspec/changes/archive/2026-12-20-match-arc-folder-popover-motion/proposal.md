# Proposal

## Why

A closed folder's popover (`add-folder-hover-list`) doesn't move or look as Arc's does. Recorded side by side (`arc-reference/`):

- **It comes late.** Arc's first frame comes about 450 ms after the pointer reaches the row; Clair's came 780 to 980 ms after. The rest was 500 ms, and the browser window giving the popover the keyboard held back what the screen showed by another 300 ms or so.
- **It goes late.** Arc's popover starts to fade 83 to 133 ms after the pointer leaves the row; Clair's went 430 to 500 ms after, with a grace of 150 ms.
- **It doesn't move.** Arc's popover grows from its folder's row as it fades in, and shrinks back as it fades out. Clair's had a 50 ms fade that never reached the screen: the popover appeared whole and went at once.
- **The page shows through it.** Over a blue page Arc's surface is (231, 246, 251), Clair's (175, 225, 242).
- **Its bottom is thin.** 3 pt below the last row against 7 pt above the first.
- **A slow pointer loses it.** Arc's popover stays while the pointer is between the row and the popover; Clair's went 0.1 seconds after the pointer left the row, before a slow pointer crossed the 13 pt gap.
- **Its folder's row goes dark.** In Arc the row stays highlighted while its popover shows; in Clair it lost its highlight as the pointer moved into the popover.

## What Changes

- **Sooner.** The popover's first frame comes about 0.45 seconds after the pointer reaches the row, as in Arc: the rest is 400 ms, and the panel is on the screen, transparent, while the pointer rests, so it shows the moment the rest ends. It starts to go 0.1 seconds after the pointer has left the row and the popover, where it waited 0.15 seconds.
- **Growing in and shrinking away.** As it shows, the popover grows from three quarters of its size, at its edge beside the sidebar level with the row, while it fades in, over 0.15 seconds easing out; as it goes, it shrinks back and fades out over 0.1 seconds easing in. With Reduce Motion it shows and goes at once.
- **The keyboard after the motion.** The field takes the keyboard once the popover has grown, and the browser window takes it back once the popover has gone, so that the engine's work on the change doesn't hold the animation back. A key pressed before then goes where it would have gone: to the field as the popover grows in, to the page as it shrinks away.
- **A more opaque surface.** 70% white over the popover's material in Light Mode, and 70% of the window's background in Dark Mode.
- **Even padding.** 5 pt around the rows' pills on every side: below the last, above the first and beside each.
- **The way across counts.** The pointer between the row and the popover keeps it, however slowly it crosses.
- **The folder's row stays lit.** While its popover shows, the folder's row keeps its hover highlight, wherever the pointer is.

**Out of scope:**
- Arc's Dark Mode, which wasn't probed.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tab-folders`: "When the popover shows" says when its first frame comes, about 0.45 seconds after the pointer reaches the row; "When the popover goes" waits about 0.1 seconds, where it waited 0.15; new requirements "The popover's motion", "The keyboard as the popover moves" and "The popover's surface".

## Impact

- **`ClairUI` only:** `FolderPopoverController`, `FolderPopoverPanel.swift` (`FolderPopoverView`, `FolderPopoverPresenter` and the new `FolderPopoverAnimation`), `Metrics.FolderPopover`. No `ClairHost.h` or engine change, so the engine key stays.
- **Tests:** `FolderPopoverTests`. The runtime suite's `testAClosedFoldersPopover` types as soon as the field exists, which the keys passed on to the field cover.
- **Probe tools:** `tools/windows` reports a window ordered in but wholly transparent as `transparent`, so `compare.sh` doesn't take the panel readied during the rest for the popover; `tools/measure` has a `light` test for a light surface over `pages/colour.html`.
