// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A raised button for a popover, as the four at the top of Arc's Site
/// Control Center: a rounded face lighter at its top, with a hairline round
/// it, and a symbol or a title in its middle. Under the pointer it lightens
/// and grows a little; a press changes nothing. On `IconButton`, drawing its
/// own face.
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
    static let titleFont = NSFont.systemFont(ofSize: 13)
    static let titlePadding: CGFloat = 12
    /// Between a symbol and the title after it.
    static let symbolGap: CGFloat = 6
    /// How much larger a tile is under the pointer, and how fast it grows.
    static let hoverScale: CGFloat = 1.02
    static let hoverDuration: TimeInterval = 0.1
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
    let image = NSImageView.symbol(symbol, size: Metrics.symbolSize, weight: .regular, color: PopoverButtonFill.content)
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
    showHover(isHovered)
  }

  /// Lights and grows the face under the pointer, or puts it back.
  func showHover(_ isHovered: Bool) {
    let isLit = isHovered && isEnabled
    face.show(lit: isLit, grown: isLit && !reducesMotion(), animated: window != nil && !reducesMotion())
  }
}

/// The button's colours, for the appearance they're drawn in.
enum PopoverButtonFill {
  private static func grey(_ dark: Int, _ light: Int) -> NSColor {
    NSColor(name: nil) { .sRGBGrey(CGFloat($0.isDark ? dark : light) / 255) }
  }
  /// The face, from its top to its bottom.
  static let face = [grey(0x36, 0xFD), grey(0x21, 0xED)]
  static let litFace = [grey(0x3C, 0xFF), grey(0x27, 0xF2)]
  /// The light along the inside of its top edge, gone by the middle.
  static let highlight = grey(0x69, 0xFF)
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

  /// The face's layers, in a view of their own under the content.
  private let surface = NSView()
  private let fill = CAGradientLayer()
  private let highlight = CAGradientLayer()
  private let highlightMask = CAShapeLayer()
  private let outline = CAShapeLayer()
  private(set) var isLit = false
  private(set) var isGrown = false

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

  /// Shows the face `lit` and `grown`, as under the pointer, or at rest.
  func show(lit: Bool, grown: Bool, animated: Bool) {
    if lit != isLit {
      isLit = lit
      let from = fill.presentation()?.colors ?? fill.colors
      updateColors()
      if animated { ease(fill, "colors", from: from, to: fill.colors) }
    }
    guard grown != isGrown, let layer else { return }
    isGrown = grown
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
    animation.duration = Metrics.hoverDuration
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
      fill.colors = (isLit ? PopoverButtonFill.litFace : PopoverButtonFill.face).map(\.cgColor)
      let light = PopoverButtonFill.highlight
      highlight.colors = [light.cgColor, light.withAlphaComponent(0).cgColor]
      outline.strokeColor = PopoverButtonFill.outline.cgColor
      CATransaction.commit()
    }
  }

  /// Scales what the face holds about its middle. A wide button's edges move
  /// out as far as a tile's, rather than in proportion.
  private func updateScale() {
    guard let layer else { return }
    let scale = isGrown ? Metrics.hoverScale : 1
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
