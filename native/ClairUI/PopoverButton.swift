// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A raised button for a popover, as the four at the top of Arc's Site
/// Control Center: a rounded face lighter at its top, with a hairline round
/// it, and a symbol or a title in its middle. Under the pointer it lightens
/// and grows a little, and pressed it sinks: it darkens, shaded along its top,
/// and shrinks a little. On `IconButton`, drawing its own face.
///
/// One with a symbol is a 48 × 32 pt tile, four of which fill the Site
/// Control Center's width, and shows its name as a tooltip. One with a title
/// is as wide as the title needs, with a symbol before it or not, and takes the
/// room a row gives it.
final class PopoverButton: IconButton {
  /// Arc's sizes and motion, measured.
  enum Metrics {
    static let tile = NSSize(width: 48, height: 32)
    /// Between two of them.
    static let gap: CGFloat = 8
    static let cornerRadius: CGFloat = 7
    static let symbolSize: CGFloat = 15
    /// A symbol's before a title.
    static let titledSymbolSize: CGFloat = 13
    static let titleFont = NSFont.systemFont(ofSize: 13)
    static let titlePadding: CGFloat = 12
    /// Between a symbol and the title after it.
    static let symbolGap: CGFloat = 6
    /// A tile's size under the pointer and pressed, and how fast it changes.
    static let hoverScale: CGFloat = 1.02
    static let pressedScale: CGFloat = 0.97
    static let changeDuration: TimeInterval = 0.1
  }

  let face: PopoverButtonFace
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// A tile with the symbol `symbol`, named `help`.
  init(symbol: String, help: String) {
    let image = NSImageView.symbol(symbol, size: Metrics.symbolSize, weight: .regular, color: PopoverButtonFill.content)
    face = PopoverButtonFace(content: image)
    super.init(glyph: .view(face), size: Metrics.tile)
    self.help = help
    setUp()
  }

  /// A button as wide as `title` needs, or as its row is.
  init(title: String) {
    let label = NSTextField.label(
      title, font: Metrics.titleFont, color: PopoverButtonFill.content, isElement: false, takesClicks: false)
    face = PopoverButtonFace(content: label, padding: Metrics.titlePadding)
    let width = label.intrinsicContentSize.width.rounded(.up) + 2 * Metrics.titlePadding
    super.init(glyph: .view(face), size: NSSize(width: width, height: Metrics.tile.height))
    help = title
    showsTooltip = false
    setContentHuggingPriority(.init(1), for: .horizontal)
    setUp()
  }

  /// A button with the symbol `symbol` before `title`, the two together in
  /// its middle, as wide as they need, or as its row is.
  init(symbol: String, title: String) {
    let image = NSImageView.symbol(
      symbol, size: Metrics.titledSymbolSize, weight: .regular, color: PopoverButtonFill.content)
    let label = NSTextField.label(
      title, font: Metrics.titleFont, color: PopoverButtonFill.content, isElement: false, takesClicks: false)
    let content = NSStackView(views: [image, label])
    content.orientation = .horizontal
    content.alignment = .centerY
    content.spacing = Metrics.symbolGap
    face = PopoverButtonFace(content: content, padding: Metrics.titlePadding)
    let width =
      (image.intrinsicContentSize.width + Metrics.symbolGap + label.intrinsicContentSize.width).rounded(.up)
      + 2 * Metrics.titlePadding
    super.init(glyph: .view(face), size: NSSize(width: width, height: Metrics.tile.height))
    help = title
    showsTooltip = false
    setContentHuggingPriority(.init(1), for: .horizontal)
    setUp()
  }

  private func setUp() {
    hasHoverBackground = false
    showsPress = false
    cornerRadius = Metrics.cornerRadius
    // Its hairline grows past its edge.
    for view in [self, face] as [NSView] { view.clipsToBounds = false }
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    updateFace(isHovered: isHovered)
  }

  override func pressChanged() { updateFace(isHovered: hover.isHovered) }

  /// Shows the face pressed, under the pointer or at rest.
  func updateFace(isHovered: Bool) {
    let look: PopoverButtonFace.Look = !isEnabled ? .rest : isPressed ? .pressed : isHovered ? .hovered : .rest
    face.show(look, scales: !reducesMotion(), animated: window != nil && !reducesMotion())
  }
}

/// The button's colours, for the appearance they're drawn in.
enum PopoverButtonFill {
  private static func grey(_ dark: Int, _ light: Int) -> NSColor {
    NSColor(name: nil) { .sRGBGrey(CGFloat($0.isDark ? dark : light) / 255) }
  }
  /// The face, from its top to its bottom.
  static let face = [grey(0x36, 0xFD), grey(0x21, 0xED)]
  static let hoveredFace = [grey(0x3C, 0xFF), grey(0x27, 0xF2)]
  /// Darker at its top, as a face pushed in under its edge.
  static let pressedFace = [grey(0x1A, 0xD6), grey(0x20, 0xE0)]
  /// The light along the inside of its top edge, gone by the middle, and the
  /// shade there while it's pressed.
  static let highlight = grey(0x69, 0xFF)
  static let pressedShade = NSColor(name: nil) { .sRGBGrey(0, alpha: $0.isDark ? 0.5 : 0.16) }
  static let outline = NSColor(name: nil) {
    $0.isDark ? NSColor(srgbRed: 0x14 / 255, green: 0x11 / 255, blue: 0x15 / 255, alpha: 1) : .sRGBGrey(0, alpha: 0.31)
  }
  /// The symbol or the title.
  static let content = NSColor(name: nil) {
    $0.isDark ? .sRGBGrey(0xDC / 255) : NSColor(srgbRed: 0x23 / 255, green: 0x23 / 255, blue: 0x25 / 255, alpha: 1)
  }
}

/// What a `PopoverButton` draws: its face, and its symbol or title over it.
final class PopoverButtonFace: NSView {
  private typealias Metrics = PopoverButton.Metrics

  enum Look { case rest, hovered, pressed }

  /// The face's layers, in a view of their own under the content.
  private let surface = NSView()
  private let fill = CAGradientLayer()
  private let highlight = CAGradientLayer()
  private let highlightMask = CAShapeLayer()
  private let outline = CAShapeLayer()
  private(set) var look = Look.rest
  /// How large it's drawn, by its look, or 1 with Reduce Motion.
  private(set) var scale: CGFloat = 1

  /// - Parameter padding: the least room on each side of `content`, which a
  ///   title is cut short for, but a symbol isn't squeezed for.
  init(content: NSView, padding: CGFloat = 0) {
    super.init(frame: .zero)
    wantsLayer = true
    surface.wantsLayer = true
    fill.cornerRadius = Metrics.cornerRadius
    fill.cornerCurve = .continuous
    fill.masksToBounds = true
    highlightMask.fillColor = nil
    highlightMask.strokeColor = .black
    highlightMask.lineWidth = 1
    highlight.mask = highlightMask
    outline.fillColor = nil
    outline.lineWidth = 0.5
    for layer in [fill, highlight, outline] { surface.layer?.addSublayer(layer) }
    addSubview(constrained: surface)
    addSubview(constrained: content)
    let padded = content.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * padding)
    padded.priority = .defaultHigh
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: leadingAnchor), surface.trailingAnchor.constraint(equalTo: trailingAnchor),
      surface.topAnchor.constraint(equalTo: topAnchor), surface.bottomAnchor.constraint(equalTo: bottomAnchor),
      content.centerXAnchor.constraint(equalTo: centerXAnchor), content.centerYAnchor.constraint(equalTo: centerYAnchor),
      content.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor), padded,
    ])
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the face as `look` has it, at its size too if it `scales`.
  func show(_ look: Look, scales: Bool, animated: Bool) {
    if look != self.look {
      self.look = look
      let layers = [fill, highlight]
      let from = layers.map { $0.presentation()?.colors ?? $0.colors }
      updateColors()
      if animated {
        for (layer, from) in zip(layers, from) { ease(layer, "colors", from: from, to: layer.colors) }
      }
    }
    let scale: CGFloat =
      switch look {
      case .hovered where scales: Metrics.hoverScale
      case .pressed where scales: Metrics.pressedScale
      default: 1
      }
    guard scale != self.scale, let layer else { return }
    self.scale = scale
    let from = layer.presentation()?.sublayerTransform ?? layer.sublayerTransform
    updateScale()
    if animated {
      ease(
        layer, "sublayerTransform", from: NSValue(caTransform3D: from),
        to: NSValue(caTransform3D: layer.sublayerTransform))
    }
  }

  private func ease(_ layer: CALayer, _ key: String, from: Any?, to: Any?) {
    let animation = CABasicAnimation(keyPath: key)
    animation.fromValue = from
    animation.toValue = to
    animation.duration = Metrics.changeDuration
    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
    layer.add(animation, forKey: key)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      let face =
        switch look {
        case .rest: PopoverButtonFill.face
        case .hovered: PopoverButtonFill.hoveredFace
        case .pressed: PopoverButtonFill.pressedFace
        }
      fill.colors = face.map(\.cgColor)
      let light = look == .pressed ? PopoverButtonFill.pressedShade : PopoverButtonFill.highlight
      highlight.colors = [light.cgColor, light.withAlphaComponent(0).cgColor]
      outline.strokeColor = PopoverButtonFill.outline.cgColor
      CATransaction.commit()
    }
  }

  /// Scales what the face holds about its middle. A wide button's edges move
  /// out as far as a tile's, rather than in proportion.
  private func updateScale() {
    guard let layer else { return }
    let across = 1 + (scale - 1) * Metrics.tile.width / max(bounds.width, Metrics.tile.width)
    // From the layer's anchor point, which AppKit keeps.
    let middle = CGPoint(
      x: (0.5 - layer.anchorPoint.x) * bounds.width, y: (0.5 - layer.anchorPoint.y) * bounds.height)
    var transform = CATransform3DMakeTranslation((1 - across) * middle.x, (1 - scale) * middle.y, 0)
    transform = CATransform3DScale(transform, across, scale, 1)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.sublayerTransform = scale == 1 ? CATransform3DIdentity : transform
    CATransaction.commit()
  }

  /// The face's layers, in its own bounds.
  override func layout() {
    super.layout()
    let isFlipped = surface.layer?.contentsAreFlipped() ?? false
    let top = CGPoint(x: 0.5, y: isFlipped ? 0 : 1), bottom = CGPoint(x: 0.5, y: isFlipped ? 1 : 0)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for layer in [fill, highlight, outline, highlightMask] { layer.frame = bounds }
    fill.startPoint = top
    fill.endPoint = bottom
    highlight.startPoint = top
    highlight.endPoint = CGPoint(x: 0.5, y: 0.5)
    let radius = Metrics.cornerRadius
    highlightMask.path = CGPath.continuousRoundedRect(bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius - 0.5)
    outline.path = CGPath.continuousRoundedRect(bounds, cornerRadius: radius)
    CATransaction.commit()
    updateScale()
  }
}
