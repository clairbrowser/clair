// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The footer's Space switcher, as in Arc (migrate-sidebar-to-appkit D21):
/// one 36×34 pt item per Space, in order, the Space's icon or a dot, the
/// current one darker. Absent with one Space. Clicking an item shows its
/// Space; dragging one along the strip moves it there, and Esc during the
/// drag puts it back (spaces spec, "Reordering Spaces").
///
/// A row of its items (adopt-idiomatic-appkit-window D6), overlapping by
/// 2 pt as Arc's: each as wide as the others, 36 pt where the footer has
/// room, narrowing down to 10 pt each before anything else in the footer
/// gives way, so nine Spaces fit beside the buttons in the narrowest
/// sidebar. The New Space form's dot after them is always 36 pt.
///
/// As in Arc, the items change with the room: once they narrow to 24 pt,
/// the strip turns compact. Every other Space's item is then a 4 pt dot,
/// its icon too, and the current Space's keeps its 24 pt, its icon and its
/// 8 pt dot, while the others narrow further.
final class SpaceSwitcherView: ElementView {
  static let itemWidth: CGFloat = 36
  static let itemHeight: CGFloat = 34
  /// Arc's items overlap by 2 pt: a 34 pt pitch, narrowing with every Space
  /// once they no longer fit.
  static let spacing: CGFloat = -2
  /// Items narrow down to this as Spaces are added: nine of them, 2 pt
  /// apart, fit in the 80 pt the narrowest sidebar's footer leaves between
  /// its buttons. Past it, the strip pushes the plus button out.
  static let minimumItemWidth: CGFloat = 10
  static let dotSize: CGFloat = 8
  static let iconSize: CGFloat = 15
  /// Items this narrow or narrower make the strip compact, as Arc's: the
  /// current Space's item stays this wide, and the others show a smaller dot.
  static let compactItemWidth: CGFloat = 24
  static let compactDotSize: CGFloat = 4

  private weak var actions: (any SpaceActions)?
  private var items: [SpacesLogic.SwitcherItem] = []
  private var views: [SpaceSwitcherItemView] = []
  private let strip = NSStackView()
  /// Every item's width: as wide as each other, as wide as the room lets
  /// them be up to their own 36 pt.
  private let itemGuide = NSLayoutGuide()
  /// The dot for the Space the New Space form makes, after the items.
  private let newSpaceDot = SpaceSwitcherItemView(item: nil)
  /// The item being dragged.
  private var dragged: SpaceID?

  var isWindowKey = true

  init(actions: (any SpaceActions)?) {
    self.actions = actions
    super.init(.group, identifier: "clair.spaceSwitcher")
    strip.orientation = .horizontal
    strip.alignment = .centerY
    strip.spacing = Self.spacing
    strip.detachesHiddenViews = true
    // As wide as its items, which the footer's room doesn't stretch.
    strip.distribution = .fill
    strip.setHuggingPriority(.control, for: .horizontal)
    newSpaceDot.isHidden = true
    // The dot doesn't narrow.
    newSpaceDot.setContentCompressionResistancePriority(.control, for: .horizontal)
    strip.addArrangedSubview(newSpaceDot)
    addSubview(constrained: strip)
    addLayoutGuide(itemGuide)
    NSLayoutConstraint.activate([
      strip.leadingAnchor.constraint(equalTo: leadingAnchor), strip.trailingAnchor.constraint(equalTo: trailingAnchor),
      strip.topAnchor.constraint(equalTo: topAnchor), strip.bottomAnchor.constraint(equalTo: bottomAnchor),
      itemGuide.widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumItemWidth),
      itemGuide.widthAnchor.constraint(lessThanOrEqualToConstant: Self.itemWidth),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Shows `items`, and the New Space form's dot after them.
  func show(_ items: [SpacesLogic.SwitcherItem], newSpaceDot shows: Bool) {
    self.items = items
    // Each Space keeps its view, so a press on it survives an update.
    var reused: [SpaceID: SpaceSwitcherItemView] = [:]
    for view in views { if let id = view.item?.spaceID { reused[id] = view } }
    views = items.map { item in
      let view = reused.removeValue(forKey: item.spaceID) ?? makeItemView(item)
      view.item = item
      return view
    }
    for view in reused.values {
      strip.removeArrangedSubview(view)
      view.removeFromSuperview()
    }
    // In order, the dot last, and only when the order changes: a view taken
    // out of its window loses the press it tracks, and arranging a view
    // again keeps it in its window.
    let order = views + [newSpaceDot]
    if strip.arrangedSubviews != order {
      for (index, view) in order.enumerated() where strip.arrangedSubviews.firstIndex(of: view) != index {
        if view.superview === strip { strip.removeArrangedSubview(view) }
        strip.insertArrangedSubview(view, at: index)
      }
    }
    // VoiceOver reads the items in the subviews' order, which arranging
    // doesn't change: the dot, the first view added, would come first.
    if strip.subviews != order { strip.orderSubviews(order) }
    // Each item as wide as the others, once it's in the strip; the current
    // one no narrower than a compact strip's.
    for view in views { view.matchWidth(of: itemGuide) }
    newSpaceDot.isHidden = !shows
    if dragged.map({ id in !items.contains { $0.spaceID == id } }) ?? false { endDrag() }
  }

  private func makeItemView(_ item: SpacesLogic.SwitcherItem) -> SpaceSwitcherItemView {
    let view = SpaceSwitcherItemView(item: item)
    // Narrower before anything else in the footer gives way, and before the
    // end of its row and the sidebar's chosen width (adopt-idiomatic-appkit-
    // window D3); above what centres the footer's middle, which would
    // otherwise tie with it.
    view.setContentCompressionResistancePriority(.sidebarWidth - 100, for: .horizontal)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.onClick = { [weak self, weak view] in
      guard let self, let id = view?.item?.spaceID else { return }
      self.actions?.showSpace(id)
    }
    view.onDrag = { [weak self, weak view] translation in
      guard let id = view?.item?.spaceID else { return }
      self?.drag(id, by: translation)
    }
    view.onDrop = { [weak self, weak view] translation in
      guard let id = view?.item?.spaceID else { return }
      self?.drop(id, at: translation)
    }
    view.onCancel = { [weak self] in self?.endDrag() }
    return view
  }

  /// Whether items sharing a strip `width` wide, the New Space form's dot
  /// left out, are `compactItemWidth` or narrower: from the strip's room, not
  /// from an item's frame, which Auto Layout rounds to the backing's pixels,
  /// a whole point on a 1x display, where 24.3 pt items would come out 24.
  static func isCompact(stripWidth width: CGFloat, items count: Int) -> Bool {
    guard count > 0 else { return false }
    let each = (width - CGFloat(count - 1) * spacing) / CGFloat(count)
    return each <= compactItemWidth + 0.001
  }

  /// Tells the items whether the strip is compact, before they're laid out.
  override func layout() {
    super.layout()
    let dot = newSpaceDot.isHidden ? 0 : Self.itemWidth + Self.spacing
    let compact = Self.isCompact(stripWidth: bounds.width - dot, items: views.count)
    for view in views { view.isInCompactStrip = compact }
  }

  /// The items' centres along the strip, as laid out: the current one is
  /// wider than the others in a compact strip, so they aren't evenly apart.
  private var centers: [CGFloat] { views.map(\.frame.midX) }

  // MARK: The reorder drag

  /// The item follows the pointer along the strip, above the others.
  private func drag(_ spaceID: SpaceID, by translation: CGFloat) {
    // Above the others while it moves. Its layer goes up and its drawing
    // moves, not the view: a view taken out of its window, even for a
    // moment, loses the press, and the strip places its views.
    for view in views {
      let isDragged = view.item?.spaceID == spaceID
      view.layer?.zPosition = isDragged ? 1 : 0
      view.dragOffset = isDragged ? translation : 0
    }
    dragged = spaceID
  }

  /// Moves the Space to the slot it's dropped on (`SpacesLogic.dragTarget`),
  /// from the items' centres.
  private func drop(_ spaceID: SpaceID, at translation: CGFloat) {
    // The order and the pitch from the same layout: an update may have
    // changed the Spaces since the last one.
    layoutSubtreeIfNeeded()
    let order = items.map(\.spaceID)
    let centers = centers
    endDrag()
    guard let from = order.firstIndex(of: spaceID), centers.count == order.count else { return }
    let to = SpacesLogic.dragTarget(from: from, translation: translation, centers: centers)
    if to != from { actions?.moveSpace(spaceID, to: to) }
  }

  private func endDrag() {
    guard dragged != nil else { return }
    dragged = nil
    for view in views {
      view.layer?.zPosition = 0
      view.dragOffset = 0
    }
    // Every sidebar drag says when it ends, which closes the favorites' drop
    // zone if one opened.
    SidebarDragItem.endDrag()
  }
}

/// One item of the switcher: the Space's icon or a dot, darker for the
/// current Space, with a hover fill. A press that moves 4 pt is a drag along
/// the strip, which Esc cancels; one that doesn't is a click.
final class SpaceSwitcherItemView: NSView {
  /// How far a press moves before it's a drag.
  static let dragDistance: CGFloat = 4
  /// How much the icon and the dot show for a Space that isn't current, and
  /// how much colour an icon keeps.
  static let otherOpacity: CGFloat = 0.45
  static let otherSaturation: CGFloat = 0.2
  static let currentDotOpacity: CGFloat = 0.6
  static let otherDotOpacity: CGFloat = 0.3

  /// Nil for the New Space form's Space, which has no item yet.
  var item: SpacesLogic.SwitcherItem? {
    didSet { if item != oldValue { itemChanged(from: oldValue) } }
  }
  /// The switcher's items are `compactItemWidth` or narrower, which the
  /// switcher says as it's laid out.
  var isInCompactStrip = false {
    didSet { if isInCompactStrip != oldValue { updateCompact() } }
  }
  /// As wide as the guide: required for another Space's item, preferred for
  /// the current one's, which is also at least `compactItemWidth` and never
  /// narrower than the others.
  private var widthConstraints: (alike: NSLayoutConstraint, atLeastGuide: NSLayoutConstraint,
    nearGuide: NSLayoutConstraint, atLeastCompact: NSLayoutConstraint)?
  /// Another Space's item in a compact strip: a smaller dot, its icon too.
  private(set) var isCompact = false {
    didSet {
      if isCompact != oldValue {
        updateContent()
        updateOpacities()
      }
    }
  }
  /// How far along the strip a drag has moved it: its drawing follows the
  /// pointer, while the view keeps its place in the strip.
  var dragOffset: CGFloat = 0 {
    didSet { if dragOffset != oldValue { placeLayers() } }
  }
  var onClick: () -> Void = {}
  var onDrag: (CGFloat) -> Void = { _ in }
  var onDrop: (CGFloat) -> Void = { _ in }
  /// Esc during the drag: the item goes back, and nothing moves.
  var onCancel: () -> Void = {}

  static let escapeKey: UInt16 = 53

  private let fill = CALayer()
  private let content = CALayer()
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.updateFill() }
  private var pressStart: NSPoint?
  private var isDragging = false
  /// Watches for Esc while the press that dragged lasts, and until the
  /// release of an Esc it took. The drag is this view's own, not a dragging
  /// session, so nothing else would cancel it.
  private let keyMonitors = EventMonitors()
  /// Between the press and its release.
  private var isInPress = false
  /// An Esc this view took is still down: its release is this view's too.
  private var takesEscapeRelease = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { updateOpacities() } }
  }

  private var isCurrent: Bool { item?.isCurrent ?? true }

  init(item: SpacesLogic.SwitcherItem?) {
    self.item = item
    super.init(frame: .zero)
    wantsLayer = true
    fill.cornerRadius = 8
    fill.cornerCurve = .continuous
    content.contentsGravity = .center
    layer?.addSublayer(fill)
    layer?.addSublayer(content)
    itemChanged(from: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// 36 × 34 pt, or narrower where the strip has less room.
  override var intrinsicContentSize: NSSize {
    NSSize(width: SpaceSwitcherView.itemWidth, height: SpaceSwitcherView.itemHeight)
  }

  /// The New Space form's dot takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    item == nil ? nil : super.hitTest(point)
  }

  /// Matches the width of the switcher's items, once.
  func matchWidth(of guide: NSLayoutGuide) {
    guard widthConstraints == nil else { return }
    let alike = widthAnchor.constraint(equalTo: guide.widthAnchor)
    let atLeastGuide = widthAnchor.constraint(greaterThanOrEqualTo: guide.widthAnchor)
    let nearGuide = widthAnchor.constraint(equalTo: guide.widthAnchor)
    // Below the end of the footer's row, so the current item rather keeps
    // its least width than pushes the plus out; above the items' own
    // narrowing, so it narrows with them down to that width.
    nearGuide.priority = .sidebarWidth - 50
    let atLeastCompact = widthAnchor.constraint(greaterThanOrEqualToConstant: SpaceSwitcherView.compactItemWidth)
    widthConstraints = (alike, atLeastGuide, nearGuide, atLeastCompact)
    updateWidthConstraints()
  }

  private func updateWidthConstraints() {
    guard let constraints = widthConstraints else { return }
    let current = [constraints.atLeastGuide, constraints.nearGuide, constraints.atLeastCompact]
    if isCurrent {
      constraints.alike.isActive = false
      NSLayoutConstraint.activate(current)
    } else {
      NSLayoutConstraint.deactivate(current)
      constraints.alike.isActive = true
    }
  }

  private func itemChanged(from old: SpacesLogic.SwitcherItem?) {
    toolTip = item?.name
    if old?.isCurrent != item?.isCurrent { updateWidthConstraints() }
    updateCompact()
    if old?.icon != item?.icon || old?.isCurrent != item?.isCurrent || old == nil {
      updateContent()
    }
    updateOpacities()
  }

  // MARK: Drawing

  override func layout() {
    super.layout()
    placeLayers()
    updateContent()
  }

  /// The current item is never compact; the others are in a compact strip.
  private func updateCompact() {
    isCompact = !isCurrent && isInCompactStrip
  }

  /// The fill and the drawing in the item's bounds, where a drag has moved
  /// them.
  private func placeLayers() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds.offsetBy(dx: dragOffset, dy: 0)
    content.frame = bounds.offsetBy(dx: dragOffset, dy: 0)
    CATransaction.commit()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateContent()
    updateFill()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    updateContent()
  }

  private func updateFill() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      fill.backgroundColor = hover.isHovered ? SidebarFill.hoverColor.cgColor : nil
    }
    CATransaction.commit()
  }

  /// A pressed item dims its fill and its icon each on its own; an icon of a
  /// Space that isn't current shows less of itself.
  private func updateOpacities() {
    let pressed = isPressed ? IconButton.pressedOpacity : 1
    let icon = shownIcon != nil && !isCurrent ? Self.otherOpacity : 1
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.opacity = Float(pressed)
    content.opacity = Float(pressed * icon)
    CATransaction.commit()
  }

  private func updateContent() {
    let scale = window?.backingScaleFactor ?? 2
    let size = bounds.size
    guard size.width > 0, size.height > 0 else { return }
    // Where a box `width` wide goes: in the middle of the item, which Auto
    // Layout puts on whole pixels, on the nearest pixel.
    func left(_ width: CGFloat) -> CGFloat {
      (((size.width - width) / 2) * scale).rounded() / scale
    }
    var image: CGImage?
    effectiveAppearance.performAsCurrentDrawingAppearance {
      if let icon = shownIcon {
        image = Self.image(
          of: icon, size: size, scale: scale, saturation: isCurrent ? 1 : Self.otherSaturation, left: left)
      } else {
        let color = NSColor.primary(opacity: isCurrent ? Self.currentDotOpacity : Self.otherDotOpacity)
        let diameter = isCompact ? SpaceSwitcherView.compactDotSize : Self.dotSize
        image = Self.dot(color: color, diameter: diameter, size: size, scale: scale, left: left(diameter))
      }
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    content.contents = image
    content.contentsScale = scale
    CATransaction.commit()
  }

  /// A bitmap the item's size, at `scale`, drawn by `draw` in points from its
  /// top-leading corner.
  private static func bitmap(size: CGSize, scale: CGFloat, draw: (CGContext) -> Void) -> CGContext? {
    guard
      let context = CGContext(
        data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    draw(context)
    return context
  }

  /// The icon the item shows: none for a Space without one, nor for another
  /// Space's in a compact strip, which shows a dot.
  private var shownIcon: String? { isCompact ? nil : item?.icon }

  /// The dot, `diameter` across, in the middle, from `left`.
  private static func dot(color: NSColor, diameter: CGFloat, size: CGSize, scale: CGFloat, left: CGFloat) -> CGImage? {
    bitmap(size: size, scale: scale) { context in
      context.setFillColor(color.cgColor)
      context.fillEllipse(in: CGRect(x: left, y: (size.height - diameter) / 2, width: diameter, height: diameter))
    }?.makeImage()
  }

  private static let dotSize = SpaceSwitcherView.dotSize

  /// The icon at 15 pt, in the middle, centred on a line of the system font,
  /// which is shorter than the emoji font's, as text in the footer is. `left`
  /// says where a box that wide starts, when it fits. `saturation` below 1
  /// takes some of its colour away.
  static func image(
    of icon: String, size: CGSize, scale: CGFloat, saturation: CGFloat, left: (CGFloat) -> CGFloat
  ) -> CGImage? {
    let font = NSFont.systemFont(ofSize: SpaceSwitcherView.iconSize)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: icon, attributes: [.font: font]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    // The text's box is its width in whole pixels.
    let box = (width * scale).rounded(.up) / scale
    let x = box <= size.width ? left(box) : (size.width - width) / 2
    guard
      let context = bitmap(
        size: size, scale: scale,
        draw: { context in
          let lineHeight = font.ascender - font.descender
          context.textPosition = CGPoint(x: x, y: (size.height - lineHeight) / 2 - font.descender)
          CTLineDraw(line, context)
        })
    else { return nil }
    if saturation < 1, let data = context.data {
      // Each pixel moves towards its luminance, as a colour matrix does.
      let pixels = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * context.height)
      for y in 0..<context.height {
        for x in 0..<context.width {
          let offset = y * context.bytesPerRow + x * 4
          let r = CGFloat(pixels[offset]), g = CGFloat(pixels[offset + 1]), b = CGFloat(pixels[offset + 2])
          let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
          for channel in 0..<3 {
            let value = luminance + saturation * (CGFloat(pixels[offset + channel]) - luminance)
            pixels[offset + channel] = UInt8(min(max(value.rounded(), 0), CGFloat(pixels[offset + 3])))
          }
        }
      }
    }
    return context.makeImage()
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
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

  // MARK: The mouse

  override func mouseDown(with event: NSEvent) {
    isInPress = true
    pressStart = event.locationInWindow
    isDragging = false
    isPressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = pressStart else { return }
    let dx = event.locationInWindow.x - start.x
    let dy = event.locationInWindow.y - start.y
    if !isDragging, (dx * dx + dy * dy).squareRoot() >= Self.dragDistance {
      isDragging = true
      isPressed = false
      watchForEscape()
    }
    if isDragging {
      onDrag(dx)
    } else {
      isPressed = bounds.contains(convert(event.locationInWindow, from: nil))
    }
  }

  override func mouseUp(with event: NSEvent) {
    // The press is over, whether Esc cancelled its drag or not, though an
    // Esc still held keeps its release. An item that Esc put back may have
    // left the pointer during the press, and a view keeps its hover while the
    // button is down.
    isInPress = false
    if !takesEscapeRelease { keyMonitors.removeAll() }
    defer { hover.update() }
    guard let start = pressStart else { return }
    pressStart = nil
    isPressed = false
    if isDragging {
      isDragging = false
      onDrop(event.locationInWindow.x - start.x)
    } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
      onClick()
    }
  }

  /// Esc cancels the drag, as it cancels the sidebar's other drags, which
  /// are dragging sessions. The key goes no further, so the page doesn't get
  /// it, and neither does its release.
  private func watchForEscape() {
    guard keyMonitors.isEmpty else { return }
    keyMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
        // Not `self?.handleKey(event) ?? event`, which would pass the Esc it
        // takes on.
        guard let self else { return event }
        return self.handleKey(event)
      })
  }

  /// The key event during the drag's press, or nil for an Esc it takes: a
  /// fresh one in its window while the item is dragged, which cancels the
  /// drag, then that key's repeats and its release, wherever they go and
  /// even once the press is over. Any other Esc is the page's.
  func handleKey(_ event: NSEvent) -> NSEvent? {
    guard event.keyCode == Self.escapeKey else { return event }
    // A fresh Esc means the one taken was let go, maybe in another app,
    // where the monitor doesn't see it.
    if takesEscapeRelease, event.type == .keyDown, !event.isARepeat {
      takesEscapeRelease = false
      if !isInPress { keyMonitors.removeAll() }
    }
    if takesEscapeRelease {
      if event.type == .keyUp {
        takesEscapeRelease = false
        if !isInPress { keyMonitors.removeAll() }
        return nil
      }
      if event.isARepeat { return nil }
    }
    guard event.type == .keyDown, !event.isARepeat, isDragging, event.window == nil || event.window === window
    else { return event }
    takesEscapeRelease = true
    cancelDrag()
    return nil
  }

  /// Puts the item back. The rest of the press, up to its release, does
  /// nothing.
  func cancelDrag() {
    guard isDragging else { return }
    isDragging = false
    pressStart = nil
    isPressed = false
    onCancel()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    updateContent()
    // A press doesn't outlive the window it began in.
    if window == nil {
      keyMonitors.removeAll()
      takesEscapeRelease = false
      isInPress = false
      cancelDrag()
    }
  }

  // MARK: The keyboard

  /// Full Keyboard Access reaches the item, as it reaches the window's other
  /// buttons, and a click doesn't focus it.
  override var acceptsFirstResponder: Bool {
    item != nil && NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  override var focusRingMaskBounds: NSRect { bounds }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
  }

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      onClick()
    } else {
      super.keyDown(with: event)
    }
  }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  override func accessibilityIdentifier() -> String { item?.identifier ?? "clair.space.new" }
  override func isAccessibilitySelected() -> Bool { isCurrent && item != nil }

  override func accessibilityLabel() -> String? {
    item?.name
      ?? String(
        localized: "New Space", bundle: #bundle,
        comment: "What VoiceOver reads for the space switcher's last button, which makes a Space.")
  }

  override func accessibilityPerformPress() -> Bool {
    guard item != nil else { return false }
    onClick()
    return true
  }
}
