// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation

/// Keeps an AppKit view in step with the observable objects it shows
/// (migrate-sidebar-to-appkit D16). `update` reads them and writes the view;
/// it runs again after any value it read changes, once per turn of the run
/// loop however many changed, for as long as the view is in a window.
///
/// The view calls `viewDidMoveToWindow()` from its own.
@MainActor
final class ViewObservation {
  private weak var view: NSView?
  private let update: () -> Void
  /// Which tracking is current: a change that an earlier one reports, from
  /// before the view left a window and came back, is ignored.
  private var generation = 0

  init(_ view: NSView, update: @escaping () -> Void) {
    self.view = view
    self.update = update
  }

  /// Starts with the view's window, updating at once, and stops without one.
  func viewDidMoveToWindow() {
    generation += 1
    guard view?.window != nil else { return }
    track()
  }

  private func track() {
    let generation = generation
    withObservationTracking {
      update()
    } onChange: { [weak self] in
      // Before the value changes, so the update waits for a later turn. The
      // common modes keep views updating during a drag or an open menu.
      RunLoop.main.perform(inModes: [.common]) {
        MainActor.assumeIsolated {
          guard let self, self.generation == generation, self.view?.window != nil else { return }
          self.track()
        }
      }
    }
  }
}
