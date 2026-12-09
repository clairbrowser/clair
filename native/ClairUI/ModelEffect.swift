// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation

/// Runs an effect of the model that isn't drawing or layout, and runs it
/// again a turn after any value it read changes, once per turn however many
/// changed, until it's stopped or released (adopt-idiomatic-appkit-window
/// D9): showing a popover, giving a field the keyboard, starting an
/// animation, collapsing a split view's item, telling the engine. Those
/// mustn't happen inside a layout pass, so they don't belong in the methods
/// AppKit tracks for a view (`layout()`, `updateConstraints()`,
/// `updateLayer()`, `draw(_:)`), and a view reads the model there instead.
///
/// The effect runs once as the `ModelEffect` is made. Keep it, and capture
/// its owner weakly in the effect, as with any closure the owner keeps.
@MainActor
final class ModelEffect {
  private let effect: () -> Void
  /// Which tracking is current: a change an earlier one reports, from before
  /// a `stop()` and a `start()`, is ignored.
  private var generation = 0
  private(set) var isRunning = false

  /// Starts the effect at once, unless `starts` is false.
  init(starts: Bool = true, _ effect: @escaping () -> Void) {
    self.effect = effect
    if starts { start() }
  }

  /// Runs the effect now, and again after each change of what it read.
  func start() {
    generation += 1
    isRunning = true
    track()
  }

  /// Stops following the model. A change already reported runs nothing.
  func stop() {
    generation += 1
    isRunning = false
  }

  private func track() {
    let generation = generation
    withObservationTracking {
      effect()
    } onChange: { [weak self] in
      // Before the value changes, so the effect waits for a later turn. The
      // common modes keep it running during a drag or an open menu.
      RunLoop.main.perform(inModes: [.common]) {
        MainActor.assumeIsolated {
          guard let self, self.isRunning, self.generation == generation else { return }
          self.track()
        }
      }
    }
  }
}
