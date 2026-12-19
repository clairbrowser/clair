# Design

## Context

See `proposal.md` for the motivation, and `arc-reference/README.md` for what Arc does frame by frame.

- **The slide today.** `TabListChange.between` names a folder's opening or closing `.slide(opening:)`, and `TabListTable.Coordinator.apply` hands it to the table: `removeRows(at:withAnimation: .slideUp)` and `insertRows(at:withAnimation: .slideDown)` in an animation group of 0.2 s (opening) or 0.22 s (closing), ease-out. The table moves the rows that stay, but shows the rows that come at once where they end, and drops the rows that go at once. The pinned section's collapse takes the same path.
- **The fade already works another way.** For a tab that opens, `apply` inserts the row at once and `fadeIn` adds explicit layer animations to the row views once they're laid out: an opacity fade on the new row and a `transform.translation.y` on each row below, by the height of the new rows above it.
- **The icon today.** `FolderIconView` draws one of three states in `draw(_:)` from fixed paths, in `NSColor.labelColor`, and redraws when `state` changes. `FolderCell.show(_:isSameRow:)` sets the state; `isSameRow` says whether the cell still shows the row it showed before.
- **Constraints** (`docs/native-window.md`, "Animation"): AppKit owns a view-backed layer's `position` and `transform`, so a row moves by an explicit animation; a standalone sublayer animates any change by itself, so it's changed inside `CATransaction.setDisableActions(true)`; and something ends by a timer, not an animation's completion.

## Goals / Non-Goals

**Goals:**
- One slide for a folder and for the pinned section, that matches the spec in a list that fits and one that scrolls.
- The rows that stay keep their views, as now, so a row under the pointer, a press or a rename isn't rebuilt.
- The icon's closed and open shapes keep their size and place in the row, so the folder's name stays lined up with the tabs' titles.

**Non-Goals:**
- Continuing a slide from where it stands when the folder is clicked again before it ends (D5).
- Any change to `.fade` or `.atOnce`.

## Approaches

1. **Clair's own layer animations over rows changed at once** (chosen). The table inserts and removes at once, as it does for `.fade(opening: true)`; every row that moves gets an explicit translation, and a row that comes or goes is clipped at the lower edge of the row it comes from under. It builds on `fadeIn`, which is already there and already matches Arc for the rows below.
2. **Keep the table's `.slideUp` and `.slideDown` and tune them.** The table's effects are what show the rows in place today; they have no option that moves a new row from under another or clips it. Not possible.
3. **Animate row heights from nothing to full.** Each row would grow in place, so the folder would open like an accordion, the first tab showing first, where Arc's block comes out last tab first. It would also lay the list out on every frame.

## Decisions

### D1. The slide is worked out apart from the table

`TabListChange` gains a pure function that turns a `.slide` change and the rows' heights into a plan: for each row of the new list (opening) or the old one (closing), how far it's displaced at the far end of the slide, and, for a row that comes or goes, the row whose lower edge hides it.

- **Runs.** The rows that come (or go) form runs of neighbours. A run moves as one with the first staying row after it: each is displaced by the height of all coming rows above that staying row. So a folder's tabs are a rigid block, and "Mail" below starts right under the folder's row.
- **The edge.** A run is hidden above the lower edge of the staying row before it, where that row is at each moment. For a folder's first run that row is the folder's; for the pinned section's first rows there's none, and the edge is the list's top.
- **A row that stays in the middle** (a closed folder's listed tab, the active row of a collapsed pinned section) splits the rows around it into two runs, the second coming from under it.

It's pure so that unit tests cover the cases without a window: one block, a folder in a folder, a listed tab first, last and in the middle, the pinned section with an active row, and an empty change.

**Alternative: work it out in the coordinator from the row views.** It would need a window to test, and `fadeIn`'s sum over index sets is already the simple case of the same sum.

### D2. Opening: the real rows, masked

`apply` inserts the rows at once, and after the layout pass (where `fadeIn` runs now) the coordinator adds to each visible row view an explicit `transform.translation.y` animation from the plan's displacement to nothing, over `openingDuration`. A row that comes also gets a mask layer the size of the row, with a `position.y` animation from the difference between its own displacement and its edge row's, to nothing; both animations share one duration and timing, so the mask's edge stays on the edge row's lower edge throughout. A timer of the slide's length removes the masks and updates the hovers.

**Alternative: snapshots of the new rows over hidden real ones.** It would hide rows that then have to be shown again by a timer, and a missed one would leave a blank row. Kept as the fallback if a mask on a table's row view misbehaves (Risks).

### D3. Closing: pictures of the rows that go

The rows that go have no views once the table has removed them, and putting the removal off until the slide ends would leave the table's rows behind the coordinator's `ids` and `heights` for 0.22 s, with every index in between wrong. So before the removal, each visible row that goes is drawn into a bitmap (`cacheDisplay(in:to:)`), with its title as it shows. The rows are removed at once; the pictures go in one overlay layer in the table, under the row views' level of the insertion line, each run in a masked layer, and slide up by the plan's displacement while the staying rows slide from where they were. The same timer removes the overlay.

A row that goes while scrolled out of sight has no view and gets no picture.

### D4. The icon is two shape layers

`FolderIconView` becomes layer-drawn: a back, a front and the three dots, each a `CAShapeLayer`, the back and the front closed shapes that are filled and stroked, the front over the back.

- **Colours.** Measured in the author's recordings (`arc-reference/README.md`), with T the tint: in Light Mode the outline is T, the back's fill T at about 60% over white and the front's T at about 10% over white; in Dark Mode the outline and the front's fill swap, a pale outline over a front of T. The dots take the outline's colour, checked against Arc's closed folder with "•••" in task 2.1. T is `NSColor.controlAccentColor`, as `ClairDialog` tints where Arc uses the Space's colour. `updateLayer()` resolves them for the view's appearance, and the view marks itself for display on `NSColor.systemColorsDidChangeNotification`, so a new accent colour shows without a relaunch.

- **Shapes.** The closed and open drawings are Arc's, measured in the author's frames (`arc-reference/README.md`; the author, 2026-12-19: the two states should look like Arc's too), in place of `add-tab-folders`'s hand-tuned outline: closed, about 18.6 by 18.8 pt with its outline, with corners of 2 to 2.25 pt; open, the back leaning a little towards the leading edge with its tab lower, and a shorter front leaning out about 2.75 pt past the view's 20 pt box, which doesn't clip. Each shape is built from its corners (`shape(_:)`), a line and one curve a corner, so a state's path has the same elements whatever its corners are. The author looked at a first fit beside Arc's and asked for rounder corners and a wider closed icon, then accepted "reasonably close" (2026-12-19).
- **Paths that tween.** A shape layer tweens between two paths only when they have the same elements in the same order. The closed drawing was one outline and a line; it's drawn instead as a back and an upright front, each with the elements of its open counterpart. A unit test checks that both pairs match element for element.
- **Animating.** `state` changes through `setState(_:animated:)`. Animated, the layers take their new paths with actions off and get explicit `path` animations, and the dots an `opacity` one, over the rows' duration for that direction with ease-out. `FolderCell` passes `animated` only when `isSameRow` is true, the folder's open state changed, the view is in a window and Reduce Motion is off. A change between closed and closed with "•••" isn't animated.
- **Length and curve.** In Arc the icon takes about as long as the rows (`arc-reference/README.md`), so it uses `TabListChange.openingDuration` and `closingDuration` rather than a constant of its own.

**Alternative: redraw `draw(_:)` on a timer with a progress value.** It works for any pair of paths, but redraws the view sixty times a second on the main thread where a path animation runs in the render server.

**Alternative for the tint: the sidebar's text colour, filled.** It needs no colour of the user's, but Arc's icon reads as coloured, which is what the author asked to match.

### D5. A click during a slide starts the next from its end

A change that arrives while a slide runs removes its animations, masks and overlay, and the new one starts from the list at rest. The icon does the same. A slide is 0.2 s, and the table works the same way today.

### D6. Length and curve stay

`openingDuration` (0.2 s), `closingDuration` (0.22 s) and ease-out stay, whatever the number of rows: the plan's distances grow with the rows and the time doesn't, so a long folder's rows move faster, as in Arc. A row that starts or ends out of the list's sight gets its animation like any other, when it has a view. Task 3.1 tracks a row in a recording of Clair beside the author's of Arc, and tunes the constants and the timing function only if they differ by more than a frame.

## As built

- **The slide's timer** is a `Timer` in the run loop's common modes, not a block on the main queue: the queue doesn't run while a unit test spins the run loop, and a timer also fires while a menu tracks the mouse.
- **The mask held.** A mask on the table's row view lasts the slide in the probe's recordings, in Light and Dark Mode, so opening uses the real rows (D2) and the fallback wasn't needed.
- **The shapes need no flip.** `FolderIconView` is flipped, and its sublayers count down from the top with it.
- **A change that both adds and removes rows in a slide** slides the rows that come; the rows that go with them just go. No toggle makes one today.
- **Timing (D6).** Tracked against Arc in the recordings, Clair's rows are within a frame of Arc's at each frame after the first (about 40%, 50%, 60%, 70%, 80%, then easing out), so the lengths and ease-out stay.
- **What was recorded (task 3.1),** in Light and Dark Mode for "Docs" and in Dark Mode for the rest: "Docs" opening and closing; "Docs" closing around a tab it goes on listing, which slides nothing while the other tab goes under it; seven folders in a folder with a tab, nine rows, opening and closing in the same time as two, in a list long enough to scroll; and the pinned section collapsing around the active tab and expanding. Not recorded: a folder closing as the last rows of a list scrolled to its end, since folders are above the Today tabs and the probe's states have none without them. The document still shortens at once there, as it did before this change.
- **What ends a slide (D5)** is a change to the rows themselves: one that comes, goes, moves or changes height. An update that only changes what the rows show, such as a title or the row under the pointer, leaves the slide running. A folder's icon in a cell reused for another row stops its animation even when both folders are in the same state.
- **Reduce Motion** is the coordinator's `reducesMotion`, which tests set, as other views have.

## Risks / Trade-offs

- [A mask on an `NSTableRowView`'s layer may be reset by AppKit during the slide, or leave the row's layer changed] → the mask is added after the layout pass and removed by the timer; the probe recording in 3.1 shows whether it holds. If it doesn't, opening uses D3's pictures over the real rows, hidden by `alphaValue` until the timer.
- [A picture shows the row as it was: a favicon that changes or a spinner doesn't move for 0.22 s] → accepted; the row is on its way out.
- [Closing a folder near the end of a list that scrolls shortens the document at once, so the clip view may scroll while the rows slide] → the table does this today; 3.1 records a list that scrolls, opening and closing at its end, and the spec's "also while the list scrolls" is checked there.
- [The layout log] → no constraint changes; the suites that touch the cell keep `.readsTheLayoutLogAfterEachTest`.
- [A hover that changes mid-slide] → `updateHovers()` runs when the timer ends, as it does now on the animation's completion.
