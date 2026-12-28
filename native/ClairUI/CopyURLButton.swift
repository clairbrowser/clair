// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The link button that copies the page's address, in the sidebar's URL field
/// and the page toolbar. A click on it also turns its link into a checkmark for
/// a moment; Copy URL from a menu or the keyboard leaves it alone.
final class CopyURLButton: IconButton {
  /// Copies the address.
  var onCopy: () -> Void = {}
  private let link: CopiedLinkView

  init(glyphSize: CGFloat, size: NSSize) {
    link = CopiedLinkView(size: glyphSize)
    super.init(glyph: .view(link), size: size)
    shrinksWhole = true
    onClick = { [weak self] in
      guard let self else { return }
      self.onCopy()
      self.link.showCheck(animated: self.animatesPress)
    }
  }
}

/// A link that turns into a checkmark and back: the link shrinks away, the
/// checkmark draws itself in, holds and undraws, and the link springs back.
/// None of it changes what the layers are at rest, so a view that's hidden or
/// leaves its window meanwhile comes back with its link.
final class CopiedLinkView: NSView, TintedGlyph {
  /// When each step starts and how long it lasts, in seconds from the click.
  enum Timing {
    static let linkOut: TimeInterval = 0.11
    static let checkStart: TimeInterval = 0.17
    static let checkDraws: TimeInterval = 0.15
    static let checkEnd: TimeInterval = 1.1
    static let checkUndraws: TimeInterval = 0.16
    static let linkStart: TimeInterval = 1.25
    /// How fast the link's opacity comes back, and the checkmark's goes.
    static let linkFades: TimeInterval = 0.06
  }
  /// How small the link gets before it goes, and as it comes back.
  static let linkOutScale: CGFloat = 0.3
  static let linkInScale: CGFloat = 0.5
  static let stiffness: CGFloat = 724
  static let damping: CGFloat = 19.4
  /// How much of the checkmark is left, its short leg, as it fades out.
  static let checkRemainder: CGFloat = 0.3
  /// The checkmark's square and its line, as shares of the link's size.
  static let checkSize: CGFloat = 0.83
  static let checkLine: CGFloat = 0.125
  /// The checkmark, in its square, down from the top.
  static let checkPoints = [CGPoint(x: 0.08, y: 0.57), CGPoint(x: 0.33, y: 0.92), CGPoint(x: 0.92, y: 0.08)]
  /// The animations' key on each layer.
  static let checkKey = "check"

  /// Holds the link, which its layer's drawing shrinks.
  private let link = HolderView()
  private let symbol: NSImageView
  let check = CAShapeLayer()
  private let size: CGFloat

  var tint = NSColor.secondaryLabelColor {
    didSet {
      symbol.contentTintColor = tint
      updateInk()
    }
  }

  init(size: CGFloat) {
    self.size = size
    symbol = .symbol("link", size: size, weight: .medium)
    super.init(frame: .zero)
    wantsLayer = true
    link.wantsLayer = true
    addSubview(constrained: link)
    link.addSubview(constrained: symbol)
    NSLayoutConstraint.activate(
      PageCardView.pin(link, to: self) + [
        // A middle between two pixels rounds to the first, as in a button.
        symbol.centerXAnchor.constraint(equalTo: link.centerXAnchor, constant: -0.1),
        symbol.centerYAnchor.constraint(equalTo: link.centerYAnchor),
      ])
    check.fillColor = nil
    check.lineWidth = Self.checkLine * size
    check.lineCap = .round
    check.lineJoin = .round
    check.opacity = 0
    layer?.addSublayer(check)
    updateInk()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Turns the link into the checkmark and back, from the start again if it's
  /// on its way. Not `animated`, each takes the other's place at once.
  func showCheck(animated: Bool) {
    guard window != nil, let link = link.layer else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if animated {
      play(on: link)
    } else {
      let end = Timing.linkStart
      link.add(Self.group([Self.keyframes("opacity", [(0, 0), (end, 0)])]), forKey: Self.checkKey)
      check.add(Self.group([Self.keyframes("opacity", [(0, 1), (end, 1)])]), forKey: Self.checkKey)
    }
    CATransaction.commit()
  }

  private func play(on link: CALayer) {
    let middle = CGPoint(x: link.bounds.midX, y: link.bounds.midY)
    func scaled(_ scale: CGFloat) -> NSValue { NSValue(caTransform3D: link.scaling(scale, about: middle)) }
    let out = CABasicAnimation(keyPath: "sublayerTransform")
    out.fromValue = scaled(1)
    out.toValue = scaled(Self.linkOutScale)
    out.duration = Timing.linkOut
    out.timingFunction = CAMediaTimingFunction(name: .easeIn)
    let back = CASpringAnimation(keyPath: "sublayerTransform")
    back.stiffness = Self.stiffness
    back.damping = Self.damping
    back.fromValue = scaled(Self.linkInScale)
    back.toValue = scaled(1)
    back.beginTime = Timing.linkStart
    back.duration = back.settlingDuration
    let linkFade = Self.keyframes(
      "opacity", [(0, 1), (Timing.linkOut, 0), (Timing.linkStart, 0), (Timing.linkStart + Timing.linkFades, 1)],
      curves: [.easeIn, .linear, .easeOut])
    link.add(Self.group([out, back, linkFade]), forKey: Self.checkKey)

    let drawn = Timing.checkStart + Timing.checkDraws
    let line = Self.keyframes(
      "strokeEnd",
      [
        (0, 0), (Timing.checkStart, 0), (drawn, 1), (Timing.checkEnd, 1),
        (Timing.checkEnd + Timing.checkUndraws, Self.checkRemainder),
        (Timing.linkStart + Timing.linkFades, Self.checkRemainder),
      ], curves: [.linear, .easeOut, .linear, .easeInEaseOut, .linear])
    let checkFade = Self.keyframes(
      "opacity",
      [
        (0, 0), (Timing.checkStart, 0), (drawn, 1), (Timing.linkStart, 1), (Timing.linkStart + Timing.linkFades, 0),
      ], curves: [.linear, .easeOut, .linear, .linear])
    check.add(Self.group([line, checkFade]), forKey: Self.checkKey)
  }

  /// An animation of `keyPath` through values at times in seconds, each step
  /// with its curve.
  private static func keyframes(
    _ keyPath: String, _ steps: [(time: TimeInterval, value: CGFloat)], curves: [CAMediaTimingFunctionName] = []
  ) -> CAKeyframeAnimation {
    let animation = CAKeyframeAnimation(keyPath: keyPath)
    animation.duration = steps.last?.time ?? 0
    animation.values = steps.map(\.value)
    animation.keyTimes = steps.map { NSNumber(value: $0.time / animation.duration) }
    if !curves.isEmpty { animation.timingFunctions = curves.map(CAMediaTimingFunction.init(name:)) }
    return animation
  }

  /// `animations` as one, for as long as the last of them.
  private static func group(_ animations: [CAAnimation]) -> CAAnimationGroup {
    let group = CAAnimationGroup()
    group.animations = animations
    group.duration = animations.map { $0.beginTime + $0.duration }.max() ?? 0
    return group
  }

  /// Down from the top, as a button is, whose image it places the same.
  private final class HolderView: NSView {
    override var isFlipped: Bool { true }
  }

  // MARK: The checkmark's layer

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    check.frame = bounds
    check.contentsScale = window?.backingScaleFactor ?? 2
    let side = Self.checkSize * size
    let path = CGMutablePath()
    path.addLines(
      between: Self.checkPoints.map {
        CGPoint(x: bounds.midX + ($0.x - 0.5) * side, y: bounds.midY + ($0.y - 0.5) * side)
      })
    check.path = path
    CATransaction.commit()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateInk()
  }

  private func updateInk() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      check.strokeColor = tint.cgColor
      CATransaction.commit()
    }
  }
}
