// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The box where favorites go while a profile has none: a dashed accent
/// border on a light accent tint, a star, "Drag to add Favorites" and a
/// dismiss ×. As the drop zone a drag opens once the box is gone
/// (show-favorites-drop-zone D3), it has no ×, a fainter border and a faint
/// white fill, and under the drag a solid border and faded contents, as in
/// Arc (migrate-sidebar-to-appkit D19).
///
/// Laid out by constraints (adopt-idiomatic-appkit-window D6): the title and
/// the message wrap in the box's width, and the box grows taller than Arc's
/// when they need more lines, in a longer language or a narrow sidebar.
final class FavoritesBoxView: ElementView {
  /// The box as drawn, 8 pt below the URL field and 30 pt above the Space
  /// name's centre, as in Arc, at least.
  static let minimumHeight: CGFloat = 94
  static let topInset: CGFloat = 8
  static let bottomInset: CGFloat = 11.5
  /// The room under the message when the box grows: English's two lines
  /// leave Arc's 94 pt at the default width.
  static let bottomPadding: CGFloat = 11
  static let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
  static let messageFont = NSFont.systemFont(ofSize: 12)
  /// How far above the drop zone a drag still counts as over it, as in
  /// Arc, so the zone is targeted the moment it opens
  /// (migrate-sidebar-to-appkit D13).
  static let dropZoneOvershoot: CGFloat = 10
  static let cornerRadius: CGFloat = 12
  /// Arc's, measured: a 16 pt star 11.5 pt from the top, the title centred
  /// 42 pt down and the message's lines 15 pt apart.
  static let starSize: CGFloat = 16
  static let starTop: CGFloat = 11.5
  static let titleGap: CGFloat = 6.5
  static let messageGap: CGFloat = 3
  static let horizontalPadding: CGFloat = 16
  /// The ×: 22 pt, 4 pt in from the top-trailing corner.
  static let dismissSize: CGFloat = 22
  static let dismissInset: CGFloat = 4

  static let title = String(
    localized: "Drag to add Favorites", bundle: #bundle,
    comment: "Title of the box at the top of the sidebar while there are no Favorites.")
  static let message = String(
    localized: "Favorites keep your most used sites and apps close", bundle: #bundle,
    comment: "Message of the box at the top of the sidebar while there are no Favorites, below its title.")

  /// Where the box takes drops, in a box of `size`: the box itself, and as
  /// the drop zone, the overshoot above it too.
  static func dropArea(in size: CGSize, isDropZone: Bool) -> CGRect {
    let overshoot = isDropZone ? dropZoneOvershoot : 0
    return CGRect(x: 0, y: -overshoot, width: size.width, height: size.height + overshoot)
  }

  let isDropZone: Bool
  /// Whether a drag is over it.
  var isTargeted = false {
    didSet { if isTargeted != oldValue { updateLook() } }
  }
  /// Whether the window is key, which dims the ×.
  var isWindowKey = true {
    didSet { dismiss?.isWindowKey = isWindowKey }
  }

  private let fill = CALayer()
  private let border = BoxBorderView()
  /// What fades under a drag over the zone.
  private let contents = ContentsView()
  private let starCircle = CircleView()
  private let star = StarElement()
  private let titleText = FavoritesBoxView.text(FavoritesBoxView.title, font: FavoritesBoxView.titleFont, color: .labelColor)
  private let messageText = FavoritesBoxView.text(
    FavoritesBoxView.message, font: FavoritesBoxView.messageFont, color: .secondaryLabelColor)
  private let dismiss: IconButton?

  /// A centred line of text that wraps in the box, which VoiceOver reads as
  /// text. It gives way to the box's width rather than widen the sidebar
  /// (adopt-idiomatic-appkit-window D3), and wraps there in the next pass.
  private static func text(_ string: String, font: NSFont, color: NSColor) -> NSTextField {
    let text = NSTextField(wrappingLabelWithString: string)
    text.font = font
    text.textColor = color
    text.alignment = .center
    text.isSelectable = false
    text.setAccessibilityIdentifier("")
    text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    text.setContentHuggingPriority(.defaultLow, for: .horizontal)
    text.setContentCompressionResistancePriority(.required, for: .vertical)
    return text
  }

  init(isDropZone: Bool, onDismiss: @escaping () -> Void) {
    self.isDropZone = isDropZone
    if isDropZone {
      dismiss = nil
    } else {
      let button = IconButton(
        glyph: .symbol("xmark", size: 9, weight: .bold),
        size: NSSize(width: Self.dismissSize, height: Self.dismissSize))
      button.help = String(
        localized: "Dismiss", bundle: #bundle,
        comment: "Tooltip of the × button on the sidebar's Drag to add Favorites box. Hides the box.")
      button.setAccessibilityIdentifier("clair.favoritesHintDismiss")
      button.onClick = onDismiss
      dismiss = button
    }
    super.init(.group, identifier: isDropZone ? "clair.favoritesDropZone" : "clair.favoritesHint")
    wantsLayer = true
    fill.cornerRadius = Self.cornerRadius
    fill.cornerCurve = .continuous
    layer?.addSublayer(fill)
    contents.wantsLayer = true
    for view in [starCircle, star, titleText, messageText] as [NSView] { contents.addSubview(constrained: view) }
    addSubview(constrained: contents)
    addSubview(constrained: border)
    var constraints: [NSLayoutConstraint] = []
    for view in [contents, border] as [NSView] {
      constraints += [
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ]
    }
    for view in [starCircle, star] as [NSView] {
      constraints += [
        view.centerXAnchor.constraint(equalTo: centerXAnchor),
        view.topAnchor.constraint(equalTo: topAnchor, constant: Self.starTop),
        view.widthAnchor.constraint(equalToConstant: Self.starSize),
        view.heightAnchor.constraint(equalToConstant: Self.starSize),
      ]
    }
    // As tall as Arc's box, or as its title and message need on all their
    // lines.
    let short = heightAnchor.constraint(equalToConstant: Self.minimumHeight)
    short.priority = .defaultLow
    constraints += [
      titleText.topAnchor.constraint(equalTo: star.bottomAnchor, constant: Self.titleGap),
      messageText.topAnchor.constraint(equalTo: titleText.bottomAnchor, constant: Self.messageGap),
      heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumHeight),
      bottomAnchor.constraint(greaterThanOrEqualTo: messageText.bottomAnchor, constant: Self.bottomPadding), short,
    ]
    for text in [titleText, messageText] {
      constraints += [
        text.centerXAnchor.constraint(equalTo: centerXAnchor),
        text.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: Self.horizontalPadding),
        text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Self.horizontalPadding),
      ]
    }
    if let dismiss {
      addSubview(constrained: dismiss)
      constraints += [
        dismiss.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.dismissInset),
        dismiss.topAnchor.constraint(equalTo: topAnchor, constant: Self.dismissInset),
      ]
    }
    NSLayoutConstraint.activate(constraints)
    updateLook()
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The box takes the clicks on it, which do nothing, but for its ×.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard frame.contains(point) else { return nil }
    let hit = super.hitTest(point)
    return hit === dismiss ? hit : self
  }

  override func mouseDown(with event: NSEvent) {}

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateLook()
  }

  private func updateLook() {
    let fillColor: NSColor =
      isDropZone
      ? NSColor(white: 1, alpha: isTargeted ? 0.3 : 0.12) : .accent(opacity: isTargeted ? 0.16 : 0.08)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      fill.backgroundColor = fillColor.cgColor
      CATransaction.commit()
    }
    border.color = .accent(opacity: isDropZone ? 0.3 : 0.6)
    border.isDashed = !(isDropZone && isTargeted)
    // Arc fades the drop zone's contents to about half under the drag.
    contents.alphaValue = isDropZone && isTargeted ? 0.5 : 1
  }

  // MARK: Layout

  /// The fill in the box's bounds, and the text wrapping in its room, which
  /// takes another pass when the width changed.
  override func layout() {
    let room = max(0, bounds.width - 2 * Self.horizontalPadding)
    for text in [titleText, messageText] where text.preferredMaxLayoutWidth != room {
      text.preferredMaxLayoutWidth = room
    }
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
  }

  /// The box's contents, which take no clicks.
  private final class ContentsView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

/// The star in its accent circle, which VoiceOver reads as the symbol's
/// image, with the system's name for it.
private final class StarElement: ElementView {
  private let symbol = NSImageView.symbol("star.fill", size: 8, weight: .bold, color: .white)

  init() {
    super.init(.image, identifier: "star.fill")
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor), symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    // The system's own name for the symbol, with a capital.
    let name = NSImage(systemSymbolName: "star.fill", accessibilityDescription: nil)?.accessibilityDescription ?? ""
    setAccessibilityLabel(name.prefix(1).localizedUppercase + name.dropFirst())
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The accent circle behind the star.
private final class CircleView: NSView {
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.controlAccentColor.setFill()
    NSBezierPath(ovalIn: bounds).fill()
  }
}

/// The box's border, 1 pt inside its edge, dashed along a continuous
/// rounded rectangle, or solid.
private final class BoxBorderView: NSView {
  var color: NSColor = .clear {
    didSet { needsDisplay = true }
  }
  var isDashed = true {
    didSet { if isDashed != oldValue { needsDisplay = true } }
  }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    // Inset by half the line, as `strokeBorder` insets it, corners included.
    let path = CGPath.continuousRoundedRect(
      bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: FavoritesBoxView.cornerRadius - 0.5)
    context.addPath(path)
    context.setLineWidth(1)
    if isDashed { context.setLineDash(phase: 0, lengths: [4, 3]) }
    context.setStrokeColor(color.cgColor)
    context.strokePath()
  }
}
