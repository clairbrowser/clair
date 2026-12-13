---
status: accepted
date: 2026-12-09
decision-makers: itsjoshpark
---

# How the browser window is laid out and kept up to date

## Context and Problem Statement

The browser window moved from SwiftUI to AppKit in two changes, `migrate-sidebar-to-appkit` and `migrate-window-to-appkit`, whose bar was "the same pixels as `main`". Two rules held that in place:

* **No Auto Layout constraint in the window** (`migrate-window-to-appkit` D5). Each view set its subviews' frames in `layout()`, stated its own size with a pure function, and put frames on whole pixels by hand. One constraint turns Auto Layout on for a whole window, and with it a view whose frame was set twice in one pass looped until AppKit threw (`migrate-sidebar-to-appkit` D18).
* **Never rely on AppKit's own observation tracking** (`migrate-window-to-appkit` D4). Each view read the model in one `update()` that `ViewObservation` ran again a turn after anything it read changed. AppKit's tracking of what `layout()` reads was on by default only on macOS 27, and on macOS 15 rests on the `NSObservationTrackingEnabled` key, which nothing tested.

Both were right for a migration that had to reproduce SwiftUI's pixels. That migration is done. The rules now cost more than they protect: every new view repeats the frame arithmetic (about 340 frame assignments and 77 pixel-snapping calls across 41 views), a longer translation or a different system metric clips instead of reflowing, and the window, the sidebar pane and the page split are hand-built where AppKit has controllers for them.

How should the browser window be laid out, and how should its views follow the model, from now on?

## Decision Drivers

* New window code should be idiomatic AppKit, which a person who knows AppKit can read without learning Clair's own layout system.
* What the window does stays as the specs say; where things sit may move by a few points.
* A longer language, or the system's metrics on another macOS, reflows the window rather than clipping it.
* Layout faults and stale views are caught by machine, not by a person looking.
* The window keeps one code path from macOS 15.6 up.
* The move happens in reviewable steps, each leaving `main` shippable.

## Considered Options

* Auto Layout through containers, and AppKit's observation tracking
* Keep frames and `ViewObservation`
* Auto Layout, with `ViewObservation` kept for every view
* SwiftUI for the window again

## Decision Outcome

Chosen option: "Auto Layout through containers, and AppKit's observation tracking", because it is how AppKit means a window to be built, it removes Clair's own layout and observation code rather than adding to it, and the checks below make its two risks visible.

The change `adopt-idiomatic-appkit-window` carried it out in nine phases, one pull request each. Its `design.md` has the rules in full, and `docs/native-window.md` the traps and the frames still set by hand; in short:

* **Containers first.** A row or a column is an `NSStackView`, a table of aligned cells an `NSGridView`. A view writes its own constraints, with layout anchors, only for what a container can't say: an overlap, a centre, a ratio. A view's size is its intrinsic content size. What gives way first is said by priority: text truncates before a control shrinks, and a control (`NSLayoutConstraint.Priority.control`) holds above a stack view's edge insets.
* **No frame is set by hand,** but for a view the engine made, a layer or a drawing inside a view's own bounds, and an animation's transform.
* **Views read the model where AppKit tracks it:** `layout()`, `updateConstraints()`, `updateLayer()` and `draw(_:)` for a view, `viewWillLayout()` and `updateViewConstraints()` for a view controller. AppKit runs the method again when a value it read changes. On macOS 27 each of the six is tracked (`ObservationTrackingTests`).
* **Effects stay explicit.** Showing a popover, giving a field the keyboard, starting an animation, collapsing a split view's item or telling the engine something happens in a `ModelEffect`, outside any layout pass.
* **While both kinds of view shared the window,** a view that still set frames was an island: its container placed it by constraints, and it set its own subviews' frames in `layout()`, once per pass. The last phase converted the last islands; none is left.

### Consequences

* Good, because new window code uses AppKit's containers, controls and controllers, and less of Clair's own: no size functions, no pixel snapping, no observation code per view.
* Good, because text and controls reflow for a longer language or another macOS's metrics, within priorities the code states.
* Good, because the window's structure is AppKit's: an `NSWindowController`, view controllers, split view controllers for the sidebar and the panes.
* Bad, because the window no longer matches `main`'s pixels, nor Arc's to the point; `tests/probe/compare.sh` reports what moved for a person to look at.
* Bad, because Auto Layout can be ambiguous or conflict at some size, which frames never were; the checks below are what keep that out.
* Neutral, because AppKit's tracking on macOS 15 rests on `NSObservationTrackingEnabled`, which `package.sh` sets and `scripts/package/verify-app.sh` checks. Nobody here had seen it work on macOS 15 when this was decided; once the window was finished the owner ran Clair there (the change's task 9.8, December 2026) and it works well. No CI job runs macOS 15, so the launch check stays to log a later break.

### Confirmation

* `expectSoundLayout(of:sizes:)` in the unit tests fails on an ambiguous view, and on a constraint conflict AppKit logs during the pass; each converted view calls it at its smallest and largest sizes.
* With `CLAIR_LAYOUT_CHECK` set, `ClairUI`'s `LayoutCheck` logs an error naming each ambiguous view it finds in a browser window. `tests/runtime/run.sh` and `tests/probe/launch-clair.sh` set it, and `run.sh` fails the suite when Clair's log has such an error or AppKit's "Unable to simultaneously satisfy constraints".
* `tests/probe/resize-walk.sh` resizes the window from 500 × 300 to the screen's size and back in each of its states, and fails on a layout fault or an element past the window's edge.
* At launch, `ObservationCheck` logs an error with the macOS version when AppKit doesn't lay out a view again after a value its `layout()` read changes.
* The owner ran Clair on macOS 15 once the window was finished (the change's task 9.8, December 2026): it works well there.
* For each converted view, a unit test changes what it shows in the model and finds it shown after a layout pass, with nothing telling the view.

## Pros and Cons of the Options

### Auto Layout through containers, and AppKit's observation tracking

* Good, because it is AppKit's own way, documented and known.
* Good, because it deletes code: frame arithmetic, size functions, `ViewObservation`.
* Bad, because a view that reads the model in `layout()` lays out for every value it reads, so views must read narrowly.
* Bad, because macOS 15's tracking was unproven here when this was decided; the owner has since run Clair on macOS 15, where it works well.

### Keep frames and `ViewObservation`

* Good, because it works, everywhere, and matches `main`'s pixels.
* Bad, because every new view repeats the frame arithmetic and its own size function.
* Bad, because a longer language or another metric clips instead of reflowing.
* Bad, because the window, the sidebar pane and the page split stay hand-built.

### Auto Layout, with `ViewObservation` kept for every view

* Good, because it doesn't depend on AppKit's tracking on macOS 15.
* Bad, because each view keeps observation code of its own, which the owner wants gone.
* Bad, because a second path for macOS 15 only couldn't be tested where it runs.

### SwiftUI for the window again

* Good, because SwiftUI lays out and follows the model by itself.
* Bad, because the two migrations left SwiftUI for reasons that still hold: their `design.md`s list the behaviors it couldn't give the window.
