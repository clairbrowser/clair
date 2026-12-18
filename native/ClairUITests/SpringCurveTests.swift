// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import CoreGraphics
import SwiftUI
import Testing

@testable import ClairUI

/// Clair's spring arithmetic gives SwiftUI's `Spring`'s numbers
/// (migrate-window-to-appkit D8, `brief-overlays-animation.md` h).
struct SpringCurveTests {
  /// Clair's springs, the notice's and a few others agree with SwiftUI's
  /// over a second in 4 ms steps, for targets and initial velocities either
  /// way.
  @Test(arguments: [(0.2, 0.9), (0.14, 0.8), (0.5, 0.3)])
  func underDampedAgreesWithSwiftUI(response: Double, ratio: Double) {
    let ours = SpringCurve(response: response, dampingRatio: ratio)
    let theirs = Spring(response: response, dampingRatio: ratio)
    #expect(abs(ours.settlingDuration - theirs.settlingDuration) < 1e-9)
    for target: CGFloat in [1, -1, 0.37] {
      for velocity: CGFloat in [0, 7.5, -12] {
        for step in 0...250 {
          let time = Double(step) * 0.004
          let value = ours.value(target: target, initialVelocity: velocity, time: time)
          let expected = theirs.value(target: target, initialVelocity: velocity, time: time)
          #expect(abs(value - expected) < 1e-9, "value at \(time) s, to \(target) from \(velocity)")
          let speed = ours.velocity(target: target, initialVelocity: velocity, time: time)
          let expectedSpeed = theirs.velocity(target: target, initialVelocity: velocity, time: time)
          #expect(abs(speed - expectedSpeed) < 1e-9, "velocity at \(time) s, to \(target) from \(velocity)")
        }
      }
    }
  }

  /// Springs that don't bounce: the same values and settling times. SwiftUI's
  /// velocity for an over-damped spring is off by the target, so only the
  /// critically damped one's is compared.
  @Test(arguments: [(0.3, 1.0), (0.4, 1.5)])
  func springsThatDontBounceAgreeWithSwiftUI(response: Double, ratio: Double) {
    let ours = SpringCurve(response: response, dampingRatio: ratio)
    let theirs = Spring(response: response, dampingRatio: ratio)
    #expect(abs(ours.settlingDuration - theirs.settlingDuration) < 1e-9)
    for target: CGFloat in [1, -1, 0.37] {
      for velocity: CGFloat in [0, 7.5, -12] {
        for step in 0...250 {
          let time = Double(step) * 0.004
          let value = ours.value(target: target, initialVelocity: velocity, time: time)
          #expect(abs(value - theirs.value(target: target, initialVelocity: velocity, time: time)) < 1e-9)
          if ratio == 1 {
            let speed = ours.velocity(target: target, initialVelocity: velocity, time: time)
            #expect(abs(speed - theirs.velocity(target: target, initialVelocity: velocity, time: time)) < 1e-9)
          }
        }
      }
    }
  }
}
