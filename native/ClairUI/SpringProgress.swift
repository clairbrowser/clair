// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A value that goes from where it is to another with a quick spring that
/// barely overshoots, a frame at a time, for a view that lays itself out by
/// it.
@MainActor
final class SpringProgress: NSObject {
  /// The spring's length by default, 0.25 s, with a bounce of 0.15.
  static let duration: CGFloat = 0.25
  static let damping: CGFloat = 1 - 0.15
  /// When the spring counts as at rest, in lengths.
  static let settled: CGFloat = 2.5

  private(set) var value: CGFloat = 0
  /// The spring's length: its response, the period it would have undamped.
  let duration: CGFloat
  private weak var view: NSView?
  private let onChange: () -> Void
  private var start: CGFloat = 0
  private var target: CGFloat = 0
  private var startTime: CFTimeInterval?
  private var link: CADisplayLink?

  init(_ view: NSView, duration: CGFloat = SpringProgress.duration, onChange: @escaping () -> Void) {
    self.view = view
    self.duration = duration
    self.onChange = onChange
  }

  /// Goes to `target`, or is there at once.
  func go(to target: CGFloat, animated: Bool) {
    guard target != self.target || (!animated && value != target) else { return }
    self.target = target
    guard animated, let view, view.window != nil else {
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

  /// Is where it was going.
  func finish() {
    link?.invalidate()
    link = nil
    set(target)
  }

  @objc private func step(_ link: CADisplayLink) {
    let startTime = self.startTime ?? link.timestamp
    self.startTime = startTime
    let time = CGFloat(link.targetTimestamp - startTime)
    if time >= duration * Self.settled {
      finish()
    } else {
      set(start + (target - start) * Self.progress(at: time, duration: duration))
    }
  }

  private func set(_ value: CGFloat) {
    guard value != self.value else { return }
    self.value = value
    onChange()
  }

  /// How far the spring is after `time` seconds, from 0 to 1 and a little
  /// beyond.
  static func progress(at time: CGFloat, duration: CGFloat = SpringProgress.duration) -> CGFloat {
    let frequency = 2 * CGFloat.pi / duration
    let decay = damping * frequency
    let oscillation = frequency * (1 - damping * damping).squareRoot()
    return 1 - exp(-decay * time) * (cos(oscillation * time) + decay / oscillation * sin(oscillation * time))
  }
}
