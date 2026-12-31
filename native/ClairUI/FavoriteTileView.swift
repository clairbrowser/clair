// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One favorite's tile (favorites spec): its icon centred on a tinted tile,
/// lighter with a ring in the icon's colour and a faint shadow while the
/// window shows it, and its Peek's favicon as a badge. A favorited split's
/// tile has a segment per page, a thin line between them, and a ring blending
/// from one page's colour to the other's (split-view spec, "The favorite split
/// tile").
///
/// A click does what `FavoriteClick` says to the page it's on, a right-click
/// opens its menu (a split's, the page's under the pointer), and a drag moves
/// it, which `FavoritesView` starts.
///
/// Its pages' segments are layout guides side by side, a 1 pt line apart,
/// each with its icon in the middle, by constraints; the grid makes it as
/// wide as its column, and it's a favorite tile's height.
final class FavoriteTileView: TitledElementView {
  /// One page of the tile: a favorite's, or a pane of a favorited split.
  struct Page {
    let title: String
    let icon: TabIcon?
    let menu: () -> [MenuBuilder.Entry]
  }

  struct Content {
    let id: String
    /// One page, or a split's two.
    let pages: [Page]
    let isSelected: Bool
    /// Whether "New Tab" is drawn as the open tab in its place: it then looks
    /// as the other tiles do.
    var yieldsToNewTab = false
    /// The page the window shows, or has the focus in, while it's selected:
    /// the tile leans toward its icon's colour.
    var shownPage = 0
    let peek: (any ClairTab)?
    /// What its page does, which shows the recording dot; a favorited split's
    /// tile shows none, as in Arc.
    var indicators: TabIndicators = []
    /// Whether its page plays on a music site, which shows the notes above
    /// its icon; a favorited split's tile shows none.
    var playsMusic = false
    /// While the user chooses its icon.
    var iconEdit: TabIconEdit?
    /// What a drag of it carries.
    let dragItem: SidebarDragItem
    /// VoiceOver's press, which picks no page of a split.
    let open: () -> Void
    /// A click on the page at an index of `pages`.
    var onClick: (FavoriteClick, Int) -> Void = { _, _ in }

    var isSplit: Bool { pages.count > 1 }
    /// Whether the tile is drawn as the open tab.
    var showsActive: Bool { isSelected && !yieldsToNewTab }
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
  /// The badge's favicon before it's scaled.
  static let badgeIconSize: CGFloat = 14
  /// The badge comes out of the tile's middle, a tenth of its size at first,
  /// and goes back into it.
  static let badgeStartScale: CGFloat = 0.1
  static let badgeSpring = SpringCurve(response: 0.4, dampingRatio: 0.6)
  static let badgeLeaveDuration: TimeInterval = 0.1
  /// The recording dot's centre, this far in from the tile's trailing and
  /// bottom edges, as in Arc.
  static let recordingDotInset: CGFloat = 10
  /// Where the notes start, from the tile's centre: at the icon's top, and
  /// they drift towards the tile's leading corner, as in Arc.
  static let notesOffset = CGPoint(x: -Metrics.FavoriteTile.iconSize / 2, y: -Metrics.FavoriteTile.iconSize / 2 + 2)

  private(set) var content: Content?
  /// Starts a drag of the tile from a press that moved, whose click is
  /// `click`.
  var onDrag: ((_ tile: FavoriteTileView, _ event: NSEvent, _ click: @escaping () -> Void) -> Void)?

  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private let shownShadow = SurroundingShadowView(color: PinFill.shownTileShadowColor, radius: 2)
  private let fill = FadingFillView(cornerRadius: Metrics.FavoriteTile.cornerRadius)
  private let ring = RingView()
  private var icons: [PageIconView] = []
  private var dividers: [NSView] = []
  /// Over the icon, while the user chooses it.
  private(set) var iconPicker: TabIconPicker?
  private var chips: [ChipElement] = []
  /// Each page's share of the tile, and what places the pages' views in
  /// them, for the number of pages shown.
  private var segments: [NSLayoutGuide] = []
  private var segmentConstraints: [NSLayoutConstraint] = []
  private let badge = PeekBadgeView(faviconSize: FavoriteTileView.badgeIconSize)
  /// Whether the tile has a Peek: its badge shows a moment longer, on its way
  /// out.
  private(set) var showsBadge = false
  /// Hides the badge once it's back in the tile's middle.
  private var badgeLeaveTimer: Timer?
  /// Over the tile's content, clear of its icon, while its page records.
  let recordingDot = RecordingDotView()
  /// Over the tile, above its icon, placed by anchors so the icon keeps its
  /// place, while its page plays on a music site.
  let notes = MusicNotesView(driftsToLeading: true)
  /// Where the press that may click or drag began, in the window.
  private var pressStart: NSPoint? {
    didSet { isPressed = pressStart != nil }
  }
  /// Whether a press draws the tile smaller, as a pressed row (sidebar,
  /// "Pressing a row").
  private(set) var isPressed = false {
    didSet { if isPressed != oldValue { updateScale(animated: true) } }
  }

  init() {
    super.init(.button, identifier: "clair.favoriteTile")
    onHover = { [weak self] _ in self?.updateFill(animated: true) }
    wantsLayer = true
    layer?.masksToBounds = false
    shownShadow.cornerRadius = Metrics.FavoriteTile.cornerRadius
    shownShadow.isHidden = true
    addSubview(constrained: shownShadow)
    addSubview(constrained: fill)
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
      shownShadow.leadingAnchor.constraint(equalTo: leadingAnchor),
      shownShadow.trailingAnchor.constraint(equalTo: trailingAnchor),
      shownShadow.topAnchor.constraint(equalTo: topAnchor), shownShadow.bottomAnchor.constraint(equalTo: bottomAnchor),
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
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
    // A badge its first content has was there before the tile.
    let isNew = self.content == nil
    self.content = content
    setAccessibilityIdentifier(content.isSplit ? "clair.favoriteSplitTile" : "clair.favoriteTile")
    setAccessibilityLabel(content.pages.map(\.title).joined(separator: ", "))
    setAccessibilitySelected(content.isSelected)
    // A split's two pages each say their own.
    setAccessibilityValue(content.isSplit ? nil : content.pages.first.flatMap(Self.spokenIcon))
    onAccessibilityPress = content.open
    // A split's two pages each say their own.
    titleTooltip = content.isSplit ? nil : content.pages.first.map { TitleTooltip(title: $0.title) }
    showPages(content)
    showIconPicker(content.iconEdit)
    ring.colors =
      content.showsActive ? content.pages.map { PinFill.shownRingColor(tint: IconColor.tint(of: $0.icon?.image)) } : []
    ring.isHidden = !content.showsActive
    shownShadow.isHidden = !content.showsActive
    if let peek = content.peek { badge.show(peek) }
    // The badge lies on the tile, as its icons do.
    badge.isOnLightFill = content.showsActive
    showBadge(content.peek != nil, animated: !isNew)
    let showsDot = content.indicators.isRecording && !content.isSplit
    recordingDot.isShared = content.indicators.contains(.shared)
    if recordingDot.isHidden == showsDot { recordingDot.isHidden = !showsDot }
    let showsNotes = content.playsMusic && !content.isSplit
    if notes.isHidden == showsNotes { notes.isHidden = !showsNotes }
    notes.isPlaying = showsNotes
    updateFill(animated: false)
  }

  /// What VoiceOver reads for a page's icon, which the tile or its chip stands
  /// for: a custom one.
  private static func spokenIcon(of page: Page) -> String? {
    if case .emoji(let emoji)? = page.icon { emoji } else { nil }
  }

  private func showIconPicker(_ edit: TabIconEdit?) {
    iconPicker = TabIconPicker.show(edit, in: iconPicker) { picker in
      guard let icon = icons.first else { return }
      addSubview(constrained: picker, positioned: .above, relativeTo: ring)
      picker.centre(on: icon)
    }
  }

  private func showPages(_ content: Content) {
    let count = content.pages.count
    let chipCount = content.isSplit ? count : 0
    if count != icons.count || chipCount != chips.count { makePages(count: count, chips: chipCount) }
    for (icon, page) in zip(icons, content.pages) {
      icon.icon =
        page.icon.map { PageIconView.Icon($0) }
        ?? .globe(size: Metrics.FavoriteTile.iconSize * PageIconView.pinGlobeShare)
      // The shown tile is light in Dark Mode too.
      icon.isOnLightFill = content.showsActive
    }
    for (chip, page) in zip(chips, content.pages) {
      chip.setAccessibilityLabel(page.title)
      chip.setAccessibilityValue(Self.spokenIcon(of: page))
      chip.titleTooltip = TitleTooltip(title: page.title)
    }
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

  /// The tile's tint, lighter while shown, darker under the pointer; the
  /// hover fades over `IconButton.hoverFade`, as the sidebar's other hovers do.
  private func updateFill(animated: Bool) {
    guard let content, content.showsActive else {
      fill.show(PinFill.tileColor(hovered: hover.isHovered), animated: animated)
      return
    }
    let icon = content.pages.indices.contains(content.shownPage) ? content.pages[content.shownPage].icon : nil
    fill.show(PinFill.shownTileColor(tint: IconColor.tint(of: icon?.image)), animated: animated)
  }

  /// The press's scale about the tile's middle, and the badge drawn at a
  /// row's badge's three quarters.
  override func layout() {
    super.layout()
    updateScale(animated: false)
    if let layer = badge.layer { layer.sublayerTransform = badgeTransform(of: layer) }
  }

  /// Whether what changes moves there: in a window that shows the tile,
  /// unless Reduce Motion is on.
  private var animates: Bool { window?.isVisible == true && !reducesMotion() }

  /// Draws the tile smaller while pressed, about its middle: a transform of
  /// its layer in its own bounds, which a press or a release springs to.
  private func updateScale(animated: Bool) {
    guard let layer else { return }
    let scale = layer.scaling(isPressed ? TabListPress.scale : 1, about: NSPoint(x: bounds.midX, y: bounds.midY))
    if animated && animates {
      let press = CASpringAnimation(keyPath: "sublayerTransform", curve: TabListPress.spring)
      // From where it's got to, for a release during the press's own.
      press.fromValue = (layer.presentation() ?? layer).sublayerTransform
      press.toValue = scale
      layer.add(press, forKey: "press")
    }
    layer.sublayerTransform = scale
  }

  // MARK: The Peek's badge

  /// Shows or hides the badge. Animated, it springs out of the tile's middle,
  /// or goes back there, from wherever it is.
  private func showBadge(_ shows: Bool, animated: Bool) {
    guard shows != showsBadge, let layer = badge.layer else { return }
    showsBadge = shows
    badgeLeaveTimer?.invalidate()
    badgeLeaveTimer = nil
    guard animated && animates else {
      layer.removeAllAnimations()
      badge.isHidden = !shows
      return
    }
    let presentation = badge.isHidden ? nil : layer.presentation()
    badge.isHidden = false
    let place = badgeTransform(of: layer), start = badgeStartTransform(of: layer)
    animateBadge(
      layer, "sublayerTransform", from: presentation?.sublayerTransform ?? (shows ? start : place),
      to: shows ? place : start)
    animateBadge(layer, "opacity", from: presentation?.opacity ?? (shows ? 0 : 1), to: shows ? 1 : 0)
    guard !shows else { return }
    // A window out of sight may never finish an animation.
    let timer = Timer(timeInterval: Self.badgeLeaveDuration, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.badge.isHidden = true
        self?.badge.layer?.removeAllAnimations()
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    badgeLeaveTimer = timer
  }

  private func animateBadge(_ layer: CALayer, _ keyPath: String, from: Any, to: Any) {
    let animation: CABasicAnimation
    if showsBadge {
      animation = CASpringAnimation(keyPath: keyPath, curve: Self.badgeSpring)
    } else {
      animation = CABasicAnimation(keyPath: keyPath)
      animation.duration = Self.badgeLeaveDuration
      animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
      // Until the timer hides it.
      animation.fillMode = .forwards
      animation.isRemovedOnCompletion = false
    }
    animation.fromValue = from
    animation.toValue = to
    layer.add(animation, forKey: "badge.\(keyPath)")
  }

  /// The badge in its corner, at three quarters of a row's.
  private func badgeTransform(of badge: CALayer) -> CATransform3D {
    badge.scaling(Self.badgeScale, about: CGPoint(x: badge.bounds.midX, y: badge.bounds.midY))
  }

  /// The badge in the tile's middle, where it comes from.
  private func badgeStartTransform(of badge: CALayer) -> CATransform3D {
    guard let layer else { return badgeTransform(of: badge) }
    let middle = badge.convert(CGPoint(x: layer.bounds.midX, y: layer.bounds.midY), from: layer)
    return CATransform3DConcat(
      badge.scaling(
        Self.badgeScale * Self.badgeStartScale, about: CGPoint(x: badge.bounds.midX, y: badge.bounds.midY)),
      CATransform3DMakeTranslation(middle.x - badge.bounds.midX, middle.y - badge.bounds.midY, 0))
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
    onDrag?(self, event) { [weak self] in self?.click(from: start, with: event) }
  }

  override func mouseUp(with event: NSEvent) {
    guard let start = pressStart else { return }
    pressStart = nil
    if bounds.contains(convert(event.locationInWindow, from: nil)) { click(from: start, with: event) }
  }

  /// The click of a press that began at `start`, in the window.
  private func click(from start: NSPoint, with event: NSEvent) {
    content?.onClick(
      FavoriteClick(clickCount: event.clickCount, modifiers: event.modifierFlags),
      page(at: convert(start, from: nil)))
  }

  /// A middle click does nothing, here or behind the tile.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  override func menu(for event: NSEvent) -> NSMenu? {
    guard let content else { return nil }
    return MenuBuilder.menu(content.pages[page(at: convert(event.locationInWindow, from: nil))].menu())
  }

  /// The index of the page at `point`. A split's page is its segment, and the
  /// line goes with the trailing one.
  private func page(at point: NSPoint) -> Int {
    min(segments.lastIndex { $0.frame.minX - 1 <= point.x } ?? 0, max(segments.count - 1, 0))
  }

  // MARK: Accessibility

  /// A split's two pages; a single favorite's tile is one element, with its
  /// recording dot inside while it shows.
  override func accessibilityChildren() -> [Any]? {
    if content?.isSplit == true { return chips }
    // The field that takes the icon has the keyboard, so VoiceOver has to find
    // it.
    return [iconPicker?.picker, recordingDot.isHidden ? nil : recordingDot].compactMap(\.self)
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
  static func liftedImage(icons: [TabIcon?], size: CGSize, scale: CGFloat, appearance: NSAppearance) -> NSImage {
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
        context.setFillColor(PinFill.liftedTileColor.cgColor)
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
  private static func drawIcon(_ icon: TabIcon?, in rect: CGRect, scale: CGFloat, context: CGContext) {
    let pixel = { (value: CGFloat) in (value * scale).rounded() / scale }
    if let icon {
      let side = Metrics.FavoriteTile.iconSize
      // The lifted tile is light in Dark Mode too.
      icon.draw(
        in: CGRect(x: pixel(rect.midX - side / 2), y: pixel(rect.midY - side / 2), width: side, height: side),
        onDark: false)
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
private final class ChipElement: TitledElementView {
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
