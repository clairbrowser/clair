// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One favorite's tile (favorites spec, design D11; migrate-sidebar-to-appkit
/// D19): its icon centred on a tinted tile, white with a ring in the icon's
/// colour while the window shows it, and its Peek's favicon as a badge. A
/// favorited split's tile has a segment per page, a thin line between them,
/// and a ring blending from one page's colour to the other's
/// (add-split-view, "The favorite split tile").
///
/// A click opens it, a double-click also takes a favorite back to its pinned
/// URL, a right-click opens its menu (a split's, the page's
/// under the pointer), and a drag moves it, which `FavoritesView` starts.
///
/// Its pages' segments are layout guides side by side, a 1 pt line apart,
/// each with its icon in the middle, by constraints
/// (adopt-idiomatic-appkit-window D6); the grid makes it as wide as its
/// column, and it's a favorite tile's height.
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
    /// What its page does, which shows the recording dot; a favorited split's
    /// tile shows none, as in Arc.
    var indicators: TabIndicators = []
    /// Whether its page plays on a music site, which shows the notes above
    /// its icon (add-sidebar-media-player D7); a favorited split's tile shows
    /// none.
    var playsMusic = false
    /// What a drag of it carries.
    let dragItem: SidebarDragItem
    let open: () -> Void
    /// What the second click of a double-click does after `open`: Back to
    /// Pinned URL, for a favorite; a favorited split has none
    /// (reset-favorite-on-double-click D2).
    var goBack: (() -> Void)? = nil

    var isSplit: Bool { pages.count > 1 }
  }

  /// The lifted tile's shadow, black at 18%, a 3 pt radius 1 pt down, given
  /// as its offset and blur in the image's pixels. And the room around the
  /// tile for it.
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
  /// The recording dot's centre, this far in from the tile's trailing and
  /// bottom edges, as in Arc (add-tab-recording-indicator D5).
  static let recordingDotInset: CGFloat = 10
  /// Where the notes start, from the tile's centre: at the icon's top, and
  /// they drift towards the tile's leading corner, as in Arc.
  static let notesOffset = CGPoint(x: -Metrics.FavoriteTile.iconSize / 2, y: -Metrics.FavoriteTile.iconSize / 2 + 2)

  private(set) var content: Content?
  /// Starts a drag of the tile from a press that moved.
  var onDrag: ((FavoriteTileView, NSEvent) -> Void)?

  private let fill = CALayer()
  private let ring = RingView()
  private var icons: [PageIconView] = []
  private var dividers: [NSView] = []
  private var chips: [ChipElement] = []
  /// Each page's share of the tile, and what places the pages' views in
  /// them, for the number of pages shown.
  private var segments: [NSLayoutGuide] = []
  private var segmentConstraints: [NSLayoutConstraint] = []
  private let badge = PeekBadgeView()
  /// Over the tile's content, clear of its icon, while its page records.
  let recordingDot = RecordingDotView()
  /// Over the tile, above its icon, placed by anchors so the icon keeps its
  /// place, while its page plays on a music site.
  let notes = MusicNotesView(driftsToLeading: true)
  private lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateFill(animated: true) }
  /// Where the press that may click or drag began, in the window.
  private var pressStart: NSPoint? {
    didSet { isPressed = pressStart != nil }
  }
  /// Whether a press draws the tile smaller, as a pressed row
  /// (sidebar, "Pressing a row"; migrate-sidebar-to-appkit D8).
  private(set) var isPressed = false {
    didSet { if isPressed != oldValue { updateScale() } }
  }

  init() {
    super.init(.button, identifier: "clair.favoriteTile")
    wantsLayer = true
    layer?.masksToBounds = false
    fill.cornerRadius = Metrics.FavoriteTile.cornerRadius
    fill.cornerCurve = .continuous
    layer?.addSublayer(fill)
    ring.isHidden = true
    addSubview(constrained: ring)
    badge.isHidden = true
    badge.wantsLayer = true
    addSubview(constrained: badge)
    recordingDot.isHidden = true
    addSubview(constrained: recordingDot)
    notes.isHidden = true
    addSubview(constrained: notes)
    // A row's badge, drawn smaller about its middle, its middle 6 pt in from
    // the tile's top-trailing corner.
    let size = Metrics.PeekBadge.size
    NSLayoutConstraint.activate([
      ring.leadingAnchor.constraint(equalTo: leadingAnchor), ring.trailingAnchor.constraint(equalTo: trailingAnchor),
      ring.topAnchor.constraint(equalTo: topAnchor), ring.bottomAnchor.constraint(equalTo: bottomAnchor),
      badge.centerXAnchor.constraint(equalTo: trailingAnchor, constant: Self.badgeInset - size / 2),
      badge.centerYAnchor.constraint(equalTo: topAnchor, constant: size / 2 - Self.badgeInset),
      badge.widthAnchor.constraint(equalToConstant: size), badge.heightAnchor.constraint(equalToConstant: size),
      recordingDot.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -Self.recordingDotInset),
      recordingDot.centerYAnchor.constraint(equalTo: bottomAnchor, constant: -Self.recordingDotInset),
      notes.centerXAnchor.constraint(equalTo: centerXAnchor, constant: Self.notesOffset.x),
      notes.bottomAnchor.constraint(equalTo: centerYAnchor, constant: Self.notesOffset.y),
      // A favorite tile's height, whatever room its grid has; its width is
      // its column's.
      heightAnchor.constraint(equalToConstant: FavoritesLayout.tileHeight),
    ])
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
    let showsDot = content.indicators.isRecording && !content.isSplit
    recordingDot.isShared = content.indicators.contains(.shared)
    if recordingDot.isHidden == showsDot { recordingDot.isHidden = !showsDot }
    let showsNotes = content.playsMusic && !content.isSplit
    if notes.isHidden == showsNotes { notes.isHidden = !showsNotes }
    notes.isPlaying = showsNotes
    updateFill(animated: false)
  }

  private func showPages(_ content: Content) {
    let count = content.pages.count
    let chipCount = content.isSplit ? count : 0
    if count != icons.count || chipCount != chips.count { makePages(count: count, chips: chipCount) }
    for (icon, page) in zip(icons, content.pages) {
      icon.icon = .pin(
        page.icon, isLoading: content.isLoading && !content.isSplit, size: Metrics.FavoriteTile.iconSize)
    }
    for (chip, page) in zip(chips, content.pages) { chip.setAccessibilityLabel(page.title) }
  }

  /// Makes the views of `count` pages, a line between each two, and, for a
  /// split, an element per page, each with its menu: which a tile has
  /// changes only when a favorite becomes a split or stops being one.
  private func makePages(count: Int, chips chipCount: Int) {
    NSLayoutConstraint.deactivate(segmentConstraints)
    segmentConstraints = []
    for view in icons + dividers + chips as [NSView] { view.removeFromSuperview() }
    for guide in segments { removeLayoutGuide(guide) }
    icons = []
    dividers = []
    chips = []
    segments = (0..<count).map { _ in NSLayoutGuide() }
    var constraints: [NSLayoutConstraint] = []
    for (index, segment) in segments.enumerated() {
      addLayoutGuide(segment)
      constraints += [
        segment.topAnchor.constraint(equalTo: topAnchor), segment.bottomAnchor.constraint(equalTo: bottomAnchor),
        index == 0
          ? segment.leadingAnchor.constraint(equalTo: leadingAnchor)
          : segment.leadingAnchor.constraint(equalTo: segments[index - 1].trailingAnchor, constant: 1),
      ]
      if index > 0 {
        constraints.append(segment.widthAnchor.constraint(equalTo: segments[0].widthAnchor))
        let divider = DividerView()
        addSubview(constrained: divider, positioned: .below, relativeTo: ring)
        dividers.append(divider)
        constraints += [
          divider.leadingAnchor.constraint(equalTo: segments[index - 1].trailingAnchor),
          divider.trailingAnchor.constraint(equalTo: segment.leadingAnchor),
          divider.topAnchor.constraint(equalTo: topAnchor, constant: Self.dividerInset),
          divider.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.dividerInset),
        ]
      }
      // The icon fills its segment and draws in the middle of it.
      let icon = PageIconView()
      icon.faviconSize = Metrics.FavoriteTile.iconSize
      addSubview(constrained: icon, positioned: .below, relativeTo: ring)
      icons.append(icon)
      constraints += [
        icon.leadingAnchor.constraint(equalTo: segment.leadingAnchor),
        icon.trailingAnchor.constraint(equalTo: segment.trailingAnchor),
        icon.topAnchor.constraint(equalTo: segment.topAnchor), icon.bottomAnchor.constraint(equalTo: segment.bottomAnchor),
      ]
      if index < chipCount {
        let chip = ChipElement(identifier: "clair.splitChip.\(index)")
        addSubview(constrained: chip)
        chips.append(chip)
        constraints += [
          chip.leadingAnchor.constraint(equalTo: segment.leadingAnchor),
          chip.trailingAnchor.constraint(equalTo: segment.trailingAnchor),
          chip.topAnchor.constraint(equalTo: segment.topAnchor), chip.bottomAnchor.constraint(equalTo: segment.bottomAnchor),
        ]
      }
    }
    if let last = segments.last { constraints.append(last.trailingAnchor.constraint(equalTo: trailingAnchor)) }
    segmentConstraints = constraints
    NSLayoutConstraint.activate(constraints)
  }

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateFill(animated: false)
  }

  /// The tile's tint, white while shown, darker under the pointer; the hover
  /// fades over `IconButton.hoverFade`, as the sidebar's other hovers do.
  private func updateFill(animated: Bool) {
    let color = PinFill.tileColor(hovered: hover.isHovered, selected: content?.isSelected ?? false)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      if animated {
        CATransaction.setAnimationDuration(IconButton.hoverFade)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
      } else {
        CATransaction.setDisableActions(true)
      }
      fill.backgroundColor = color.cgColor
      CATransaction.commit()
    }
  }

  /// The fill in the tile's bounds, the press's scale about its middle,
  /// and the badge drawn at a row's badge's three quarters.
  override func layout() {
    super.layout()
    updateScale()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
    let size = Metrics.PeekBadge.size
    if let layer = badge.layer {
      layer.sublayerTransform = layer.scaling(Self.badgeScale, about: NSPoint(x: size / 2, y: size / 2))
    }
  }

  /// Draws the tile smaller while pressed, about its middle: a transform of
  /// its layer in its own bounds (adopt-idiomatic-appkit-window D6).
  private func updateScale() {
    guard let layer else { return }
    layer.sublayerTransform = layer.scaling(
      isPressed ? TabListPress.scale : 1, about: NSPoint(x: bounds.midX, y: bounds.midY))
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

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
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

  /// The click that brings the window forward opens the favorite too.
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
    guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    content?.open()
    // The second release of a double-click, as Arc's; a third does nothing
    // more (reset-favorite-on-double-click D1).
    if event.clickCount == 2 { content?.goBack?() }
  }

  /// A middle click does nothing, here or behind the tile.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  override func menu(for event: NSEvent) -> NSMenu? {
    guard let content else { return nil }
    let point = convert(event.locationInWindow, from: nil)
    // A split's page is its segment, and the line goes with the trailing one.
    let index = min(segments.lastIndex { $0.frame.minX - 1 <= point.x } ?? 0, content.pages.count - 1)
    return MenuBuilder.menu(content.pages[index].menu())
  }

  // MARK: Accessibility

  /// A split's two pages; a single favorite's tile is one element, with its
  /// recording dot inside while it shows.
  override func accessibilityChildren() -> [Any]? {
    if content?.isSplit == true { return chips }
    return recordingDot.isHidden ? [] : [recordingDot]
  }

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
    // Whole pixels, so it isn't scaled as it's shown.
    let total = NSSize(
      width: ((size.width + 2 * padding) * scale).rounded(.up) / scale,
      height: ((size.height + 2 * padding) * scale).rounded(.up) / scale)
    return NSImage(size: total, flipped: true) { _ in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      appearance.performAsCurrentDrawingAppearance {
        let tile = CGRect(x: padding, y: padding, width: size.width, height: size.height)
        let path = CGPath.continuousRoundedRect(tile, cornerRadius: Metrics.FavoriteTile.cornerRadius)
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
    SymbolDrawing.draw(
      globe, color: .secondaryLabelColor, in: SymbolDrawing.rect(of: globe, centredIn: rect, scale: scale),
      scale: scale, context: context)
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
    let path = CGPath.continuousRoundedRect(
      bounds.insetBy(dx: inset, dy: inset), cornerRadius: Metrics.FavoriteTile.cornerRadius - inset)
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
