// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// A two-finger swipe over the sidebar, from where the fingers start to where
/// they lift: where it puts the Space's content, and which Space it ends on
/// (spaces spec, "Swiping between Spaces" and the requirements after it).
///
/// Moves and offsets are in points, positive to the right, so a positive
/// offset uncovers the previous Space. Times are the events'.
struct SpaceSwipe {
  enum Axis {
    case sideways
    case vertical
  }

  /// How far the content goes for each point the fingers scroll, as Arc's. A
  /// quick swipe's deltas are sped up: at the full rate, a flick would take the
  /// content the whole way before the lift.
  static let pace: CGFloat = 0.5
  /// How far the fingers scroll before the gesture is one way or the other.
  static let axisDistance: CGFloat = 4
  /// How fast the content moves for a lift to be a flick, in sidebar's widths
  /// a second.
  static let flickSpeed: CGFloat = 0.8
  /// How long before the lift the speed is taken over: fingers that rested
  /// that long have none.
  static let speedWindow: TimeInterval = 0.1
  /// How much the content gives past the first and last Space.
  static let give: CGFloat = 0.15

  /// The sidebar's width.
  let width: CGFloat
  let hasPrevious: Bool
  let hasNext: Bool

  /// Which way the gesture goes, once its first movement has said.
  private(set) var axis: Axis?
  private var scrolled = CGVector.zero
  /// Where the content would be with a Space on each side, at most a width
  /// away.
  private var travel: CGFloat = 0
  /// Where `travel` was, at most `speedWindow` ago but for the first.
  private var samples: [(time: TimeInterval, travel: CGFloat)]

  init(width: CGFloat, hasPrevious: Bool, hasNext: Bool, at time: TimeInterval) {
    self.width = width
    self.hasPrevious = hasPrevious
    self.hasNext = hasNext
    samples = [(time, 0)]
  }

  mutating func move(by delta: CGVector, at time: TimeInterval) {
    if axis == nil {
      scrolled.dx += delta.dx
      scrolled.dy += delta.dy
      guard max(abs(scrolled.dx), abs(scrolled.dy)) >= Self.axisDistance else { return }
      axis = abs(scrolled.dx) > abs(scrolled.dy) ? .sideways : .vertical
      move(to: scrolled.dx * Self.pace, at: time)
    } else {
      move(to: travel + delta.dx * Self.pace, at: time)
    }
  }

  private mutating func move(to place: CGFloat, at time: TimeInterval) {
    guard axis == .sideways else { return }
    travel = min(max(place, -width), width)
    samples.append((time, travel))
    dropSamples(before: time - Self.speedWindow)
  }

  /// Keeps the last sample from before `time`, which the speed starts from.
  private mutating func dropSamples(before time: TimeInterval) {
    if let first = samples.lastIndex(where: { $0.time <= time }) { samples.removeFirst(first) }
  }

  /// The Space the content uncovers: -1 for the previous, 1 for the next, 0
  /// while it's in its place or there's none on that side.
  var uncovered: Int {
    if travel > 0 { return hasPrevious ? -1 : 0 }
    if travel < 0 { return hasNext ? 1 : 0 }
    return 0
  }

  /// How far the content is from its place.
  var offset: CGFloat {
    guard uncovered == 0, width > 0 else { return travel }
    let give = width * (1 - 1 / (Self.give * abs(travel) / width + 1))
    return travel < 0 ? -give : give
  }

  /// The content's speed in points a second for fingers that lift at `time`.
  func speed(liftedAt time: TimeInterval) -> CGFloat {
    let start = samples.last { $0.time <= time - Self.speedWindow } ?? samples[0]
    // Over the window at most: fingers that rested before it were still where
    // they last moved to as it began. And no faster than one frame's move:
    // events may share a time.
    return (travel - start.travel) / max(min(time - start.time, Self.speedWindow), 1 / 60)
  }

  /// The Space the swipe ends on for fingers that lift at `time`: -1 for the
  /// previous, 1 for the next, 0 for the one it began on.
  func step(liftedAt time: TimeInterval) -> Int {
    guard uncovered != 0 else { return 0 }
    // Towards the Space uncovered.
    let speed = -speed(liftedAt: time) * CGFloat(uncovered)
    if abs(speed) >= Self.flickSpeed * width { return speed > 0 ? uncovered : 0 }
    return abs(travel) > width / 2 ? uncovered : 0
  }
}

/// A swipe whose fingers have lifted on another Space, which the window is
/// about to show: the slide to it goes on from here.
struct SpaceSwipeEnd {
  let spaceID: SpaceID
  /// How far the earlier Space's content is from its place now.
  var offset: @MainActor () -> CGFloat
  /// The content's speed, in points a second.
  let speed: CGFloat
  /// How far down the earlier Space's list is scrolled.
  let listTop: CGFloat
}
