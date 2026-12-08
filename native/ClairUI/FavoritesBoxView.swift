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
final class FavoritesBoxView: ElementView {
  /// The box as drawn, 8 pt below the URL field and 30 pt above the Space
  /// name's centre, as in Arc. It grows when its title and message need
  /// more lines than English's, in a longer language or a narrow sidebar.
  static let minimumHeight: CGFloat = 94
  static let topInset: CGFloat = 8
  static let bottomInset: CGFloat = 11.5
  /// The room under the message when the box grows: English's two lines
  /// leave Arc's 94 pt at the default width.
  static let bottomPadding: CGFloat = 11
  static let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
  static let messageFont = NSFont.systemFont(ofSize: 12)

  /// The box's height `width` wide: Arc's, or as tall as its title and
  /// message need on all their lines.
  static func height(width: CGFloat) -> CGFloat {
    let room = max(0, width - 2 * horizontalPadding)
    let needed =
      starTop + starSize + titleGap + textHeight(title, font: titleFont, width: room) + messageGap
      + textHeight(message, font: messageFont, width: room) + bottomPadding
    return max(minimumHeight, (needed * 2).rounded(.up) / 2)
  }

  /// The room the box takes in the sidebar `width` wide, with its insets.
  static func sectionHeight(width: CGFloat) -> CGFloat { topInset + height(width: width) + bottomInset }

  /// The height of `string` wrapped in `width`, as `CentredText` measures it.
  private static func textHeight(_ string: String, font: NSFont, width: CGFloat) -> CGFloat {
    let height = NSAttributedString(string: string, attributes: [.font: font]).boundingRect(
      with: NSSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]
    ).height
    return (height * 2).rounded(.up) / 2
  }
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
  private let titleText = CentredText(
    FavoritesBoxView.title, font: FavoritesBoxView.titleFont, color: .labelColor, maxWidth: .greatestFiniteMagnitude)
  private let messageText = CentredText(
    FavoritesBoxView.message, font: FavoritesBoxView.messageFont, color: .secondaryLabelColor,
    maxWidth: .greatestFiniteMagnitude)
  private let dismiss: IconButtonView?

  init(isDropZone: Bool, onDismiss: @escaping () -> Void) {
    self.isDropZone = isDropZone
    if isDropZone {
      dismiss = nil
    } else {
      let button = IconButtonView(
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
    for view in [starCircle, star, titleText, messageText] as [NSView] { contents.addSubview(view) }
    addSubview(contents)
    addSubview(border)
    if let dismiss { addSubview(dismiss) }
    updateLook()
  }

  override var mouseDownCanMoveWindow: Bool { false }

  /// The box takes the clicks on it, which do nothing, but for its ×.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard frame.contains(point) else { return nil }
    return super.hitTest(point) ?? self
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

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    contents.frame = bounds
    border.frame = bounds
    let starFrame = NSRect(
      x: pixel((bounds.width - Self.starSize) / 2), y: Self.starTop, width: Self.starSize, height: Self.starSize)
    CATransaction.commit()
    starCircle.frame = starFrame
    star.frame = starFrame
    let room = max(0, bounds.width - 2 * Self.horizontalPadding)
    // On as many lines as they need: the box is as tall as they are.
    let titleSize = titleText.fittingSize(in: room)
    titleText.frame = NSRect(
      x: pixel((bounds.width - titleSize.width) / 2), y: starFrame.maxY + Self.titleGap, width: titleSize.width,
      height: titleSize.height)
    let messageTop = titleText.frame.maxY + Self.messageGap
    let messageSize = messageText.fittingSize(in: room, height: bounds.height - messageTop)
    messageText.frame = NSRect(
      x: pixel((bounds.width - messageSize.width) / 2), y: messageTop, width: messageSize.width,
      height: messageSize.height)
    dismiss?.frame = NSRect(
      x: bounds.width - Self.dismissInset - Self.dismissSize, y: Self.dismissInset, width: Self.dismissSize,
      height: Self.dismissSize)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  /// The box's contents, which take no clicks.
  private final class ContentsView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

/// The star in its accent circle, which VoiceOver reads as the symbol's
/// image, as SwiftUI's.
private final class StarElement: ElementView {
  private let symbol = SymbolView()

  init() {
    super.init(.image, identifier: "star.fill")
    symbol.show("star.fill", size: 8, weight: .bold)
    symbol.color = .white
    addSubview(symbol)
    // The system's own name for the symbol, as SwiftUI reads it.
    let name = symbol.image?.accessibilityDescription ?? ""
    setAccessibilityLabel(name.prefix(1).localizedUppercase + name.dropFirst())
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    symbol.place(in: bounds)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// The symbol's ink, as SwiftUI reports an image's frame.
  override func accessibilityFrame() -> NSRect {
    guard let window, let image = symbol.image else { return .zero }
    let scale = window.backingScaleFactor
    let drawn = SymbolView.frame(of: image, in: bounds, scale: scale)
    let ink = SymbolView.inkBox(of: image, scale: scale)
    return window.convertToScreen(convert(ink.offsetBy(dx: drawn.minX, dy: drawn.minY), to: nil))
  }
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

/// The box's border, 1 pt inside its edge, dashed as SwiftUI's
/// `strokeBorder` dashes it, or solid.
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
