// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Shows a download that starts in the window landing on the downloads button: its
/// glyph flies there from the pointer, one `DownloadFlightView` a download, in the
/// window's overlays, and the button dips to catch it. While the sidebar is hidden, a
/// button comes in over the page for the glyph to land on, and leaves again.
///
/// Nothing flies for a download an address started, which nothing at the pointer did:
/// it only lands. Nothing flies or dips with Reduce Motion on, and nothing shows in a
/// window that isn't on the screen, or over a page in full screen.
///
/// It's called for an event, `downloadDidStart`, so it reads the window's
/// state as it's called and keeps none: no model state, no `ModelEffect`.
final class DownloadFlightController {
  private typealias M = Metrics.DownloadFlight

  private weak var overlays: WindowOverlaysView?
  /// What the download lands on, read once as it starts.
  private let landing: () -> DownloadLanding
  /// The downloads button catches the glyph.
  private let catchLanding: () -> Void
  /// A click on the button over the page.
  private let landingClicked: () -> Void

  /// Runs once a download has landed on the downloads button.
  var onLanded: () -> Void = {}
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// Where the pointer is, in screen coordinates.
  var pointer: () -> NSPoint = { NSEvent.mouseLocation }
  /// Whether the window shows: visible, and not in the Dock. A window
  /// that isn't key still flies.
  var windowShows: (NSWindow) -> Bool = { $0.isVisible && !$0.isMiniaturized }
  /// Waits until the glyph lands, and until the flight has ended, for its view to
  /// leave; tests replace it so they don't depend on the clock.
  var wait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  init(
    overlays: WindowOverlaysView, landing: @escaping () -> DownloadLanding, catchLanding: @escaping () -> Void,
    landingClicked: @escaping () -> Void
  ) {
    self.overlays = overlays
    self.landing = landing
    self.catchLanding = catchLanding
    self.landingClicked = landingClicked
  }

  /// A download started, from something in the page or not: its glyph flies from the
  /// pointer, wherever it is; outside the window, it shows once it's in it. Returns
  /// the glyph's view, or nil when nothing flies.
  @discardableResult
  func downloadStarted(fromPage: Bool) -> DownloadFlightView? {
    guard let overlays, let window = overlays.window, windowShows(window) else { return nil }
    let still = reducesMotion()
    let start = fromPage && !still ? window.convertPoint(fromScreen: pointer()) : nil
    switch landing() {
    case .nothing: return nil
    case .button(let point):
      guard let start else {
        if !still { catchLanding() }
        onLanded()
        return nil
      }
      let bottom = overlays.convert(overlays.bounds, to: nil).minY
      let flight = DownloadFlight(start: start, landing: point, end: .below(bottom))
      let wait = wait
      Task { [catchLanding, onLanded] in
        await wait(.seconds(flight.landingTime - M.catchLead))
        catchLanding()
        onLanded()
      }
      return fly(flight, in: overlays)
    case .page:
      let button = overlays.showDownloadLanding(animated: !still)
      button.onClick = { [weak button, landingClicked] in
        button?.leave()
        landingClicked()
      }
      guard let start else {
        button.land(after: still ? 0 : Metrics.DownloadLandingButton.slideDuration, wait: wait)
        return nil
      }
      let flight = DownloadFlight(
        start: start, landing: button.landingPoint, end: .landed(size: Metrics.DownloadLandingButton.landedSize))
      button.land(after: flight.duration, wait: wait)
      return fly(flight, in: overlays)
    }
  }

  private func fly(_ flight: DownloadFlight, in overlays: WindowOverlaysView) -> DownloadFlightView {
    let view = DownloadFlightView()
    overlays.addDownloadFlight(view)
    view.fly(flight)
    let wait = wait
    // Out of the window as the flight ends, should its animations'
    // completion not come, as in a window that isn't drawn.
    Task { [weak view] in
      await wait(.seconds(flight.duration + M.endMargin))
      view?.finish()
    }
    return view
  }
}
