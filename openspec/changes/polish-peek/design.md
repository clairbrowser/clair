## Context

`ClairPeeks` keeps a window's Peeks, each a tab after its parent in the strip. Closing one makes the parent active and closes the Peek's tab, and the engine's view of its page goes with the tab. `PageCardView` animates what the window shows as it changes.

## Goals / Non-Goals

- **Goals:** the changes in the proposal.
- **Non-goals:** the colour of the Peek's toolbar, and the buttons' shadow at rest, which stay as they are.

## Decisions

### The engine pictures the page before it closes a Peek

A page is drawn by another process, so `ClairUI` can't draw its view into a picture. `ClairPeeks::Close` copies the page from its surface (`ClairBrowserWindow::CopyPage`, as for the tab switcher's previews), then closes the Peek. It waits at most 80 ms and closes without a picture after that. It hands the picture over in `-peekWillClose:picture:` while the Peek still shows, so `ClairUI` can add the toolbar as it is then. Every close the user makes goes through there: the button, a click outside, Esc, Cmd+W, and a click in a split's other pane, which now waits for the close before it moves the focus.

Rejected: keeping the live view in the shrinking card. The view is destroyed with its tab, within the animation.

### Half a second from the press, and nothing else, decides that a page kept an Esc

A timer starts as the page gets the Esc and stops when the page hands it back. This replaces watching the page's answers to its input events, which saw only the main frame's and said nothing of a page too busy to answer. A focused text field still keeps an Esc it doesn't use. A held Esc repeats: the repeats count as the first press.

### Option+click in a Peek is Option+click in its parent

The Peek closes, and the link takes the path it would from the parent's page: a new split, one with a copy of a pinned tab's or favorite's page, or the other pane when the parent is in a split already. The link opens once the parent is active and before the Peek's tab goes, while the page the link came from still exists.

### A new foreground tab after a click is the sign of `target="_blank"`

Both kinds of link create their page first and reach `AddNewContents` as a new foreground tab. A click with other keys held arrives another way, or as something else, so it keeps its meaning. A pop-up window with features stays a window, since a page that asks for one, as to sign in, sizes it. An `about:blank` that the page's script fills in stays a tab.

### One shape for the button and the pill

The disc widens into the pill, so the glyph stays where it is and "Confirm" slides out under the shape's edge. Where the pill grows over the Peek, the shape's leading edge moves and takes the glyph along.

## Risks / Trade-offs

- A close waits for the copy, a frame or two, and up to 80 ms.
- A page that closes a dialog of its own on Esc doesn't get a second Esc within half a second: the Peek closes instead.
