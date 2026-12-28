// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import QuartzCore

extension CALayer {
  /// Changes `keyPath` to `value`: on `spring`, starting from `start` or else
  /// from where it shows, or at once without a spring.
  func move(_ keyPath: String, from start: Any? = nil, to value: Any, on spring: SpringCurve?) {
    let start = start ?? (presentation() ?? self).value(forKeyPath: keyPath)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    setValue(value, forKeyPath: keyPath)
    CATransaction.commit()
    let key = "spring.\(keyPath)"
    guard let spring else {
      removeAnimation(forKey: key)
      return
    }
    let animation = CASpringAnimation(keyPath: keyPath)
    animation.mass = 1
    animation.stiffness = spring.stiffness
    animation.damping = spring.damping
    animation.fromValue = start
    animation.toValue = value
    animation.duration = spring.settlingDuration
    // A frame can show before the animation begins, and would show its end.
    animation.fillMode = .backwards
    add(animation, forKey: key)
  }
}
