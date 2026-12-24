---
status: accepted
date: 2026-12-09
decision-makers: itsjoshpark
---

# How the browser window is laid out and kept up to date

## Context and Problem Statement

The browser window moved from SwiftUI to AppKit in two changes, `migrate-sidebar-to-appkit` and `migrate-window-to-appkit`, whose bar was "the same pixels as `main`". Two rules held that in place:

* **No Auto Layout constraint in the window.** Each view set its subviews' frames in `layout()`, stated its own size with a pure function, and put frames on whole pixels by hand. One constraint turns Auto Layout on for a whole window, and with it a view whose frame was set twice in one pass looped until AppKit threw.
* **Never rely on AppKit's own observation tracking.** Each view read the model in one `update()` that `ViewObservation` ran again a turn after anything it read changed. AppKit's tracking of what `layout()` reads was on by default only on macOS 27, and on macOS 15 rests on the `NSObservationTrackingEnabled` key.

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

The change `adopt-idiomatic-appkit-window` carried it out in nine phases, one pull request each. [`docs/native-window.md`](../native-window.md) has the rules, the traps and the frames still set by hand; in short:

* **Containers first.** A row or a column is an `NSStackView`, a table of aligned cells an `NSGridView`. A view writes its own constraints, with layout anchors, only for what a container can't say: an overlap, a centre, a ratio. A view's size is its intrinsic content size. What gives way first is said by priority: text truncates before a control shrinks, and a control (`NSLayoutConstraint.Priority.control`) holds above a stack view's edge insets.
* **No frame is set by hand,** but for a view the engine made, a layer or a drawing inside a view's own bounds, and an animation's transform.
* **Views read the model where AppKit tracks it:** `layout()`, `updateConstraints()`, `updateLayer()` and `draw(_:)` for a view, `viewWillLayout()` and `updateViewConstraints()` for a view controller. AppKit runs the method again when a value it read changes. On macOS 27 each of the six is tracked (`ObservationTrackingTests`).
* **Effects stay explicit.** Showing a popover, giving a field the keyboard, starting an animation, collapsing a split view's item or telling the engine something happens in a `ModelEffect`, outside any layout pass.
* **No `NSToolbar`.** A window has one toolbar, in its title bar. Clair's window has no title bar and shows up to three headers at once: one for each pane of a split, and the Peek's. A toolbar also sets the title bar's height, which the engine's frame view uses to place the window controls, and with the toolbar preference off the card reaches the window's top, which an empty toolbar would cover. So the page toolbar, the pane headers and the Peek's toolbar are one view class inside the cards.
* **While both kinds of view shared the window,** a view that still set frames was an island: its container placed it by constraints, and it set its own subviews' frames in `layout()`, once per pass. The last phase converted the last islands; none is left.

### Consequences

* Good, because new window code uses AppKit's containers, controls and controllers, and less of Clair's own: no size functions, no pixel snapping, no observation code per view.
* Good, because text and controls reflow for a longer language or another macOS's metrics, within priorities the code states.
* Good, because the window's structure is AppKit's: an `NSWindowController`, view controllers, split view controllers for the sidebar and the panes.
* Bad, because the window no longer matches `main`'s pixels, nor Arc's to the point; `tests/probe/compare.sh` reports what moved for a person to look at.
* Bad, because Auto Layout can be ambiguous or conflict at some size, which frames never were; the checks below are what keep that out.
* Neutral, because AppKit's tracking on macOS 15 rests on `NSObservationTrackingEnabled`, which `package.sh` sets and `scripts/package/verify-app.sh` checks. No CI job runs macOS 15, so a launch check logs an error when the tracking doesn't work. On macOS 27.2 the tracking is on with no key, and setting the key to false doesn't turn it off, so no test on macOS 27 can show what a view does without it. What the key does on macOS 15 is known only from Apple's WWDC26 session 272.

### Confirmation

* `expectSoundLayout(of:sizes:)` in the unit tests fails on an ambiguous view, and on a constraint conflict AppKit logs during the pass; each converted view calls it at its smallest and largest sizes.
* With `CLAIR_LAYOUT_CHECK` set, `ClairUI`'s `LayoutCheck` logs an error naming each ambiguous view it finds in a browser window. `tests/runtime/run.sh` and `tests/probe/launch-clair.sh` set it, and `run.sh` fails the suite when Clair's log has such an error or AppKit's "Unable to simultaneously satisfy constraints".
* `tests/probe/resize-walk.sh` resizes the window from 500 × 300 to the screen's size and back in each of its states, and fails on a layout fault or an element past the window's edge.
* At launch, `ObservationCheck` logs an error with the macOS version when AppKit doesn't lay out a view again after a value its `layout()` read changes.
* For each converted view, a unit test changes what it shows in the model and finds it shown after a layout pass, with nothing telling the view.

## Pros and Cons of the Options

### Auto Layout through containers, and AppKit's observation tracking

* Good, because it is AppKit's own way, documented and known.
* Good, because it deletes code: frame arithmetic, size functions, `ViewObservation`.
* Bad, because a view that reads the model in `layout()` lays out for every value it reads, so views must read narrowly.
* Neutral, because macOS 15's tracking depends on a key in the app's Info.plist.

### Keep frames and `ViewObservation`

* Good, because it works, everywhere, and matches `main`'s pixels.
* Bad, because every new view repeats the frame arithmetic and its own size function.
* Bad, because a longer language or another metric clips instead of reflowing.
* Bad, because the window, the sidebar pane and the page split stay hand-built.

### Auto Layout, with `ViewObservation` kept for every view

* Good, because it doesn't depend on AppKit's tracking on macOS 15.
* Bad, because each view keeps observation code of its own, which the owner wants gone.
* Bad, because a second path for macOS 15 only is one no CI job runs.

### SwiftUI for the window again

* Good, because SwiftUI lays out and follows the model by itself.
* Bad, because the two migrations left SwiftUI for reasons that still hold. Each SwiftUI view hosted in the AppKit window needed glue: wrappers to show AppKit controls, empty gestures to stop a click from firing twice, a loop that asked for the keyboard 20 times over half a second because the engine gives the page the keyboard after a tab change, a key monitor for one Delete key, and hosting views told to lay out again whenever SwiftUI changed size.
* Bad, because it still misbehaved: a hosting view rebuilt on an update lost a press in progress; Return and Esc acted on the command bar while an input method was composing; a hosting view wider than what it drew left a strip over a Peek's page where a click reached nothing; and a popover handed from one SwiftUI presenter to another raced with the focus changing.
* Neutral, because dialogs, the import flow, onboarding, Settings and About stay SwiftUI: each has a window of its own, and Settings' grouped form drawn by hand would drift from the system's look.
