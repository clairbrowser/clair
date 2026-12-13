// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Flies a download's glyph from the pointer to the downloads button as a
/// download starts in the window (add-download-animation D3, D6 to D8): one
/// `DownloadFlightView` a download, in the window's overlays, and the
/// button's catch timed to the landing when the glyph lands on it. Nothing
/// flies with Reduce Motion on, or while the window isn't on screen.
///
/// It's called for an event, `downloadDidStart`, so it reads the window's
/// state as it's called and keeps none: no model state, no `ModelEffect`.
final class DownloadFlightController {
  private typealias M = Metrics.DownloadFlight

  private weak var overlays: WindowOverlaysView?
  /// Where the glyph lands, read once as it starts (D6).
  private let landing: () -> DownloadFlightLanding?
  /// The downloads button catches the glyph (D8).
  private let catchLanding: () -> Void

  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// Where the pointer is, in screen coordinates.
  var pointer: () -> NSPoint = { NSEvent.mouseLocation }
  /// Whether the window shows: visible, and not in the Dock (D7). A window
  /// that isn't key still flies.
  var windowShows: (NSWindow) -> Bool = { $0.isVisible && !$0.isMiniaturized }
  /// Waits until the glyph lands, for the catch, and until the flight has
  /// ended, for its view to leave; tests replace it so they don't depend on
  /// the clock.
  var wait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  init(
    overlays: WindowOverlaysView, landing: @escaping () -> DownloadFlightLanding?,
    catchLanding: @escaping () -> Void
  ) {
    self.overlays = overlays
    self.landing = landing
    self.catchLanding = catchLanding
  }

  /// Flies a glyph from just above the pointer, wherever it is: outside the
  /// window, the glyph shows once it's in it. Returns the glyph's view, or
  /// nil when nothing flies.
  @discardableResult
  func fly() -> DownloadFlightView? {
    guard let overlays, let window = overlays.window, windowShows(window), !reducesMotion(),
      let landing = landing()
    else { return nil }
    let flight = DownloadFlight(pointer: window.convertPoint(fromScreen: pointer()), end: landing.point)
    let view = DownloadFlightView()
    overlays.addDownloadFlight(view)
    view.fly(flight)
    let wait = wait
    // Out of the window as the flight ends, should its animations'
    // completion not come, as in a window that isn't drawn.
    Task { [weak view] in
      await wait(.seconds(M.duration + M.endMargin))
      view?.finish()
    }
    if landing.isOnButton {
      // As the glyph fades into the button, so the glyph is moving as it
      // goes.
      Task { [catchLanding] in
        await wait(.seconds(max(0, M.duration - M.catchLead)))
        catchLanding()
      }
    }
    return view
  }
}
