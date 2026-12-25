// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The × or − of a row's button: two strokes that cross, or lie flat on each
/// other. One turns into the other by swinging the strokes, as Arc's does,
/// which no symbol effect draws.
final class RowButtonStrokes: NSView, TintedGlyph {
  /// A stroke, its round ends included: the − is 13 points across and 2
  /// thick, as measured in Arc, and the same strokes crossed make its ×.
  static let length: CGFloat = 13
  static let thickness: CGFloat = 2
  /// How far a stroke of the × is turned from the −.
  static let crossed = CGFloat.pi / 4
  /// Fitted to a recording of Arc: flat in about 0.1 s, then some 6° past
  /// and back.
  static let spring = SpringCurve(response: 0.29, dampingRatio: 0.57)
  private static let swingKey = "swing"

  private let shape = CAShapeLayer()
  /// The strokes' angle, up from the − for one and down for the other.
  private var angle = SpringValue(crossed, spring: spring)

  var tint = NSColor.secondaryLabelColor {
    didSet { if tint != oldValue { updateColor() } }
  }
  /// Whether it shows the −, or is turning into it.
  var isMinus: Bool { angle.target == 0 }
  var isSwinging: Bool { shape.animation(forKey: Self.swingKey) != nil }

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    shape.fillColor = nil
    shape.lineWidth = Self.thickness
    shape.lineCap = .round
    layer?.addSublayer(shape)
    updateColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the − or the ×, swinging the strokes there or at once. A change
  /// part of the way through a swing turns it around.
  func show(minus: Bool, animated: Bool) {
    let target = minus ? 0 : Self.crossed
    guard animated else {
      angle.jump(to: target)
      shape.removeAnimation(forKey: Self.swingKey)
      updatePath()
      return
    }
    guard target != angle.target else { return }
    let now = CACurrentMediaTime()
    angle.step(at: now)
    angle.animate(to: target, at: now)
    updatePath()
    // The path at each frame of the swing: between the paths of its ends, the
    // strokes would shorten on the way.
    let duration = Self.spring.settlingDuration, frames = Int((duration * 120).rounded(.up))
    var swing = angle
    let animation = CAKeyframeAnimation(keyPath: "path")
    animation.values = (0...frames).map { frame in
      swing.step(at: now + duration * Double(frame) / Double(frames))
      return path(at: swing.value)
    }
    animation.duration = duration
    shape.add(animation, forKey: Self.swingKey)
  }

  /// Both strokes in one path, so that a grey that lets the pill through
  /// isn't darker where they cross.
  private func path(at angle: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let reach = (Self.length - Self.thickness) / 2
    for angle in [angle, -angle] {
      let x = cos(angle) * reach, y = sin(angle) * reach
      path.move(to: CGPoint(x: bounds.midX - x, y: bounds.midY - y))
      path.addLine(to: CGPoint(x: bounds.midX + x, y: bounds.midY + y))
    }
    return path
  }

  /// The strokes as they rest, which a swing shows over.
  private func updatePath() {
    withoutActions { shape.path = path(at: angle.target) }
  }

  private func updateColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      withoutActions { shape.strokeColor = tint.cgColor }
    }
  }

  private func withoutActions(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    withoutActions {
      shape.frame = bounds
      shape.contentsScale = window?.backingScaleFactor ?? 2
    }
    updatePath()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColor()
  }
}
