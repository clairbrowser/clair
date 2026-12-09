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
/// Until its own phase (adopt-idiomatic-appkit-window, task group 5) it's an
/// island (D7): the footer places it by constraints, at the width its size
/// function gives, and it sets its items' frames in `layout()`.
final class SpaceSwitcherView: ElementView {
  static let itemWidth: CGFloat = 36
  static let itemHeight: CGFloat = 34
  /// Arc's items overlap by 2 pt: a 34 pt pitch, narrowing with every Space
  /// once they no longer fit.
  static let spacing: CGFloat = -2
  /// Items narrow down to this as Spaces are added; past it, the strip
  /// pushes the plus button out.
  static let minimumItemWidth: CGFloat = 14
  static let dotSize: CGFloat = 8
  static let iconSize: CGFloat = 15

  private weak var actions: (any SpaceActions)?
  private var items: [SpacesLogic.SwitcherItem] = []
  private var views: [SpaceSwitcherItemView] = []
  /// The dot for the Space the New Space form makes, after the items.
  private let newSpaceDot = SpaceSwitcherItemView(item: nil)
  /// The item being dragged, and how far along.
  private var dragged: SpaceID?
  private var dragOffset: CGFloat = 0
  /// The distance between the items' centres, as laid out.
  private var pitch: CGFloat = itemWidth + spacing
  /// The strip is never narrower than its items at their narrowest.
  private lazy var leastWidth = widthAnchor.constraint(greaterThanOrEqualToConstant: 0)

  var isWindowKey = true

  init(actions: (any SpaceActions)?) {
    self.actions = actions
    super.init(.group, identifier: "clair.spaceSwitcher")
    newSpaceDot.isHidden = true
    addSubview(newSpaceDot)
    // Its items narrow, down to their least, before anything else gives way.
    setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    setContentHuggingPriority(.defaultHigh, for: .horizontal)
    leastWidth.isActive = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Shows `items`, and the New Space form's dot after them.
  func show(_ items: [SpacesLogic.SwitcherItem], newSpaceDot shows: Bool) {
    let layoutChanged = items.map(\.spaceID) != self.items.map(\.spaceID) || shows == newSpaceDot.isHidden
    self.items = items
    // Each Space keeps its view, so a press on it survives an update.
    var reused: [SpaceID: SpaceSwitcherItemView] = [:]
    for view in views { if let id = view.item?.spaceID { reused[id] = view } }
    views = items.map { item in
      let view = reused.removeValue(forKey: item.spaceID) ?? makeItemView(item)
      view.item = item
      return view
    }
    for view in reused.values { view.removeFromSuperview() }
    // Back to front as laid out, the dot last, and only when the order
    // changes: a view taken out of its window loses the press it tracks.
    let order = views + [newSpaceDot]
    if subviews != order {
      for view in order where view.superview == nil { addSubview(view) }
      subviews = order
    }
    newSpaceDot.isHidden = !shows
    if dragged.map({ id in !items.contains { $0.spaceID == id } }) ?? false { endDrag() }
    if layoutChanged {
      leastWidth.constant = Self.width(items: items.count, dot: shows, in: 0)
      invalidateIntrinsicContentSize()
      needsLayout = true
    }
  }

  private func makeItemView(_ item: SpacesLogic.SwitcherItem) -> SpaceSwitcherItemView {
    let view = SpaceSwitcherItemView(item: item)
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

  // MARK: Layout

  /// The strip's width in `room`: as wide as its items at 36 pt, or as many
  /// narrower ones as fit, down to 14 pt each. The dot is always 36 pt.
  static func width(items count: Int, dot: Bool, in room: CGFloat) -> CGFloat {
    let gaps = CGFloat(count + (dot ? 1 : 0) - 1) * spacing
    let fixed = dot ? itemWidth : 0
    let ideal = CGFloat(count) * itemWidth + fixed + gaps
    let least = CGFloat(count) * minimumItemWidth + fixed + gaps
    return min(max(room, least), ideal)
  }

  /// As wide as its items at 36 pt; narrower, down to 14 pt each, where its
  /// row has less room.
  override var intrinsicContentSize: NSSize {
    NSSize(
      width: Self.width(items: items.count, dot: !newSpaceDot.isHidden, in: .greatestFiniteMagnitude),
      height: Self.itemHeight)
  }

  /// Lays the items out across the strip, each on the pixels nearest where
  /// it's laid out, so its edges stay sharp (migrate-sidebar-to-appkit D19).
  override func layout() {
    super.layout()
    let dot = !newSpaceDot.isHidden
    let count = CGFloat(max(items.count, 1))
    let fixed = dot ? Self.itemWidth + Self.spacing : 0
    let itemWidth = min(
      Self.itemWidth, max(Self.minimumItemWidth, (bounds.width - fixed - Self.spacing * (count - 1)) / count))
    pitch = itemWidth + Self.spacing
    for (index, view) in views.enumerated() {
      var item = CGRect(x: CGFloat(index) * pitch, y: 0, width: itemWidth, height: Self.itemHeight)
      if view.item?.spaceID == dragged { item.origin.x += dragOffset }
      let rounded = onPixels(item)
      view.layoutX = item.minX - rounded.minX
      view.layoutWidth = itemWidth
      view.frame = rounded
    }
    let last = CGRect(x: CGFloat(views.count) * pitch, y: 0, width: Self.itemWidth, height: Self.itemHeight)
    newSpaceDot.frame = onPixels(last)
  }

  // MARK: The reorder drag

  /// The item follows the pointer along the strip, above the others.
  private func drag(_ spaceID: SpaceID, by translation: CGFloat) {
    // Above the others while it moves. Its layer goes up, not the view: a
    // view taken out of its window, even for a moment, loses the press.
    for view in views { view.layer?.zPosition = view.item?.spaceID == spaceID ? 1 : 0 }
    dragged = spaceID
    dragOffset = translation
    needsLayout = true
  }

  /// Moves the Space to the slot it's dropped on (`SpacesLogic.dragTarget`).
  private func drop(_ spaceID: SpaceID, at translation: CGFloat) {
    // The order and the pitch from the same layout: an update may have
    // changed the Spaces since the last one.
    layoutSubtreeIfNeeded()
    let order = items.map(\.spaceID)
    endDrag()
    guard let from = order.firstIndex(of: spaceID) else { return }
    let to = SpacesLogic.dragTarget(from: from, translation: translation, pitch: pitch, count: order.count)
    if to != from { actions?.moveSpace(spaceID, to: to) }
  }

  private func endDrag() {
    guard dragged != nil else { return }
    dragged = nil
    dragOffset = 0
    for view in views { view.layer?.zPosition = 0 }
    needsLayout = true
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
  /// Where the item starts and how wide it is before rounding, in its own
  /// coordinates: its dot or icon is placed from there, so it lands on its
  /// own nearest pixel (migrate-sidebar-to-appkit D19).
  var layoutX: CGFloat = 0 {
    didSet { if layoutX != oldValue { needsLayout = true } }
  }
  var layoutWidth = SpaceSwitcherView.itemWidth {
    didSet { if layoutWidth != oldValue { needsLayout = true } }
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

  /// The New Space form's dot takes no clicks.
  override func hitTest(_ point: NSPoint) -> NSView? {
    item == nil ? nil : super.hitTest(point)
  }

  private func itemChanged(from old: SpacesLogic.SwitcherItem?) {
    toolTip = item?.name
    if old?.icon != item?.icon || old?.isCurrent != item?.isCurrent || old == nil {
      updateContent()
    }
    updateOpacities()
  }

  // MARK: Drawing

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    content.frame = bounds
    CATransaction.commit()
    updateContent()
  }

  override func setFrameSize(_ newSize: NSSize) {
    let changed = newSize != frame.size
    super.setFrameSize(newSize)
    if changed { needsLayout = true }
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
    let pressed = isPressed ? IconButtonView.pressedOpacity : 1
    let icon = item?.icon != nil && !isCurrent ? Self.otherOpacity : 1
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
    // Where a box `width` wide goes: in the middle of the item as it was laid
    // out, on the window's nearest pixel.
    func left(_ width: CGFloat) -> CGFloat {
      onPixels(CGRect(x: layoutX + (layoutWidth - width) / 2, y: 0, width: width, height: 1)).minX
    }
    var image: CGImage?
    effectiveAppearance.performAsCurrentDrawingAppearance {
      if let icon = item?.icon {
        image = Self.image(
          of: icon, size: size, scale: scale, saturation: isCurrent ? 1 : Self.otherSaturation, left: left)
      } else {
        let color = NSColor.primary(opacity: isCurrent ? Self.currentDotOpacity : Self.otherDotOpacity)
        image = Self.dot(color: color, size: size, scale: scale, left: left(Self.dotSize))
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

  /// The dot, 8 pt across, in the middle, from `left`.
  private static func dot(color: NSColor, size: CGSize, scale: CGFloat, left: CGFloat) -> CGImage? {
    bitmap(size: size, scale: scale) { context in
      context.setFillColor(color.cgColor)
      context.fillEllipse(in: CGRect(x: left, y: (size.height - dotSize) / 2, width: dotSize, height: dotSize))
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
