// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One key of a shortcut, drawn as a key cap with a deeper bottom edge, in the
/// tooltip and the notice popup (migrate-window-to-appkit D15). In Dark Mode
/// the key stays light, with a deep glyph, as Arc's does. Its size is its
/// key's name's, at least a square face, and the name is centred on the face
/// by constraints (adopt-idiomatic-appkit-window D6).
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

  let key: String
  private let depthLayer = CALayer()
  private let faceLayer = CALayer()
  private let label: NSTextField

  init(key: String) {
    self.key = key
    label = NSTextField.label(key, font: Self.font, color: .clear, isElement: false, takesClicks: false)
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [depthLayer, faceLayer] {
      shape.cornerRadius = Self.cornerRadius
      shape.cornerCurve = .continuous
      layer?.addSublayer(shape)
    }
    faceLayer.borderWidth = 1
    // The name is whole: a key's name is a few characters at most.
    label.setContentCompressionResistancePriority(.required, for: .horizontal)
    addSubview(constrained: label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: centerXAnchor),
      label.centerYAnchor.constraint(equalTo: topAnchor, constant: Self.faceHeight / 2),
    ])
    setAccessibilityElement(false)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The face around the key's name, and the depth below it.
  override var intrinsicContentSize: NSSize {
    // A label's intrinsic size is its alignment rectangle's, its text's.
    let text = label.intrinsicContentSize.width
    let width = max(Self.minimumWidth, text + (key.count > 1 ? 2 * Self.padding : 0))
    return NSSize(width: width, height: Self.faceHeight + Self.depth)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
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

  /// The face and its depth are layers in the view's own bounds.
  override func layout() {
    super.layout()
    let face = CGRect(x: 0, y: 0, width: bounds.width, height: Self.faceHeight)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    faceLayer.frame = face
    depthLayer.frame = face.offsetBy(dx: 0, dy: Self.depth)
    CATransaction.commit()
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
