// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import QuartzCore

/// A damped spring of mass 1, given by its response (the period it would
/// swing with undamped) and its damping ratio, with the closed forms of its
/// motion when it's under-, critically or over-damped: its `value` and
/// `velocity` at a time, and its `settlingDuration`.
///
/// The motion starts at 0 and goes to `target`, at `initialVelocity`.
struct SpringCurve: Equatable {
  /// The period of the undamped spring, in seconds.
  let response: Double
  /// 1 is critically damped; less bounces, more creeps.
  let dampingRatio: Double
  /// How long it takes to come within 0.001 of a target 1 away and stay
  /// there, from rest.
  let settlingDuration: TimeInterval

  /// The undamped angular frequency, ω₀ = 2π / response.
  private let omega: Double

  init(response: Double, dampingRatio: Double) {
    let omega = 2 * .pi / response
    self.response = response
    self.dampingRatio = dampingRatio
    self.omega = omega
    settlingDuration = Self.settling(omega: omega, zeta: dampingRatio)
  }

  /// The spring's stiffness, ω₀².
  var stiffness: Double { omega * omega }
  /// The spring's damping, 2ζω₀.
  var damping: Double { 2 * dampingRatio * omega }

  /// Where the motion is at `time`.
  func value(target: CGFloat, initialVelocity: CGFloat, time: TimeInterval) -> CGFloat {
    CGFloat(Self.motion(omega: omega, zeta: dampingRatio, target: target, velocity: initialVelocity, time: time).value)
  }

  /// How fast the motion goes at `time`.
  func velocity(target: CGFloat, initialVelocity: CGFloat, time: TimeInterval) -> CGFloat {
    CGFloat(
      Self.motion(omega: omega, zeta: dampingRatio, target: target, velocity: initialVelocity, time: time).velocity)
  }

  /// The value and velocity at `time`, with y₀ = −target, the displacement
  /// from the target at the start.
  private static func motion(
    omega: Double, zeta: Double, target: Double, velocity v0: Double, time t: Double
  ) -> (value: Double, velocity: Double) {
    let y0 = -target
    if zeta < 1 {
      let a = zeta * omega
      let omegaD = omega * (1 - zeta * zeta).squareRoot()
      let b = (v0 + a * y0) / omegaD
      let decay = exp(-a * t)
      let cosine = cos(omegaD * t)
      let sine = sin(omegaD * t)
      return (
        target + decay * (y0 * cosine + b * sine),
        decay * ((b * omegaD - a * y0) * cosine - (y0 * omegaD + a * b) * sine)
      )
    }
    if zeta == 1 {
      let b = v0 + omega * y0
      let decay = exp(-omega * t)
      return (target + (y0 + b * t) * decay, (b - omega * (y0 + b * t)) * decay)
    }
    let s = omega * (zeta * zeta - 1).squareRoot()
    let r1 = -zeta * omega + s
    let r2 = -zeta * omega - s
    let c1 = (v0 - r2 * y0) / (r1 - r2)
    let c2 = y0 - c1
    let e1 = exp(r1 * t)
    let e2 = exp(r2 * t)
    return (target + c1 * e1 + c2 * e2, c1 * r1 * e1 + c2 * r2 * e2)
  }

  /// An under-damped spring's envelope reaches 0.001 at ln((ζω₀ + 1) / 0.001)
  /// / ζω₀. A spring that doesn't bounce settles at the first tenth of a
  /// second at which it's within 0.001 of its target.
  private static func settling(omega: Double, zeta: Double) -> TimeInterval {
    if zeta < 1 {
      let a = zeta * omega
      return log((a + 1) / 0.001) / a
    }
    // Added up a tenth at a time, so 0.8 s comes out as 0.7999999999999999,
    // the value the tests pin.
    var time = 0.1
    while abs(motion(omega: omega, zeta: zeta, target: 1, velocity: 0, time: time).value - 1) >= 0.001 {
      time += 0.1
    }
    return time
  }
}

extension CASpringAnimation {
  /// An animation of `keyPath` along `curve`, until it settles.
  convenience init(keyPath: String, curve: SpringCurve) {
    self.init(keyPath: keyPath)
    mass = 1
    stiffness = curve.stiffness
    damping = curve.damping
    duration = curve.settlingDuration
  }
}
