// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One line of text in a capsule over the page: the link status, a short
/// confirmation and a split's drop label. VoiceOver reads it as a static text whose value is the text. The
/// text is truncated in its middle, so a long address keeps its host and its
/// end.
///
/// Laid out by constraints: its size is its text's and the padding around it,
/// and in a room narrower than that, which the window gives it at
/// `.overlayFit`, the text is cut short first.
final class CapsuleLabelView: ElementView {
  enum Metrics {
    static let horizontalPadding: CGFloat = 12
    static let verticalPadding: CGFloat = 6
    static let borderWidth: CGFloat = 1
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.12, 4, 1)
  }

  /// The link status's font, and a confirmation's.
  static let statusFont = NSFont.systemFont(ofSize: 12)
  static let toastFont = NSFont.systemFont(ofSize: 13, weight: .medium)

  var text: String {
    get { shown.text }
    set { show(newValue) }
  }
  private var shown: (text: String, address: String?)
  /// The fill, the hairline over it and the text, each with a shadow of its
  /// own: the shadow falls from every part of the capsule, so the
  /// hairline's and the text's shade the fill.
  private let fill = CALayer()
  private let stroke = CALayer()
  let label: NSTextField

  init(text: String, font: NSFont, identifier: String) {
    shown = (text, nil)
    label = .label(text, font: font, color: .labelColor, isElement: false)
    super.init(.staticText, identifier: identifier)
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [fill, stroke] {
      shape.cornerCurve = .continuous
      shape.shadowColor = NSColor.black.cgColor
      shape.shadowOpacity = Metrics.shadow.opacity
      shape.shadowRadius = Metrics.shadow.radius
      shape.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
      layer?.addSublayer(shape)
    }
    stroke.borderWidth = Metrics.borderWidth
    label.lineBreakMode = .byTruncatingMiddle
    label.setContentCompressionResistancePriority(.overlayText, for: .horizontal)
    label.wantsLayer = true
    addSubview(constrained: label)
    // The text 12 pt in from each end, and the padding above and below it:
    // a label's alignment rectangle is its text's, 2 pt in from its frame.
    let inset = Metrics.horizontalPadding
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
      label.topAnchor.constraint(equalTo: topAnchor, constant: Metrics.verticalPadding),
      label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Metrics.verticalPadding),
    ])
    label.castShadow(
      opacity: CGFloat(Metrics.shadow.opacity), radius: Metrics.shadow.radius,
      offset: CGSize(width: 0, height: Metrics.shadow.y))
    setAccessibilityValue(text)
    updateColors()
  }

  /// Shows `text`; the words around `address` in it, such as "Open" and "in
  /// Peek", are dimmer than the address.
  func show(_ text: String, address: String? = nil) {
    guard shown != (text, address) else { return }
    shown = (text, address)
    if let address, text != address, let range = text.range(of: address) {
      let paragraph = NSMutableParagraphStyle()
      paragraph.lineBreakMode = label.lineBreakMode
      let words = NSMutableAttributedString(
        string: text,
        attributes: [
          .font: label.font as Any, .foregroundColor: OverlayStyle.secondaryColor, .paragraphStyle: paragraph,
        ])
      words.addAttribute(.foregroundColor, value: OverlayStyle.strongTextColor, range: NSRange(range, in: text))
      label.attributedStringValue = words
    } else {
      label.stringValue = text
    }
    setAccessibilityValue(text)
  }

  /// The capsule takes the clicks on it, and does nothing with them, so the
  /// page under it doesn't get them.
  override func hitTest(_ point: NSPoint) -> NSView? {
    !isHidden && frame.contains(point) ? self : nil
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

  /// The capsule's layers, in its own bounds.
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
  }
}
