// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

extension Metrics {
  /// The glyph that flies from the pointer to the downloads button as a download
  /// starts, thrown up and falling back under gravity, and the button that comes in
  /// over the page to catch it while the sidebar, with its own, is hidden.
  enum DownloadFlight {
    /// How fast the glyph falls, in points per second squared, which sets how long
    /// it flies: the further it falls, the longer.
    static let gravity: CGFloat = 2630
    /// How far the top of the path is above the higher of its two ends.
    static let rise: CGFloat = 90
    /// The glyph's size as it starts, at the top of the path, and as it reaches the
    /// downloads button, past which it goes on shrinking to the smallest.
    static let startSize: CGFloat = 32
    static let topSize: CGFloat = 48
    static let landingSize: CGFloat = 10
    static let smallestSize: CGFloat = 4
    /// How far the glyph's arrow leans as it starts, in degrees anticlockwise, and
    /// by which part of the way to the landing it's upright.
    static let turn: CGFloat = 45
    static let turnShare: CGFloat = 0.5
    /// The glow around the glyph: its blur, and the room the view leaves for
    /// it on each side.
    static let glowBlur: CGFloat = 14
    static let glowOpacity: CGFloat = 0.4
    static let glowMargin: CGFloat = 18
    /// How long after the flight's end its view leaves the window, should
    /// its animations' completion not come first.
    static let endMargin: TimeInterval = 0.1
    /// How many steps the path's keyframes take in a second.
    static let stepsPerSecond: CGFloat = 60
    /// The downloads button's catch: how far its glyph dips, how fast, how
    /// long before the glyph reaches it it starts, and the spring that brings it
    /// back.
    static let catchDip: CGFloat = 3
    static let catchDown: TimeInterval = 0.08
    static let catchLead: TimeInterval = 0.05
    static let catchResponse: TimeInterval = 0.3
    static let catchBounce: CGFloat = 0.3
  }

  /// The button over the page that a download lands on while the sidebar is
  /// hidden.
  enum DownloadLandingButton {
    static let size: CGFloat = 46
    static let cornerRadius: CGFloat = 11
    static let glyphSize: CGFloat = 26
    /// Its room from the page's side and bottom.
    static let inset: CGFloat = 20
    /// The room it's drawn in past its own, for its shadow and what lands on it.
    static let margin: CGFloat = 16
    static let shadow: (opacity: Float, radius: CGFloat) = (0.25, 6)
    /// The glyph once it has landed, and its centre, in from the button's
    /// top-trailing corner.
    static let landedSize: CGFloat = 21
    static let landedInset = CGSize(width: 5, height: 4)
    static let slideDuration: TimeInterval = 0.25
    /// How long it stays after the glyph has landed, and how much longer each time
    /// the pointer is found on it then.
    static let stay: TimeInterval = 2
    static let stayUnderPointer: TimeInterval = 0.5
  }
}

/// The flight of a download's glyph: pure functions of where it starts, where it
/// lands and the time, in window coordinates (origin at the bottom left, y up), so
/// the path is tested without a window.
struct DownloadFlight: Equatable {
  typealias M = Metrics.DownloadFlight

  /// Where the glyph's flight ends.
  enum End: Equatable {
    /// It falls on through the landing, and out below this.
    case below(CGFloat)
    /// It stops on the landing, at this size.
    case landed(size: CGFloat)
  }

  /// Where the glyph's centre starts, and where it lands.
  let start: CGPoint
  let landing: CGPoint
  let end: End

  /// The top of the path: `rise` above the higher of its ends.
  var top: CGFloat { max(start.y, landing.y) + M.rise }
  /// When the glyph is at the top, in seconds from its start.
  var topTime: CGFloat { Self.fall(from: top, to: start.y) }
  /// When it reaches the landing.
  var landingTime: CGFloat { topTime + Self.fall(from: top, to: landing.y) }

  /// How long it flies: until all of it is out of the window, or it has landed.
  var duration: CGFloat {
    switch end {
    case .landed: landingTime
    case .below(let bottom): max(landingTime, topTime + Self.fall(from: top, to: bottom - M.landingSize / 2))
    }
  }

  private var landingSize: CGFloat {
    switch end {
    case .landed(let size): size
    case .below: M.landingSize
    }
  }

  /// How long something let go of at `top` takes to fall to `y`.
  private static func fall(from top: CGFloat, to y: CGFloat) -> CGFloat {
    (2 * max(0, top - y) / M.gravity).squareRoot()
  }

  /// Where the glyph's centre is: across at a steady speed, and up and down as
  /// what's thrown.
  func position(at time: CGFloat) -> CGPoint {
    let fallen = time - topTime
    return CGPoint(
      x: start.x + (landing.x - start.x) * time / landingTime, y: top - M.gravity * fallen * fallen / 2)
  }

  /// The glyph's size across: from `startSize` up to `topSize` at the top of the
  /// path, then down to its size at the landing, and on below it.
  func size(at time: CGFloat) -> CGFloat {
    if time < topTime { return M.startSize + (M.topSize - M.startSize) * time / topTime }
    let fallen = (time - topTime) / (landingTime - topTime)
    return max(M.smallestSize, M.topSize - (M.topSize - landingSize) * fallen)
  }

  /// How opaque the glyph is: it comes in over the whole climb.
  func opacity(at time: CGFloat) -> CGFloat {
    min(1, max(0, time / topTime))
  }

  /// How far the arrow leans, in degrees, positive anticlockwise as window
  /// coordinates turn: down to the right as it starts, whichever way it flies, and
  /// upright halfway to the landing, eased at both ends.
  func turn(at time: CGFloat) -> CGFloat {
    let turned = min(1, max(0, time / (landingTime * M.turnShare)))
    return M.turn * (1 - turned * turned * (3 - 2 * turned))
  }
}

/// What a download that starts in the window lands on.
enum DownloadLanding: Equatable {
  /// The downloads button, at its centre in window coordinates: the sidebar is
  /// shown in place, or revealed.
  case button(CGPoint)
  /// A button that comes in over the page: the sidebar is hidden.
  case page
  /// Nothing: a page in full screen keeps the whole screen.
  case nothing

  static func resolve(buttonFrame: CGRect?, sidebarShows: Bool, pageFullscreen: Bool) -> DownloadLanding {
    if pageFullscreen { return .nothing }
    guard sidebarShows, let buttonFrame else { return .page }
    return .button(CGPoint(x: buttonFrame.midX, y: buttonFrame.midY))
  }
}
