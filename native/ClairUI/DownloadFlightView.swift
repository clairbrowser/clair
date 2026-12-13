// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A download's glyph on its way to the downloads button
/// (add-download-animation D3): the circled arrow in the accent colour on a
/// white disc with a soft accent glow, drawn once at its largest, then moved,
/// scaled, squeezed, turned and faded by its layer's animations along a
/// `DownloadFlight`, and taken out of the window as they end.
///
/// It sits in `WindowOverlaysView`, above the page and the sidebar, pinned to
/// its top-left corner at its own size: where it shows is its animation's
/// transform (adopt-idiomatic-appkit-window D6, rule 7). It takes no clicks
/// and isn't an accessibility element: the downloads button says what it
/// says.
final class DownloadFlightView: NSView {
  private typealias M = Metrics.DownloadFlight

  /// The view's side: the glyph at its largest, with room for its glow.
  static let side = M.topSize + 2 * M.glowMargin
  /// The flight's animations, under this key on the view's layer.
  static let animationKey = "clair.downloadFlight"

  /// Called once the flight has ended and the view has left the window.
  var onFinish: (() -> Void)?

  init() {
    super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
    wantsLayer = true
    // Drawn once: the animations only transform it.
    layerContentsRedrawPolicy = .onSetNeedsDisplay
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }
  /// A click under the glyph is the page's.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard
      let image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: M.topSize, weight: Metrics.Footer.glyphWeight)),
      let context = NSGraphicsContext.current?.cgContext
    else { return }
    let scale = window?.backingScaleFactor ?? 2
    let accent = NSColor.controlAccentColor
    let rect = SymbolDrawing.rect(of: image, centredIn: bounds, scale: scale)
    // The white inside the ring, just within it, and the glow around it.
    let diameter = image.alignmentRect.width - 2
    let disc = CGRect(
      x: rect.minX + image.alignmentRect.midX - diameter / 2, y: rect.midY - diameter / 2, width: diameter,
      height: diameter)
    NSGraphicsContext.saveGraphicsState()
    let glow = NSShadow()
    glow.shadowColor = accent.withAlphaComponent(M.glowOpacity)
    glow.shadowBlurRadius = M.glowBlur
    glow.shadowOffset = .zero
    glow.set()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: disc).fill()
    NSGraphicsContext.restoreGraphicsState()
    SymbolDrawing.draw(image, color: accent, in: rect, scale: scale, context: context)
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsDisplay = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  // MARK: The flight

  /// Flies along `flight`, whose points are in window coordinates, and
  /// leaves the window as it lands. The view must be in its overlays, at its
  /// top-left corner.
  func fly(_ flight: DownloadFlight) {
    guard let layer, let superview else { return }
    // Hidden once the animations end, until it's out of the window.
    alphaValue = 0
    let times = (0...M.steps).map { CGFloat($0) / CGFloat(M.steps) }
    let transform = CAKeyframeAnimation(keyPath: "transform")
    transform.values = times.map { t in
      NSValue(caTransform3D: self.transform(of: flight, at: t, in: superview))
    }
    let opacity = CAKeyframeAnimation(keyPath: "opacity")
    opacity.values = times.map { flight.opacity(at: $0) }
    let group = CAAnimationGroup()
    group.animations = [transform, opacity]
    for animation in [transform, opacity, group] {
      animation.duration = M.duration
    }
    for keyframes in [transform, opacity] {
      keyframes.keyTimes = times.map { NSNumber(value: Double($0)) }
      keyframes.calculationMode = .linear
    }
    // Linear in time: the toss's own shape slows it at the top and speeds it
    // into the button (D4).
    group.timingFunction = CAMediaTimingFunction(name: .linear)
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in MainActor.assumeIsolated { self?.finish() } }
    layer.add(group, forKey: Self.animationKey)
    CATransaction.commit()
  }

  /// The layer's transform at progress `t`, in its overlays' flipped
  /// coordinates: about the glyph's centre, squeezed, scaled and turned, then
  /// moved to the path's point. The layer's anchor is its top-left corner,
  /// at the overlays' (0, 0).
  private func transform(of flight: DownloadFlight, at t: CGFloat, in overlays: NSView) -> CATransform3D {
    let centre = CGPoint(x: Self.side / 2, y: Self.side / 2)
    let point = overlays.convert(flight.position(at: t), from: nil)
    let scale = flight.size(at: t) / M.topSize
    // Window coordinates turn anticlockwise; the flipped overlays turn
    // clockwise for a positive angle.
    let angle = -flight.turn(at: t) * .pi / 180
    var transform = CATransform3DMakeTranslation(-centre.x, -centre.y, 0)
    transform = CATransform3DConcat(transform, CATransform3DMakeScale(scale * flight.squeeze(at: t), scale, 1))
    transform = CATransform3DConcat(transform, CATransform3DMakeRotation(angle, 0, 0, 1))
    return CATransform3DConcat(transform, CATransform3DMakeTranslation(point.x, point.y, 0))
  }

  /// The flight has ended: out of the window, once, whichever of its
  /// animations' completion and its controller's wait comes first.
  func finish() {
    guard superview != nil else { return }
    removeFromSuperview()
    onFinish?()
    onFinish = nil
  }
}
