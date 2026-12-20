# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for Arc's measurements and Clair's before this change.

- **The popover** is a borderless `NSPanel`, a child of the browser window, made by `FolderPopoverPresenter` when `FolderPopoverController`'s rest ends (`add-folder-hover-list` D1, D2). It was made key as it showed, and faded in and out over 50 ms with `NSAnimationContext` on the window's alpha.
- **Its surface** is an `NSVisualEffectView` with the `.popover` material, blending behind the window.
- **Measured in Clair with timing logs** on the main thread and recordings of the screen: the rest ended on time; making the panel and ordering it in took about 70 ms; and what the screen showed then lagged the main thread by 200 to 400 ms more. Shown without taking the keyboard, it lagged about 100 ms, and a panel already on the screen hardly at all.

## Goals / Non-Goals

**Goals:**
- The behavior in `specs/`, matching Arc's recordings.

**Non-Goals:**
- Changing when the popover goes, or the keyboard's end state: it still has the field while the popover shows, and goes back to where it was.

## Decisions

### D1. The motion is stepped on the display link, with the window's shadow taken each frame

`FolderPopoverAnimation` sets, each frame of the view's display link, the panel's `alphaValue` and its content's `sublayerTransform`, a scale about the anchor, and calls `invalidateShadow()`. Its progress is opacity; the scale follows it, from `startScale`, 0.75, to 1, which is how Arc's frames relate the two. Showing eases out (cubic) over `showDuration`, 0.15 s; going eases in (quadratic) over `hideDuration`, 0.1 s, from wherever the growing in had got to, in that share of the time. Its clock starts at its first frame, so work on the main thread before then doesn't eat it.

- **The anchor** is the content's leading edge, level with the folder's row: Arc's leading edge moved 3 pt while its trailing edge moved 31, and it centres on the row.
- **Alternative: Core Animation animations on the content's layer.** They run off the main thread, but the window's shadow, which the window server takes from the window's content only when asked, would keep the size it had as the popover was ordered in. Rejected.
- **Alternative: the window's frame.** It would lay the content out at each size rather than scale it. Rejected.
- **Reduce Motion:** no animation; the popover shows and goes at once, as before.

### D2. The keyboard moves only once the motion is over

The browser window giving the keyboard up, or taking it back, sets the engine working, and the screen shows nothing new from the app for 300 to 500 ms, which swallowed the whole animation. So the panel takes the keyboard when its growing in ends, and the browser window takes it back when the popover has shrunk away. Meanwhile a local key monitor passes a key on: as the popover grows in, a key without Command or Control makes the panel key and goes to the field, so typing at once still searches and Esc still closes it, while a shortcut goes to the browser window as it would; as it shrinks away, any key gives the browser window the keyboard back first. When a popover still has the keyboard as another shows, from one folder to the next, the keyboard moves between the two panels at once: the browser window takes no part.

- **Alternative: the keyboard a turn later.** Tried: the screen lagged as before.
- **Alternative: keep the browser window key and pass every key to the field.** The field wouldn't draw its caret, and its editing depends on its window being key. Rejected.

### D3. The panel is on the screen while the pointer rests

A window ordered in as the rest ended reached the screen 100 to 150 ms after the main thread was done with it, often whole: the start of its animation never showed. A panel already on the screen, transparent, didn't lag. So the controller asks the presenter to ready a panel as the rest starts, for a folder whose popover could show (`preparePopover(beside:)`), and to give it up when the rest ends without it (`cancelPreparation()`). The readied panel is a child of the browser window at the popover's place for one tab, with alpha 0, letting clicks through and with no content; the popover shows in it. A rest that moves from one folder's row to another's moves the same panel. A closed panel is kept and used again.

- **What the probe sees.** The readied panel is in the accessibility tree for the rest's 400 ms, with no elements in it. `tools/windows` reports it as `transparent`, not `on screen`, so `compare.sh` doesn't take it for the popover.

### D4. When it shows

`Metrics.FolderPopover.delay` is 400 ms. Measured with D1 to D3, the popover's first frame came 316 to 433 ms after the row's hover with a 350 ms rest; Arc's, 416 to 534 ms. *As built,* with 400 ms, it came 417 to 433 ms after over three recordings, about half shown 417 to 483 ms after and whole 133 to 167 ms later, the first of them the first popover after Clair started. The spec gives what can be seen, the first frame about 0.45 seconds after the pointer reaches the row, and keeps "about 0.4 seconds" for the rest.

### D5. When it goes

`Metrics.FolderPopover.grace` is 100 ms, where it was 150. Arc's fade started 83 to 133 ms after the row's hover ended, over three recordings; the 0.15 s of `add-folder-hover-list` came from one. *As built:* Clair's starts 150 to 233 ms after and has gone 200 to 280 ms after, over three recordings, as its easing in shows little in the first frame and the screen lags the main thread by a frame or two; Arc's had gone about 200 ms after. A pointer crossing from the row into the popover passes the row's 8 pt inset and the 5 pt gap, a few milliseconds at a hand's speed; one slower than 130 pt a second loses the popover on the way.

### D6. The surface

A `DynamicFillView` over the material, inside its rounded corners: white at 70% in Light Mode, which over the blue page measures (231, 246, 250) against Arc's (231, 246, 251); the window's background colour at 70% in Dark Mode, which Arc wasn't probed in.

### D7. The padding

A row's highlight is 5 pt from the popover's sides (`rowInset`), and the same from the line under the field and from the bottom edge: `Metrics.FolderPopover.listGap` goes from 5 to 3 pt, and `listBottom`, 2 pt, is added below the list as the scroll view's bottom content inset, so the rows scroll through it. The popover's height is what it was. Arc's gaps are 4 and 2.5 to 4 pt, around taller pills. As first built, the bottom matched the 7 pt above the first pill, which, once a row was highlighted, looked uneven beside the 5 pt at the sides.

### D8. The folder's row stays lit

`BrowserWindowModel.folderPopoverFolder` says whose popover shows, set and cleared by `FolderPopoverPresenter` as it shows and as it starts to go; `isFolderPopoverShown` is now worked out from it. `FolderCell` reads it in `layoutRow()`, from the window's model in its content, so AppKit lays out only that row again when it changes, and lights its pill as hovered while it's its folder. The − button still follows the pointer alone. The list's update doesn't read it, so a popover showing works out no rows.

### D9. The way from the row to the popover

The popover starts 13 pt after the row's pill, as in Arc (`add-folder-hover-list`'s `popover.jpg`: 8 pt from the pill to the sidebar's edge, and 5 pt from there to the popover), so the gap stays as it is. The pointer in it is over neither, and a pointer slower than about 130 pt a second lost the popover on the way. As in Arc, where the popover stays while the pointer is between the two, the room between them keeps it: `Metrics.FolderPopover.between(row:popover:)`, the gap's width, as tall as the row and the popover together so a slanting way across counts. When the grace ends with the pointer there (`FolderPopoverPresenting.isPointerBetweenRowAndPopover`, from `NSEvent.mouseLocation`), the grace starts again, so the popover goes a grace after the pointer has left that room too. Asking at the grace's end, rather than following every move, needs no event monitor.

## Risks / Trade-offs

- **A key pressed in the browser window as the popover grows in goes to the field,** as it did when the popover took the keyboard at once. One pressed between the rest's end and the panel's first frame, a frame at most, does too.
- **The readied panel orders a window in and out each time the pointer rests on a closed folder's row.** Sweeping across many closed folders orders it in once and moves it, as the rest moves.
