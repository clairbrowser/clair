// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One key of a shortcut, drawn as a key cap with a deeper bottom edge, in the
/// tooltip and the notice popup (migrate-window-to-appkit D15). In Dark Mode
/// the key stays light, with a deep glyph, as Arc's does.
final class KeyCapView: NSView {
  /// The key's face: at least 18 pt square, 4 pt each side of a key's name
  /// longer than one character.
  static let faceHeight: CGFloat = 18
  static let minimumWidth: CGFloat = 18
  static let padding: CGFloat = 4
  /// The key's depth, below its face.
  static let depth: CGFloat = 1.5
  static let cornerRadius: CGFloat = 5
  static let font = NSFont.systemFont(ofSize: 11, weight: .bold)

  /// The key cap's size, depth included, for the key named `key`.
  static func size(for key: String, scale: CGFloat = 2) -> CGSize {
    let text = TextSize.of(key, font: font, scale: scale)
    let width = max(minimumWidth, text.width + (key.count > 1 ? 2 * padding : 0))
    return CGSize(width: width, height: faceHeight + depth)
  }

  let key: String
  private let depthLayer = CALayer()
  private let faceLayer = CALayer()
  private let label: TextLabel

  init(key: String) {
    self.key = key
    label = TextLabel(key, font: Self.font, color: .clear)
    super.init(frame: CGRect(origin: .zero, size: Self.size(for: key)))
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [depthLayer, faceLayer] {
      shape.cornerRadius = Self.cornerRadius
      shape.cornerCurve = .continuous
      layer?.addSublayer(shape)
    }
    faceLayer.borderWidth = 1
    label.setAccessibilityElement(false)
    addSubview(label)
    setAccessibilityElement(false)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  /// Its size where a container places it by constraints, as the notice
  /// does: an island until the tooltip's phase (adopt-idiomatic-appkit-window
  /// D7), whose size function feeds it.
  override var intrinsicContentSize: NSSize { Self.size(for: key, scale: window?.backingScaleFactor ?? 2) }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    invalidateIntrinsicContentSize()
    needsLayout = true
  }

  /// The key's colours, for the appearance it's in.
  private func updateColors() {
    let accent = OverlayStyle.accentColor
    let isDark = effectiveAppearance.isDark
    label.textColor = accent.mix(with: .black, by: isDark ? 0.55 : 0.15)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      faceLayer.backgroundColor =
        (isDark ? NSColor.white.mix(with: accent, by: 0.14) : OverlayStyle.backgroundColor.mix(with: accent, by: 0.16))
        .cgColor
      faceLayer.borderColor = (isDark ? accent.mix(with: .white, by: 0.35) : accent.faded(by: 0.45)).cgColor
      depthLayer.backgroundColor = accent.faded(by: 0.6).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    let face = CGRect(x: 0, y: 0, width: bounds.width, height: Self.faceHeight)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    faceLayer.frame = face
    depthLayer.frame = face.offsetBy(dx: 0, dy: Self.depth)
    CATransaction.commit()
    // The key's name in the middle of its face, on whole pixels, so it stays
    // sharp: half a pixel goes back along the line.
    let text = label.intrinsicContentSize
    let placed = onPixels(
      CGRect(
        x: (face.width - text.width) / 2, y: (face.height - text.height) / 2, width: text.width, height: text.height))
    let scale = window?.backingScaleFactor ?? 2
    let exact = convert(CGPoint(x: (face.width - text.width) / 2, y: 0), to: nil).x * scale
    let back: CGFloat = exact - exact.rounded(.down) == 0.5 ? 1 / scale : 0
    label.frame = placed.offsetBy(dx: -back, dy: 0)
  }
}

/// The size of one line of text: its width rounded up to a whole pixel and
/// its height to a whole point, as `TextLabel` measures it.
enum TextSize {
  static func of(_ text: String, font: NSFont, scale: CGFloat = 2) -> CGSize {
    let size = NSAttributedString(string: text, attributes: [.font: font]).size()
    return CGSize(width: (size.width * scale).rounded(.up) / scale, height: size.height.rounded(.up))
  }
}

extension NSColor {
  /// `Color.opacity(_:)`: this colour, as it is in the appearance it's drawn
  /// in, with its alpha scaled.
  func faded(by opacity: CGFloat) -> NSColor {
    NSColor(name: nil) { appearance in
      var resolved = self
      appearance.performAsCurrentDrawingAppearance {
        resolved = self.usingColorSpace(.extendedSRGB) ?? self
      }
      return resolved.withAlphaComponent(resolved.alphaComponent * opacity)
    }
  }
}
