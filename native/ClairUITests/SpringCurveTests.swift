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
  /// Value and velocity measured from SwiftUI's `Spring` on macOS 27.2, so
  /// the arithmetic is pinned without SwiftUI too.
  @Test(arguments: [
    (0.2, 0.9, 1.0, 0.0, 0.016, 0.09363005987269868, 9.964813692386118),
    (0.2, 0.9, 1.0, 0.0, 0.05, 0.49396133182480695, 11.087163017485652),
    (0.2, 0.9, 1.0, 0.0, 0.1, 0.8684741175081445, 4.17797218816729),
    (0.2, 0.9, 1.0, 0.0, 0.2, 1.0003870124111407, 0.09889925168320969),
    (0.2, 0.9, -0.6, 9.5, 0.03, -0.03401188909139463, -7.019305110248007),
    (0.2, 0.9, -0.6, 9.5, 0.12, -0.5366757156666484, -2.130285672221911),
    (0.14, 0.8, 1.0, 0.0, 0.016, 0.1749317011108399, 17.588032888271517),
    (0.14, 0.8, 1.0, 0.0, 0.05, 0.7471329605171753, 12.112379121953197),
    (0.14, 0.8, 1.0, 0.0, 0.1, 1.0088957964749234, 0.8953373355059364),
    (0.14, 0.8, -1.0, 12.0, 0.04, -0.5147064731769897, -17.664740785266567),
  ])
  func theGoldenNumbers(
    response: Double, ratio: Double, target: Double, velocity: Double, time: Double, value: Double,
    expectedVelocity: Double
  ) {
    let spring = SpringCurve(response: response, dampingRatio: ratio)
    let got = spring.value(target: target, initialVelocity: velocity, time: time)
    let gotVelocity = spring.velocity(target: target, initialVelocity: velocity, time: time)
    #expect(abs(got - value) < 1e-12)
    #expect(abs(gotVelocity - expectedVelocity) < 1e-12)
  }

  /// Clair's two springs' settling times, stiffness and damping, from
  /// SwiftUI.
  @Test func clairsSpringsSettle() {
    let sidebar = SpringValue.spring
    #expect(abs(sidebar.settlingDuration - 0.36373859335499803) < 1e-12)
    #expect(abs(sidebar.stiffness - 986.96) < 0.01)
    #expect(abs(sidebar.damping - 56.549) < 0.001)
    let reveal = SpringValue.revealSpring
    #expect(abs(reveal.settlingDuration - 0.29289487358856287) < 1e-12)
    #expect(abs(reveal.stiffness - 2014.20) < 0.01)
    #expect(abs(reveal.damping - 71.808) < 0.001)
  }

  /// Clair's springs, the notice's and a few others agree with SwiftUI's
  /// over a second in 4 ms steps, for targets and initial velocities either
  /// way.
  @Test(arguments: [(0.2, 0.9), (0.14, 0.8), (0.28, 0.72), (0.5, 0.3), (0.25, 0.85)])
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
  @Test(arguments: [(0.3, 1.0), (0.5, 1.0), (1.0, 1.0), (0.4, 1.5), (0.2, 2.0)])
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
