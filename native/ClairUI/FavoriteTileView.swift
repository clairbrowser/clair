// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// One favorite's tile (favorites spec, design D11; migrate-sidebar-to-appkit
/// D19): its icon centred on a tinted tile, white with a ring in the icon's
/// colour while the window shows it, and its Peek's favicon as a badge. A
/// favorited split's tile has a segment per page, a thin line between them,
/// and a ring blending from one page's colour to the other's
/// (add-split-view, "The favorite split tile").
///
/// A click opens it, a right-click opens its menu (a split's, the page's
/// under the pointer), and a drag moves it, which `FavoritesView` starts.
final class FavoriteTileView: ElementView {
  /// One page of the tile: a favorite's, or a pane of a favorited split.
  struct Page {
    let title: String
    let icon: NSImage?
    let menu: () -> [MenuBuilder.Entry]
  }

  struct Content {
    let id: String
    /// One page, or a split's two.
    let pages: [Page]
    let isSelected: Bool
    /// Whether its page loads without an icon yet, which shows a spinner.
    let isLoading: Bool
    let peek: (any ClairTab)?
    /// What a drag of it carries.
    let dragItem: SidebarDragItem
    let open: () -> Void

    var isSplit: Bool { pages.count > 1 }
  }

  /// The lifted tile's shadow, as SwiftUI drew `shadow(color: .black.opacity(
  /// 0.18), radius: 3, y: 1)` in an image: its offset and blur in the image's
  /// pixels, as measured. And the room around the tile for it.
  static let liftedShadow: (opacity: CGFloat, blur: CGFloat, y: CGFloat) = (0.18, 6.5, 1)
  static let liftedPadding: CGFloat = 4
  /// How far the line between a split's segments stops short of the tile's
  /// top and bottom.
  static let dividerInset: CGFloat = 10
  static let ringWidth: CGFloat = 2
  /// The Peek badge, three quarters of a row's, its centre 6 pt in from the
  /// tile's top-trailing corner.
  static let badgeScale: CGFloat = 0.75
  static let badgeInset: CGFloat = 6

  private(set) var content: Content?
  /// Starts a drag of the tile from a press that moved.
  var onDrag: ((FavoriteTileView, NSEvent) -> Void)?

  private let fill = CALayer()
  private let ring = RingView()
  private var icons: [PageIconView] = []
  private var dividers: [NSView] = []
  private var chips: [ChipElement] = []
  private let badge = PeekBadgeView()
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateFill(animated: true) }
  /// Where the press that may click or drag began, in the window.
  private var pressStart: NSPoint?

  init() {
    super.init(.button, identifier: "clair.favoriteTile")
    wantsLayer = true
    layer?.masksToBounds = false
    fill.cornerRadius = Metrics.FavoriteTile.cornerRadius
    fill.cornerCurve = .continuous
    layer?.addSublayer(fill)
    ring.isHidden = true
    addSubview(ring)
    badge.isHidden = true
    badge.wantsLayer = true
    addSubview(badge)
  }

  // MARK: What it shows

  func show(_ content: Content) {
    self.content = content
    setAccessibilityIdentifier(content.isSplit ? "clair.favoriteSplitTile" : "clair.favoriteTile")
    setAccessibilityLabel(content.pages.map(\.title).joined(separator: ", "))
    setAccessibilitySelected(content.isSelected)
    onAccessibilityPress = content.open
    showPages(content)
    ring.colors = content.isSelected ? content.pages.map { IconColor.ring(of: $0.icon) } : []
    ring.isHidden = !content.isSelected
    badge.isHidden = content.peek == nil
    if let peek = content.peek { badge.show(peek) }
    updateFill(animated: false)
    needsLayout = true
  }

  private func showPages(_ content: Content) {
    let count = content.pages.count
    while icons.count < count {
      let icon = PageIconView()
      icon.faviconSize = Metrics.FavoriteTile.iconSize
      addSubview(icon, positioned: .below, relativeTo: ring)
      icons.append(icon)
    }
    while icons.count > count { icons.removeLast().removeFromSuperview() }
    for (icon, page) in zip(icons, content.pages) {
      icon.icon = .pin(
        page.icon, isLoading: content.isLoading && !content.isSplit, size: Metrics.FavoriteTile.iconSize)
    }
    while dividers.count < count - 1 {
      let divider = DividerView()
      addSubview(divider, positioned: .below, relativeTo: ring)
      dividers.append(divider)
    }
    while dividers.count > max(count - 1, 0) { dividers.removeLast().removeFromSuperview() }
    // A split's pages are elements of their own, each with its menu.
    let chipCount = content.isSplit ? count : 0
    while chips.count < chipCount {
      let chip = ChipElement(identifier: "clair.splitChip.\(chips.count)")
      addSubview(chip)
      chips.append(chip)
    }
    while chips.count > chipCount { chips.removeLast().removeFromSuperview() }
    for (chip, page) in zip(chips, content.pages) { chip.setAccessibilityLabel(page.title) }
  }

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateFill(animated: false)
  }

  /// The tile's tint, white while shown, darker under the pointer; the hover
  /// fades as SwiftUI's did.
  private func updateFill(animated: Bool) {
    let color = PinFill.tileColor(hovered: hover.isHovered, selected: content?.isSelected ?? false)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      if animated {
        CATransaction.setAnimationDuration(IconButtonView.hoverFade)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
      } else {
        CATransaction.setDisableActions(true)
      }
      fill.backgroundColor = color.cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
    ring.frame = bounds
    let pixels = pixelGrid()
    let segments = laidOutSegments(pixels)
    for (icon, segment) in zip(icons, segments.laidOut) {
      let size = icon.contentSize
      icon.frame = NSRect(
        x: pixels.x(segment.midX - size.width / 2), y: pixels.y(segment.midY - size.height / 2), width: size.width,
        height: size.height)
    }
    for (chip, segment) in zip(chips, segments.drawn) { chip.frame = segment }
    for (index, divider) in dividers.enumerated() {
      let minX = segments.drawn[index].maxX, maxX = segments.drawn[index + 1].minX
      divider.frame = NSRect(
        x: minX, y: Self.dividerInset, width: maxX - minX, height: max(0, bounds.height - 2 * Self.dividerInset))
    }
    // A row's badge, drawn smaller about its middle, as SwiftUI's
    // `scaleEffect` drew it.
    let size = Metrics.PeekBadge.size
    badge.frame = NSRect(
      x: bounds.maxX + Self.badgeInset - size, y: -Self.badgeInset, width: size, height: size)
    if let layer = badge.layer {
      layer.sublayerTransform = layer.scaling(Self.badgeScale, about: NSPoint(x: size / 2, y: size / 2))
    }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  /// Where the tile was laid out before it was put on whole pixels, which
  /// `FavoritesView` says: SwiftUI places what's inside a view from there.
  var layoutFrame: CGRect?

  /// Rounds a point of the tile as SwiftUI does: the position as laid out,
  /// from the window's top-leading corner, to the nearest pixel, half a pixel
  /// going down or to the trailing side.
  private func pixelGrid() -> (x: (CGFloat) -> CGFloat, y: (CGFloat) -> CGFloat) {
    let scale = window?.backingScaleFactor ?? 2
    let corner = convert(NSPoint.zero, to: nil)
    let top = (window?.frame.height ?? 0) - corner.y
    return ({ Self.onPixel($0, offset: corner.x, scale: scale) }, { Self.onPixel($0, offset: top, scale: scale) })
  }

  /// The pages' segments as laid out, from the tile's drawn corner, and as
  /// drawn, on whole pixels.
  private func laidOutSegments(_ pixels: (x: (CGFloat) -> CGFloat, y: (CGFloat) -> CGFloat))
    -> (laidOut: [CGRect], drawn: [CGRect])
  {
    let laidOut = layoutFrame.map {
      CGRect(x: $0.minX - frame.minX, y: $0.minY - frame.minY, width: $0.width, height: $0.height)
    } ?? bounds
    let segments = Self.segments(count: icons.count, in: laidOut)
    let drawn = segments.map { segment in
      CGRect(
        x: pixels.x(segment.minX), y: bounds.minY, width: pixels.x(segment.maxX) - pixels.x(segment.minX),
        height: bounds.height)
    }
    return (segments, drawn)
  }

  /// Each page's share of a tile `bounds` wide, with a 1 pt line between
  /// them.
  static func segments(count: Int, in bounds: CGRect) -> [CGRect] {
    guard count > 1 else { return [bounds] }
    let width = (bounds.width - CGFloat(count - 1)) / CGFloat(count)
    return (0..<count).map { index in
      CGRect(x: bounds.minX + CGFloat(index) * (width + 1), y: bounds.minY, width: width, height: bounds.height)
    }
  }

  /// `value`, a coordinate `offset` from the window's top-leading corner, on
  /// the window's nearest pixel, as SwiftUI places views: half a pixel goes
  /// up the axis.
  static func onPixel(_ value: CGFloat, offset: CGFloat, scale: CGFloat) -> CGFloat {
    (((offset + value) * scale) + 0.5).rounded(.down) / scale - offset
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    needsLayout = true
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  /// Looks again at whether the pointer is over the tile, as after a drag.
  func updateHover() { hover.update() }

  // MARK: The mouse

  override var mouseDownCanMoveWindow: Bool { false }

  /// The click that brings the window forward opens the favorite too, as
  /// SwiftUI's tile did.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // In the superview's coordinates; the badge reaches outside the tile but
    // takes no clicks.
    frame.contains(point) ? self : nil
  }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      pressStart = nil
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
      return
    }
    pressStart = event.locationInWindow
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = pressStart,
      hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > TabListTable.dragThreshold
    else { return }
    pressStart = nil
    onDrag?(self, event)
  }

  override func mouseUp(with event: NSEvent) {
    guard pressStart != nil else { return }
    pressStart = nil
    if bounds.contains(convert(event.locationInWindow, from: nil)) { content?.open() }
  }

  /// A middle click does nothing, here or behind the tile.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  override func menu(for event: NSEvent) -> NSMenu? {
    guard let content else { return nil }
    let point = convert(event.locationInWindow, from: nil)
    let segments = laidOutSegments(pixelGrid()).drawn
    // A split's page is its segment, and the line goes with the trailing one.
    let index = min(segments.lastIndex { $0.minX - 1 <= point.x } ?? 0, content.pages.count - 1)
    return MenuBuilder.menu(content.pages[index].menu())
  }

  // MARK: Accessibility

  /// A split's two pages; a single favorite's tile is one element.
  override func accessibilityChildren() -> [Any]? { content?.isSplit == true ? chips : [] }

  // MARK: Images for drags

  /// The tile as it's drawn now, for a drag of it.
  func snapshot() -> NSImage? {
    guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
    cacheDisplay(in: bounds, to: bitmap)
    let image = NSImage(size: bounds.size)
    image.addRepresentation(bitmap)
    return image
  }

  /// The tile a dragged row or tile shows over the favorites, `size` large: a
  /// shown tile with each page's icon, lifted by a shadow, with room around
  /// it for the shadow.
  static func liftedImage(icons: [NSImage?], size: CGSize, scale: CGFloat, appearance: NSAppearance) -> NSImage {
    let padding = liftedPadding
    // Whole pixels, as SwiftUI's image was, so it isn't scaled as it's shown.
    let total = NSSize(
      width: ((size.width + 2 * padding) * scale).rounded(.up) / scale,
      height: ((size.height + 2 * padding) * scale).rounded(.up) / scale)
    return NSImage(size: total, flipped: true) { _ in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      appearance.performAsCurrentDrawingAppearance {
        let tile = CGRect(x: padding, y: padding, width: size.width, height: size.height)
        let path = RoundedRectangle(cornerRadius: Metrics.FavoriteTile.cornerRadius, style: .continuous)
          .path(in: tile).cgPath
        context.saveGState()
        let shadow = liftedShadow
        // Down the screen: the image is flipped, its context isn't.
        context.setShadow(
          offset: CGSize(width: 0, height: -shadow.y), blur: shadow.blur,
          color: NSColor.black.withAlphaComponent(shadow.opacity).cgColor)
        context.addPath(path)
        context.setFillColor(PinFill.tileColor(hovered: false, selected: true).cgColor)
        context.fillPath()
        context.restoreGState()
        let scale = context.ctm.a > 0 ? context.ctm.a : 2
        for (index, segment) in segments(count: icons.count, in: tile).enumerated() {
          drawIcon(icons[index], in: segment, scale: scale, context: context)
          if index > 0 {
            context.setFillColor(PinFill.dividerColor.cgColor)
            context.fill(
              CGRect(
                x: segment.minX - 1, y: tile.minY + dividerInset, width: 1, height: tile.height - 2 * dividerInset))
          }
        }
      }
      return true
    }
  }

  /// A page's icon centred in `rect`, or the globe that stands for one.
  private static func drawIcon(_ icon: NSImage?, in rect: CGRect, scale: CGFloat, context: CGContext) {
    let pixel = { (value: CGFloat) in (value * scale).rounded() / scale }
    if let icon {
      let side = Metrics.FavoriteTile.iconSize
      NSGraphicsContext.current?.imageInterpolation = .high
      icon.draw(
        in: CGRect(x: pixel(rect.midX - side / 2), y: pixel(rect.midY - side / 2), width: side, height: side),
        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      return
    }
    guard
      let globe = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?
        .withSymbolConfiguration(
          NSImage.SymbolConfiguration(pointSize: Metrics.FavoriteTile.iconSize * PageIconView.pinGlobeShare, weight: .regular))
    else { return }
    SymbolView.draw(
      globe, color: .secondaryLabelColor, in: SymbolView.frame(of: globe, in: rect, scale: scale), scale: scale,
      context: context)
  }
}

/// The selected tile's ring, 2 pt inside its edge: one colour, or a split's
/// blending from its leading page's to its trailing page's.
private final class RingView: NSView {
  var colors: [NSColor] = [] {
    didSet { needsDisplay = true }
  }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext, let first = colors.first else { return }
    // As `strokeBorder` draws it: the shape inset by half the line, its
    // corners too.
    let inset = FavoriteTileView.ringWidth / 2
    let path = RoundedRectangle(cornerRadius: Metrics.FavoriteTile.cornerRadius - inset, style: .continuous)
      .path(in: bounds.insetBy(dx: inset, dy: inset)).cgPath
    context.addPath(path)
    context.setLineWidth(FavoriteTileView.ringWidth)
    guard colors.count > 1 else {
      context.setStrokeColor(first.cgColor)
      context.strokePath()
      return
    }
    context.replacePathWithStrokedPath()
    context.clip()
    guard
      let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: nil)
    else { return }
    context.drawLinearGradient(
      gradient, start: CGPoint(x: bounds.minX, y: bounds.midY), end: CGPoint(x: bounds.maxX, y: bounds.midY),
      options: [])
  }
}

/// A split tile's page, which VoiceOver and the runtime suite find; the tile
/// takes its clicks.
private final class ChipElement: ElementView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The thin line between a split tile's segments.
private final class DividerView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var wantsUpdateLayer: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func updateLayer() {
    layer?.backgroundColor = PinFill.dividerColor.cgColor
  }
}
