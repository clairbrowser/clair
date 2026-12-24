// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

extension Metrics {
  /// The glyph that flies from the pointer to the downloads button as a
  /// download starts, as Arc tosses its own (add-download-animation D4, D5
  /// and D8; docs/reference/arc-downloads-and-updates.md), at Clair's length.
  enum DownloadFlight {
    /// The flight's length, from the pointer to the landing.
    static let duration: TimeInterval = 0.8
    /// How far the top of the path is above the higher of its two ends.
    static let rise: CGFloat = 120
    /// The glyph's size as it starts, at the top of the path, and as it
    /// lands: the downloads button's own glyph.
    static let startSize: CGFloat = 30
    static let topSize: CGFloat = 47
    static let landingSize: CGFloat = Footer.glyphSize
    /// How long the glyph takes to come in at the start and to go out over
    /// the button.
    static let fadeIn: TimeInterval = 0.07
    static let fadeOut: TimeInterval = 0.05
    /// The glyph's width over its height as it starts, and how far its arrow
    /// leans towards the landing, in degrees: both gone by the top.
    static let squeeze: CGFloat = 0.75
    static let turn: CGFloat = 25
    /// Where the path starts: this far above the pointer, and this far from
    /// it towards the landing, so the glyph's first frames clear the
    /// pointer's own image.
    static let startOffset = CGSize(width: 17, height: 40)
    /// The glow around the glyph: its blur, and the room the view leaves for
    /// it on each side.
    static let glowBlur: CGFloat = 14
    static let glowOpacity: CGFloat = 0.4
    static let glowMargin: CGFloat = 18
    /// How long after the flight's end its view leaves the window, should
    /// its animations' completion not come first.
    static let endMargin: TimeInterval = 0.1
    /// How many steps the path's keyframes take, about one a frame.
    static let steps = 60
    /// The downloads button's catch: how far its glyph dips, how fast, how
    /// long before the flight ends it starts, and the spring that brings it
    /// back.
    static let catchDip: CGFloat = 3
    static let catchDown: TimeInterval = 0.08
    static let catchLead: TimeInterval = 0.05
    static let catchResponse: TimeInterval = 0.3
    static let catchBounce: CGFloat = 0.3
  }
}

/// The flight of a download's glyph (add-download-animation D4 and D5): pure
/// functions of its start, its end and its progress, in window coordinates
/// (origin at the bottom left, y up), so the path is tested without a
/// window.
struct DownloadFlight: Equatable {
  typealias M = Metrics.DownloadFlight

  /// Where the glyph's centre starts and lands.
  let start: CGPoint
  let end: CGPoint

  init(start: CGPoint, end: CGPoint) {
    self.start = start
    self.end = end
  }

  /// A flight from just above the pointer, `startOffset` up and towards the
  /// landing, as Arc's starts.
  init(pointer: CGPoint, end: CGPoint) {
    let towards: CGFloat = end.x < pointer.x ? -1 : 1
    self.init(
      start: CGPoint(x: pointer.x + towards * M.startOffset.width, y: pointer.y + M.startOffset.height), end: end)
  }

  /// The top of the path: `rise` above the higher end.
  var top: CGFloat { max(start.y, end.y) + M.rise }

  /// When the glyph is at the top of its path, from 0 to 1. The parabola
  /// through both ends that tops out at `top` peaks at √h₀ / (√h₀ + √h₁),
  /// h₀ and h₁ being how far below the top each end is.
  var topProgress: CGFloat {
    let h0 = (top - start.y).squareRoot()
    let h1 = (top - end.y).squareRoot()
    return h0 / (h0 + h1)
  }

  /// Where the glyph's centre is at progress `t`: across at a steady speed,
  /// and up and down along the parabola, y = y₀ + b·t + a·t², with
  /// b = 2(h₀ + √(h₀·h₁)) and a = y₁ − y₀ − b.
  func position(at t: CGFloat) -> CGPoint {
    let h0 = top - start.y
    let h1 = top - end.y
    let b = 2 * (h0 + (h0 * h1).squareRoot())
    let a = end.y - start.y - b
    return CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + b * t + a * t * t)
  }

  /// The glyph's size across: from `startSize` up to `topSize` at the top of
  /// the path, then down to `landingSize`.
  func size(at t: CGFloat) -> CGFloat {
    let peak = topProgress
    if t <= peak {
      return Self.mix(M.startSize, M.topSize, peak > 0 ? t / peak : 1)
    }
    return Self.mix(M.topSize, M.landingSize, peak < 1 ? (t - peak) / (1 - peak) : 1)
  }

  /// How opaque the glyph is: coming in over `fadeIn`, going out over the
  /// button for the last `fadeOut`.
  func opacity(at t: CGFloat) -> CGFloat {
    let fadeIn = CGFloat(M.fadeIn / M.duration)
    let fadeOut = CGFloat(M.fadeOut / M.duration)
    return min(1, max(0, min(t / fadeIn, (1 - t) / fadeOut)))
  }

  /// The glyph's width over its height: `squeeze` as it starts, round by the
  /// top.
  func squeeze(at t: CGFloat) -> CGFloat {
    Self.mix(M.squeeze, 1, rising(t))
  }

  /// How far the arrow leans towards the landing, in degrees, positive
  /// anticlockwise as window coordinates turn: `turn` as it starts, upright
  /// by the top. An arrow pointing down leans towards a landing on its left
  /// by turning clockwise.
  func turn(at t: CGFloat) -> CGFloat {
    let towards: CGFloat = end.x < start.x ? -1 : 1
    return towards * Self.mix(M.turn, 0, rising(t))
  }

  /// How far the glyph is from its start to the top of the path, 0 to 1.
  private func rising(_ t: CGFloat) -> CGFloat {
    let peak = topProgress
    return peak > 0 ? min(1, max(0, t / peak)) : 1
  }

  private static func mix(_ a: CGFloat, _ b: CGFloat, _ f: CGFloat) -> CGFloat {
    a + (b - a) * min(1, max(0, f))
  }
}

/// Where a download's glyph lands (add-download-animation D6), in window
/// coordinates.
enum DownloadFlightLanding: Equatable {
  /// The downloads button's centre: the sidebar is shown in place, or
  /// revealed. The button catches the glyph.
  case button(CGPoint)
  /// The window's leading edge, at the height the button has in the footer:
  /// the sidebar is hidden, or a page is in full screen. Nothing catches it.
  case edge(CGPoint)

  var point: CGPoint {
    switch self {
    case .button(let point), .edge(let point): point
    }
  }

  var isOnButton: Bool {
    if case .button = self { return true }
    return false
  }

  /// Where the glyph lands: on the button when it's on screen, else on the
  /// leading edge of `window`'s bounds, the right one in a right-to-left
  /// layout, at the height of the button's centre in a footer across the
  /// window's bottom.
  static func resolve(
    buttonFrame: CGRect?, buttonOnScreen: Bool, window: CGRect,
    layoutDirection: NSUserInterfaceLayoutDirection, footerHeight: CGFloat = Metrics.Footer.height
  ) -> DownloadFlightLanding {
    if buttonOnScreen, let buttonFrame {
      return .button(CGPoint(x: buttonFrame.midX, y: buttonFrame.midY))
    }
    let x = layoutDirection == .rightToLeft ? window.maxX : window.minX
    return .edge(CGPoint(x: x, y: window.minY + footerHeight / 2))
  }
}
