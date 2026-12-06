// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import CoreGraphics

extension CGPath {
  /// SwiftUI's `RoundedRectangle(cornerRadius:style: .continuous)` path in
  /// `rect`, element for element: it starts in the middle of the trailing
  /// edge and runs down it (in flipped coordinates), so a dash pattern
  /// starts where SwiftUI's does.
  ///
  /// Each corner is Apple's continuous corner: three curves reaching 1.528665
  /// radii along each edge. As SwiftUI does, the radius is at most half the
  /// shorter side, and along an edge too short for that reach the corner
  /// reaches only to the edge's middle, its outer curve's control points
  /// moving in proportion.
  static func continuousRoundedRect(_ rect: CGRect, cornerRadius: CGFloat) -> CGPath {
    let radius = max(0, min(cornerRadius, min(rect.width, rect.height) / 2))
    guard radius > 0 else { return CGPath(rect: rect, transform: nil) }
    // How far a corner reaches along an edge `length` long, in radii, and
    // its outer curve's control points along that edge, which SwiftUI moves
    // in a straight line from 0.96 and 0.82 radii at a reach of 1.
    let fullReach: CGFloat = 1.528_664_946_56
    func outer(_ length: CGFloat) -> (reach: CGFloat, near: CGFloat, far: CGFloat) {
      let reach = min(fullReach, length / 2 / radius)
      let share = (reach - 1) / (fullReach - 1)
      return (reach, 0.96 + (1.088_490_009_31 - 0.96) * share, 0.82 + (0.868_407_011_03 - 0.82) * share)
    }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.maxX, y: rect.midY))
    // Each corner as the point it rounds, the directions from it along the
    // edge it comes from and the edge it goes to, and those edges' lengths.
    let corners: [(CGPoint, CGVector, CGVector, CGFloat, CGFloat)] = [
      (CGPoint(x: rect.maxX, y: rect.maxY), CGVector(dx: 0, dy: -1), CGVector(dx: -1, dy: 0), rect.height, rect.width),
      (CGPoint(x: rect.minX, y: rect.maxY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: -1), rect.width, rect.height),
      (CGPoint(x: rect.minX, y: rect.minY), CGVector(dx: 0, dy: 1), CGVector(dx: 1, dy: 0), rect.height, rect.width),
      (CGPoint(x: rect.maxX, y: rect.minY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: 1), rect.width, rect.height),
    ]
    for (corner, from, to, fromLength, toLength) in corners {
      func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
        CGPoint(
          x: corner.x + (from.dx * along + to.dx * across) * radius,
          y: corner.y + (from.dy * along + to.dy * across) * radius)
      }
      let start = outer(fromLength), end = outer(toLength)
      path.addLine(to: point(start.reach, 0))
      path.addCurve(
        to: point(0.631_493_985_65, 0.074_911_400_68), control1: point(start.near, 0), control2: point(start.far, 0))
      path.addCurve(
        to: point(0.074_911_400_68, 0.631_493_985_65), control1: point(0.372_824_013_23, 0.169_060_006_74),
        control2: point(0.169_060_006_74, 0.372_824_013_23))
      path.addCurve(to: point(0, end.reach), control1: point(0, end.far), control2: point(0, end.near))
    }
    path.closeSubpath()
    return path
  }
}
