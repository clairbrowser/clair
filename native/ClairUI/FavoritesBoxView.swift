// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// The box where favorites go while a profile has none: a dashed accent
/// border on a light accent tint, a star, "Drag to add Favorites" and a
/// dismiss ×. As the drop zone a drag opens once the box is gone
/// (show-favorites-drop-zone D3), it has no ×, a fainter border and a faint
/// white fill, and under the drag a solid border and faded contents, as in
/// Arc (migrate-sidebar-to-appkit D19).
final class FavoritesBoxView: ElementView {
  /// The box as drawn, 8 pt below the URL field and 30 pt above the Space
  /// name's centre, as in Arc.
  static let height: CGFloat = 94
  static let topInset: CGFloat = 8
  static let bottomInset: CGFloat = 11.5
  /// The room the box takes in the sidebar, with its insets.
  static var sectionHeight: CGFloat { topInset + height + bottomInset }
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
  private let titleLabel = TextLabel(FavoritesBoxView.title, font: .systemFont(ofSize: 13, weight: .semibold), color: .labelColor)
  private let messageText = CentredText(
    FavoritesBoxView.message, font: .systemFont(ofSize: 12), color: .secondaryLabelColor,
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
    for view in [starCircle, star, titleLabel, messageText] as [NSView] { contents.addSubview(view) }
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
    let titleSize = titleLabel.intrinsicContentSize
    let titleWidth = min(titleSize.width, room)
    titleLabel.frame = NSRect(
      x: pixel((bounds.width - titleWidth) / 2), y: starFrame.maxY + Self.titleGap, width: titleWidth,
      height: titleSize.height)
    // In a narrow sidebar the message has room for two lines, and SwiftUI
    // cut it there.
    let messageTop = titleLabel.frame.maxY + Self.messageGap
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
    let ink = Self.inkBox(of: image, scale: scale)
    return window.convertToScreen(convert(ink.offsetBy(dx: drawn.minX, dy: drawn.minY), to: nil))
  }

  /// The part of `image` that has ink, from its top-leading corner, in whole
  /// pixels.
  static func inkBox(of image: NSImage, scale: CGFloat) -> CGRect {
    let width = Int((image.size.width * scale).rounded(.up)), height = Int((image.size.height * scale).rounded(.up))
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return CGRect(origin: .zero, size: image.size) }
    // In points before the context is made, so that it draws at `scale`.
    bitmap.size = image.size
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return CGRect(origin: .zero, size: image.size) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    var minX = width, maxX = -1, minY = height, maxY = -1
    for y in 0..<height {
      for x in 0..<width where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.02 {
        minX = min(minX, x)
        maxX = max(maxX, x)
        minY = min(minY, y)
        maxY = max(maxY, y)
      }
    }
    guard maxX >= minX, maxY >= minY else { return CGRect(origin: .zero, size: image.size) }
    return CGRect(
      x: CGFloat(minX) / scale, y: CGFloat(minY) / scale, width: CGFloat(maxX + 1 - minX) / scale,
      height: CGFloat(maxY + 1 - minY) / scale)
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
    let path = RoundedRectangle(cornerRadius: FavoritesBoxView.cornerRadius - 0.5, style: .continuous)
      .path(in: bounds.insetBy(dx: 0.5, dy: 0.5)).cgPath
    context.addPath(path)
    context.setLineWidth(1)
    if isDashed { context.setLineDash(phase: 0, lengths: [4, 3]) }
    context.setStrokeColor(color.cgColor)
    context.strokePath()
  }
}
