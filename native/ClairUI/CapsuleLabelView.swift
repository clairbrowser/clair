// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One line of text in a capsule over the page: the link status and the
/// toast (migrate-window-to-appkit D15). VoiceOver reads it as a static text
/// whose value is the text. The text is truncated in its middle, so a long
/// address keeps its host and its end.
final class CapsuleLabelView: ElementView {
  enum Metrics {
    static let horizontalPadding: CGFloat = 12
    static let verticalPadding: CGFloat = 6
    static let borderWidth: CGFloat = 1
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.12, 4, 1)
  }

  /// The link status's font, and the toast's.
  static let statusFont = NSFont.systemFont(ofSize: 12)
  static let toastFont = NSFont.systemFont(ofSize: 13, weight: .medium)

  var text: String {
    didSet {
      guard text != oldValue else { return }
      label.stringValue = text
      setAccessibilityValue(text)
      // Content and frame change in the same turn, so no frame is drawn at
      // the old size.
      superview?.needsLayout = true
      needsLayout = true
    }
  }
  private let font: NSFont
  /// The fill, the hairline over it and the text, each with a shadow of its
  /// own: SwiftUI's shadow fell from every part of the capsule, as nothing
  /// flattened it first, so the hairline's and the text's shade the fill.
  private let fill = CALayer()
  private let stroke = CALayer()
  let label: TextLabel

  init(text: String, font: NSFont, identifier: String) {
    self.text = text
    self.font = font
    label = TextLabel(text, font: font, color: .labelColor)
    super.init(.staticText, identifier: identifier)
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [fill, stroke] {
      shape.cornerCurve = .continuous
      Self.castShadow(shape)
      layer?.addSublayer(shape)
    }
    stroke.borderWidth = Metrics.borderWidth
    label.lineBreakMode = .byTruncatingMiddle
    label.setAccessibilityElement(false)
    label.wantsLayer = true
    addSubview(label)
    if let textLayer = label.layer { Self.castShadow(textLayer) }
    setAccessibilityValue(text)
    updateColors()
  }

  private static func castShadow(_ layer: CALayer) {
    layer.shadowColor = NSColor.black.cgColor
    layer.shadowOpacity = Metrics.shadow.opacity
    layer.shadowRadius = Metrics.shadow.radius
    layer.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
  }

  /// The capsule's size: the text and its padding, at most `maxWidth` wide,
  /// where the text is truncated.
  func size(maxWidth: CGFloat) -> CGSize {
    let text = TextSize.of(text, font: font, scale: window?.backingScaleFactor ?? 2)
    return CGSize(
      width: min(text.width + 2 * Metrics.horizontalPadding, maxWidth), height: text.height + 2 * Metrics.verticalPadding)
  }

  /// How far above and below the capsule a click is still its: the toast's
  /// hosting view on `main` reached 20 pt beyond it each way.
  var clickOutset: CGFloat = 0

  /// The capsule takes the clicks on it, and does nothing with them, so the
  /// page under it doesn't get them, as on `main` (migrate-window-to-appkit
  /// D15, as built).
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden else { return nil }
    return frame.insetBy(dx: 0, dy: -clickOutset).contains(point) ? self : nil
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func mouseDown(with event: NSEvent) {}

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      fill.backgroundColor = OverlayStyle.backgroundColor.cgColor
      stroke.borderColor = NSColor.labelColor.faded(by: 0.1).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for shape in [fill, stroke] {
      shape.frame = bounds
      shape.cornerRadius = bounds.height / 2
    }
    // The hairline's and the text's shadows follow their own shapes.
    fill.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: bounds.height / 2)
    CATransaction.commit()
    // The text 12 pt in and in the middle of the capsule's height, on the
    // capsule's own pixels, as SwiftUI placed it in its hosting view.
    let scale = window?.backingScaleFactor ?? 2
    let textHeight = label.intrinsicContentSize.height
    label.frame = CGRect(
      x: Metrics.horizontalPadding, y: (((bounds.height - textHeight) / 2) * scale).rounded() / scale,
      width: max(0, bounds.width - 2 * Metrics.horizontalPadding), height: textHeight)
  }
}
