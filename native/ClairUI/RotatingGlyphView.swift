// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// An SF Symbol in its button's grey that turns about its middle: its shape
/// is turned, then drawn, so it stays as sharp at every angle. The turn
/// itself is animated in a layer of its own: the pinned section's chevron,
/// and the footer's plus, which turns into a × while its menu is open.
final class RotatingGlyphView: NSView, TintedGlyph {
  private let image: NSImage?
  let glyph = CALayer()
  /// The angle it's drawn at, or turning to.
  private(set) var angle: CGFloat = 0
  /// The angle its layer's drawing has, which a turn's transform turns on
  /// from.
  private var drawnAngle: CGFloat = 0
  /// Counts the turns, so that only the latest one's end redraws: a turn
  /// replaced by another ends too, and would cut the new one short.
  private var turns = 0
  var tint = NSColor.secondaryLabelColor {
    didSet { if tint != oldValue { recolor() } }
  }
  /// The turn's key on the glyph's layer, while it turns.
  static let turnKey = "turn"

  init(symbol: String, size: CGFloat, weight: NSFont.Weight) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(glyph)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// How a turn goes from one angle to the other.
  enum Motion {
    /// Eased in and out.
    case eased(CFTimeInterval)
    case spring(SpringCurve)
  }

  /// Turns the glyph to `angle`, anticlockwise as it's seen when negative,
  /// with `motion`, or at once.
  func setAngle(_ angle: CGFloat, motion: Motion?) {
    self.angle = angle
    turns += 1
    guard let motion, window != nil else {
      redraw()
      return
    }
    // From where the glyph shows, which is part of the way through a turn
    // it reverses.
    let shown = (glyph.presentation()?.value(forKeyPath: "transform.rotation.z") as? NSNumber).map {
      CGFloat($0.doubleValue)
    } ?? 0
    let end = angle - drawnAngle
    // The drawing it starts from turns, and gives way to the one it ends at.
    let turn = turns
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.turns == turn else { return }
        self.redraw()
      }
    }
    // The angle turns, not the matrix, which would shrink the glyph on the
    // way. In the view's flipped layers, Core Animation's angles run
    // clockwise as they're seen.
    let keyPath = "transform.rotation.z"
    let animation: CABasicAnimation
    switch motion {
    case .eased(let duration):
      animation = CABasicAnimation(keyPath: keyPath)
      animation.duration = duration
      animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    case .spring(let curve):
      animation = CASpringAnimation(keyPath: keyPath, curve: curve)
    }
    animation.fromValue = shown
    animation.toValue = end
    animation.fillMode = .both
    animation.isRemovedOnCompletion = false
    glyph.add(animation, forKey: Self.turnKey)
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    redraw()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    redraw()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    redraw()
  }

  /// Draws the glyph in a new colour, at the angle its layer already has: a
  /// turn under way goes on.
  private func recolor() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    glyph.contents = drawing(at: drawnAngle, scale: glyph.contentsScale)
    CATransaction.commit()
  }

  /// Draws the glyph at its angle: in the middle, as `SymbolDrawing` places a
  /// symbol, turned.
  private func redraw() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    glyph.removeAnimation(forKey: Self.turnKey)
    glyph.transform = CATransform3DIdentity
    glyph.frame = bounds
    let scale = window?.backingScaleFactor ?? 2
    glyph.contentsScale = scale
    glyph.contents = drawing(at: angle, scale: scale)
    drawnAngle = angle
    CATransaction.commit()
  }

  /// The view's bitmap, with the glyph turned to `angle` about its middle.
  private func drawing(at angle: CGFloat, scale: CGFloat) -> CGImage? {
    guard let image, bounds.width > 0, bounds.height > 0 else { return nil }
    let width = Int((bounds.width * scale).rounded(.up)), height = Int((bounds.height * scale).rounded(.up))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    // Down from the top, as the view runs.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    let frame = SymbolDrawing.rect(of: image, centredIn: bounds, scale: scale)
    let previous = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      context.translateBy(x: frame.midX, y: frame.midY)
      context.rotate(by: angle)
      let rect = CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height)
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      tint.setFill()
      rect.insetBy(dx: -frame.width, dy: -frame.height).fill(using: .sourceIn)
      context.endTransparencyLayer()
    }
    NSGraphicsContext.current = previous
    return context.makeImage()
  }
}
