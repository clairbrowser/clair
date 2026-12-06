// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A value that goes from where it is to another along a timing curve, over a
/// fixed time, a frame at a time, for a view that lays itself out by it, as a
/// SwiftUI animation with a curve such as `.easeIn(duration:)` moves views.
@MainActor
final class EasedProgress: NSObject {
  private(set) var value: CGFloat
  let duration: CGFloat
  private let curve: UnitBezier
  private weak var view: NSView?
  /// Called as the value changes, and as a slide ends.
  private let onChange: () -> Void
  private var start: CGFloat = 0
  private(set) var target: CGFloat
  private var startTime: CFTimeInterval?
  private var link: CADisplayLink?

  init(_ view: NSView, value: CGFloat = 0, duration: CGFloat, curve: UnitBezier, onChange: @escaping () -> Void) {
    self.view = view
    self.value = value
    target = value
    self.duration = duration
    self.curve = curve
    self.onChange = onChange
  }

  /// Whether it's on its way.
  var isMoving: Bool { link != nil }

  /// Goes to `target` from where it is, or is there at once.
  func go(to target: CGFloat, animated: Bool) {
    guard target != self.target || (!animated && value != target) else { return }
    self.target = target
    guard animated, duration > 0, let view, view.window != nil else {
      finish()
      return
    }
    start = value
    startTime = nil
    if link == nil {
      let link = view.displayLink(target: self, selector: #selector(step))
      link.add(to: .main, forMode: .common)
      self.link = link
    }
  }

  /// Is where it was going. A slide that ends where it began, as one
  /// turned back before its first frame, still says it ended.
  func finish() {
    let wasMoving = link != nil
    link?.invalidate()
    link = nil
    if value != target {
      set(target)
    } else if wasMoving {
      onChange()
    }
  }

  @objc private func step(_ link: CADisplayLink) {
    let startTime = self.startTime ?? link.timestamp
    self.startTime = startTime
    let time = CGFloat(link.targetTimestamp - startTime)
    if time >= duration {
      finish()
    } else {
      set(start + (target - start) * curve.value(at: time / duration))
    }
  }

  private func set(_ value: CGFloat) {
    guard value != self.value else { return }
    self.value = value
    onChange()
  }
}

/// A timing curve from (0, 0) to (1, 1) through two control points, as Core
/// Animation's and SwiftUI's are.
struct UnitBezier {
  let x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat

  /// SwiftUI's and Core Animation's ease-in.
  static let easeIn = UnitBezier(x1: 0.42, y1: 0, x2: 1, y2: 1)

  /// How far along the curve is `time` of the way through, both from 0 to 1.
  func value(at time: CGFloat) -> CGFloat {
    guard time > 0 else { return 0 }
    guard time < 1 else { return 1 }
    return y(atParameter: parameter(forX: time))
  }

  private func x(atParameter t: CGFloat) -> CGFloat {
    let u = 1 - t
    return 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t
  }

  private func y(atParameter t: CGFloat) -> CGFloat {
    let u = 1 - t
    return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t
  }

  /// The curve's parameter where its x is `x`, by halving: x grows with the
  /// parameter on every curve whose control points' x are from 0 to 1.
  private func parameter(forX x: CGFloat) -> CGFloat {
    var low: CGFloat = 0
    var high: CGFloat = 1
    for _ in 0..<40 {
      let middle = (low + high) / 2
      if self.x(atParameter: middle) < x { low = middle } else { high = middle }
    }
    return (low + high) / 2
  }
}
