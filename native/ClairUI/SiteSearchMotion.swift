// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import QuartzCore

/// The command bar's animations as a site search is entered or left.
enum SiteSearchMotion {
  static let dipKey = "siteSearchDip"
  /// A spring toward 95% of the panel's size, turned back long before it gets
  /// there: the panel shrinks by about 1% and is back within 0.2 s.
  private static let dipSpring = SpringCurve(response: 0.7, dampingRatio: 0.9)
  private static let dipScale: CGFloat = 0.95
  private static let dipDuration: TimeInterval = 0.1
  private static let glowRadius: CGFloat = 150
  private static let glowDuration: TimeInterval = 1.2
  /// How much of the site's colour the panel takes at first.
  private static let washOpacity: CGFloat = 0.1

  /// The dip, about the middle of `layer`, wherever its anchor is.
  static func dip(of layer: CALayer) -> CAAnimation {
    let dx = (0.5 - layer.anchorPoint.x) * layer.bounds.width
    let dy = (0.5 - layer.anchorPoint.y) * layer.bounds.height
    var small = CATransform3DMakeTranslation(dx, dy, 0)
    small = CATransform3DScale(small, dipScale, dipScale, 1)
    small = CATransform3DTranslate(small, -dx, -dy, 0)
    let animation = CASpringAnimation(keyPath: "transform")
    animation.mass = 1
    animation.stiffness = dipSpring.stiffness
    animation.damping = dipSpring.damping
    animation.fromValue = CATransform3DIdentity
    animation.toValue = small
    animation.duration = dipDuration
    animation.autoreverses = true
    return animation
  }

  /// The glow round the panel, the shadow of a layer that shows nothing else:
  /// it spreads and fades.
  static func glow() -> CAAnimation {
    let radius = CABasicAnimation(keyPath: "shadowRadius")
    radius.fromValue = 0
    radius.toValue = glowRadius
    let opacity = CABasicAnimation(keyPath: "shadowOpacity")
    opacity.fromValue = 1
    opacity.toValue = 0
    let group = CAAnimationGroup()
    group.animations = [radius, opacity]
    group.duration = glowDuration
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    return group
  }

  /// The colour through the panel, over its fill and under its text: held for a
  /// moment, then gone within a second.
  static func wash() -> CAAnimation {
    let animation = CAKeyframeAnimation(keyPath: "opacity")
    animation.keyTimes = [0, 0.17, 0.33, 0.5, 0.75, 1]
    animation.values = [1, 1, 0.5, 0.25, 0.08, 0].map { $0 * washOpacity }
    animation.duration = 1
    return animation
  }
}
