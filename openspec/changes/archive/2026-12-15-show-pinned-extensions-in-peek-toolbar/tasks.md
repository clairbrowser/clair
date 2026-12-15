# Tasks

## 1. The controls in the Peek's toolbar

- [x] 1.1 Show the pinned extensions and the site-controls button in the Peek's header (design D1). Verify with `PageHeaderContentTests` (the Peek has both, and still no toggle, indicators or split button) and with `PageHeaderTests`: the controls' order and margins, an extension pinned while the Peek shows, the order controls leave in a narrowing Peek, and `eachPlaceLaysOutSoundly`.
- [x] 1.2 Update the comments that list the Peek's controls and, in `docs/native-window.md`, "Above the page". Verify by searching for the old list.

## 2. What they open

- [x] 2.1 Anchor bubbles to the Peek's toolbar and place extension popups by the Peek's corner while it shows (D2). Verify with `PageHeaderTests`: the resolver's controls and card with a Peek over a page, over a split and after it closes, and the focused pane's card in a split.
- [x] 2.2 Open the Site Control Center from the Peek's button, and close it with the Peek (D3). Verify with `PageHeaderTests`: one click opens it below the Peek's button alone, and closing, expanding or leaving the Peek clears it.

## 3. Checks

- [x] 3.1 Extend the runtime suite's `PeekTests` toolbar test to find the site-controls button inside `clair.peekToolbar`. Verify that the runtime tests build; the suite runs in the merge queue.
- [x] 3.2 Add a `page-toolbar-peek-extensions` state to `tests/probe/compare.sh`. Verify with `tests/probe/resize-walk.sh` and `tests/probe/compare.sh` on it and `page-toolbar-peek`, in Light and Dark Mode, and put the pixel report in the pull request.
- [x] 3.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
