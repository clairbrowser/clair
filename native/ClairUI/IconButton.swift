// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// An icon button in Clair's style, as in Arc, on `NSButton`: borderless and
/// image only, with a rounded fill that fades in under the pointer, Clair's
/// tooltip, and a grey glyph that dims while disabled or while the window
/// isn't key. Pressed, its fill shrinks a little and its glyph turns nearly
/// opaque (`sidebar`, "Icon controls"). `NSButton` gives it the press, the
/// action, the disabled state, the keyboard and what VoiceOver reads; its
/// intrinsic size is the button's, which is Clair's design
/// (`Metrics.IconButton`), not the glyph's.
///
/// With `makeMenu`, it's a pull-down: the menu opens on the press, under the
/// button, and VoiceOver reads it as a menu button. With `onPress`, it opens
/// something of its own on the press and follows the pointer until the
/// release, as the footer's plus does.
class IconButton: NSButton {
  /// A press of a button with `onPress`: its start, the pointer's moves and
  /// its release, the pointer's place on the screen, how long after the
  /// press, and whether it was on the button.
  enum Press: Equatable {
    case began
    case moved(NSPoint)
    case ended(NSPoint, after: TimeInterval, onButton: Bool)
    /// Esc while the press is held: the press ends choosing nothing.
    case cancelled
  }

  /// What the button shows, in its middle.
  enum Glyph: Equatable {
    case symbol(String, size: CGFloat, weight: NSFont.Weight)
    /// A view that draws itself and takes no events, pinned to the
    /// button's edges. One that's a `TintedGlyph` is told the button's grey.
    case view(NSView)
  }

  var glyph: Glyph {
    didSet { if glyph != oldValue { updateGlyph(from: oldValue) } }
  }
  /// The button's size, which its hover fill takes.
  var buttonSize: NSSize {
    didSet { if buttonSize != oldValue { invalidateIntrinsicContentSize() } }
  }
  var cornerRadius: CGFloat = Metrics.IconButton.cornerRadius {
    didSet { fillLayer.cornerRadius = cornerRadius }
  }
  /// Whether the glyph dims while the window isn't key.
  var dimsWhenInactive = true {
    didSet { if dimsWhenInactive != oldValue { updateGlyphColor() } }
  }
  /// Whether a fill fades in under the pointer.
  var hasHoverBackground = true {
    didSet { if hasHoverBackground != oldValue { updateFill(animated: false) } }
  }
  /// Whether the hover fill fades in and out, or changes at once.
  var fadesHoverBackground = true
  /// Whether a press shrinks its fill and darkens its glyph. A subclass with
  /// a pressed look of its own turns it off.
  var showsPress = true
  /// Whether a press shrinks the whole button, its glyph included, rather
  /// than its fill alone.
  var shrinksWhole = false
  /// Whether the window is key, as its owner reads it from the model.
  var isWindowKey = true {
    didSet { if isWindowKey != oldValue { updateGlyphColor() } }
  }
  /// A fixed colour in place of the dimming greys.
  var foreground: NSColor? {
    didSet { if foreground != oldValue { updateGlyphColor() } }
  }
  /// The glyph's colour while pressed, where making its resting one more
  /// opaque won't do: a semantic colour, for a vibrant glyph.
  var pressedForeground: NSColor?
  /// The tooltip, and what VoiceOver reads unless `accessibilityText` says
  /// otherwise.
  var help = "" {
    didSet { if help != oldValue { updateTooltip() } }
  }
  var shortcut: [String] = [] {
    didSet { if shortcut != oldValue { updateTooltip() } }
  }
  /// Whether `help` shows as a tooltip under the pointer.
  var showsTooltip = true {
    didSet { if showsTooltip != oldValue { updateTooltip() } }
  }
  /// What VoiceOver reads, where it isn't the tooltip.
  var accessibilityText: String?
  /// What a click does.
  var onClick: () -> Void = {}
  /// Builds the menu, as it opens, for a pull-down.
  var makeMenu: (() -> NSMenu?)?
  /// What a press does, in place of a click: called as it begins, as the
  /// pointer moves and at the release. The keyboard and VoiceOver begin it
  /// alone.
  var onPress: ((Press) -> Void)?
  /// Whether VoiceOver reads it as a menu button named `help`, as a
  /// pull-down.
  var isMenuButton = false
  /// Whether the menu or popover it opens is open: it looks held meanwhile,
  /// drawn pressed with its fill showing, wherever the pointer is, and shows
  /// no tooltip.
  var isOpen = false {
    didSet {
      guard isOpen != oldValue else { return }
      isPressed = isDown || isOpen
      updateFill(animated: true)
      updateTooltip()
    }
  }
  /// Whether its fill shows wherever the pointer is, as a row's button's while
  /// the pointer is over the row.
  var holdsFill = false {
    didSet { if holdsFill != oldValue { updateFill(animated: false) } }
  }
  /// The hover fill's colour.
  var hoverColor = SidebarFill.hoverColor
  /// Whether VoiceOver reads it as a pull-down.
  var isPullDown: Bool { makeMenu != nil || isMenuButton }
  /// How much of the button shows while it's disabled, with its fainter
  /// glyph.
  var opacityWhenDisabled = IconButton.disabledOpacity {
    didSet { if opacityWhenDisabled != oldValue { updateLook() } }
  }
  /// Whether clicks pass through the button to what's behind it, while it
  /// looks as it does.
  var ignoresClicks = false

  /// How much of a disabled button shows.
  static let disabledOpacity: CGFloat = 0.5
  /// How much shows of a pressed control that dims rather than shrink its
  /// fill: a tile, a pill or a badge, on `IconButton` or not.
  static let pressedOpacity: CGFloat = 0.75
  /// How fast the hover fill fades.
  static let hoverFade: CFTimeInterval = 0.15
  /// The size of a pressed button's fill, about its middle, and how fast the
  /// press comes and goes, the glyph's colour with it.
  static let pressedScale: CGFloat = 0.93
  static let pressDuration: CFTimeInterval = 0.15
  /// The gap between a pull-down and its menu, and the menu's own room
  /// around its items.
  static let menuGap: CGFloat = 3
  static let menuPadding: CGFloat = 5

  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.hoverChanged($0) }

  /// Whether the press that began on the button is over it.
  private var isDown = false {
    didSet { isPressed = isDown || isOpen }
  }

  /// Whether the button is drawn pressed: under a press, or while what it
  /// opens is open.
  private(set) var isPressed = false {
    didSet {
      guard isPressed != oldValue else { return }
      if showsPress { showPress() }
      pressChanged()
    }
  }

  /// Called as the button is drawn pressed or not, for a subclass that draws
  /// some or all of the press itself.
  func pressChanged() {}

  /// The hover fill, under what the button draws: a layer of its own, so it
  /// shrinks while the glyph stays.
  let fillLayer = CALayer()
  /// How far the glyph's colour is from resting, at 0, to pressed, at 1.
  @objc private dynamic var press: CGFloat = 0 {
    didSet { if press != oldValue { updateGlyphColor() } }
  }
  /// The system's Reduce Motion, which tests set.
  var pressReducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  init(glyph: Glyph, size: NSSize) {
    self.glyph = glyph
    buttonSize = size
    super.init(frame: NSRect(origin: .zero, size: size))
    title = ""
    isBordered = false
    bezelStyle = .regularSquare
    imagePosition = .imageOnly
    imageScaling = .scaleNone
    setButtonType(.momentaryChange)
    if let cell = cell as? NSButtonCell {
      // The button shows its press, and dims while disabled, below.
      cell.highlightsBy = []
      cell.imageDimsWhenDisabled = false
    }
    target = self
    action = #selector(clicked)
    wantsLayer = true
    fillLayer.cornerRadius = cornerRadius
    fillLayer.cornerCurve = .continuous
    // Under the glyph's view, wherever AppKit puts that among the layers.
    fillLayer.zPosition = -1
    layer?.addSublayer(fillLayer)
    translatesAutoresizingMaskIntoConstraints = false
    addSubview(dragAreaMarker)
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    updateGlyph(from: nil)
    updateLook()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override class var cellClass: AnyClass? {
    get { Cell.self }
    set {}
  }

  /// Tells the button when its cell is drawn pressed, which is while the
  /// press that began on it is over it.
  private final class Cell: NSButtonCell {
    override func highlight(_ flag: Bool, withFrame cellFrame: NSRect, in controlView: NSView) {
      super.highlight(flag, withFrame: cellFrame, in: controlView)
      (controlView as? IconButton)?.isDown = flag
    }
  }

  @objc private func clicked() {
    onClick()
  }

  // MARK: Look

  override var intrinsicContentSize: NSSize { buttonSize }
  /// The button's frame is its alignment rectangle: it has no bezel.
  override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }
  override var mouseDownCanMoveWindow: Bool { false }

  override var isEnabled: Bool {
    didSet {
      guard isEnabled != oldValue else { return }
      if !isEnabled { isDown = false }
      updateLook()
      refreshWindowDragArea()
    }
  }

  /// Makes AppKit work out again which parts of the title bar move the
  /// window. An enabled button blocks a window drag and a disabled one
  /// doesn't, but AppKit keeps the area it last worked out until a view in
  /// the window is hidden or shown, so a button enabled after its window
  /// showed, such as back once a page loads, still let the press drag the
  /// window. Hiding and showing an empty view, in the same turn, draws
  /// nothing.
  private func refreshWindowDragArea() {
    guard window != nil else { return }
    dragAreaMarker.isHidden = true
    dragAreaMarker.isHidden = false
  }

  /// An empty view, for `refreshWindowDragArea`.
  private let dragAreaMarker = NSView(frame: .zero)

  /// The glyph's grey at rest, dimmed while disabled or in a window that
  /// isn't key.
  private var grey: NSColor {
    isEnabled && (isWindowKey || !dimsWhenInactive) ? GlyphInk.restingColor : .tertiaryLabelColor
  }

  /// The glyph's colour, `foreground` or the grey, as the press has it now.
  var glyphColor: NSColor {
    if let pressedForeground, press > 0 { return pressedForeground }
    return GlyphInk.color(foreground ?? grey, press: press)
  }

  private func updateGlyph(from old: Glyph?) {
    if case .view(let view)? = old { view.removeFromSuperview() }
    switch glyph {
    case .symbol(let name, let size, let weight):
      image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
    case .view(let view):
      image = nil
      addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
    updateLook()
  }

  /// Its opacity while nothing presses it: dimmed while it's off.
  var restingOpacity: CGFloat { isEnabled ? 1 : opacityWhenDisabled }

  private func updateLook() {
    alphaValue = restingOpacity
    updateGlyphColor()
    updateFill(animated: false)
  }

  private func updateGlyphColor() {
    let color = glyphColor
    contentTintColor = color
    if case .view(let view as TintedGlyph) = glyph { view.tint = color }
  }

  private func updateFill(animated: Bool) {
    let isShown = (hover.isHovered || isOpen || holdsFill) && isEnabled && hasHoverBackground
    var color: CGColor?
    effectiveAppearance.performAsCurrentDrawingAppearance {
      // At alpha 0 otherwise, so the fade doesn't pass through grey.
      color = isShown ? hoverColor.cgColor : hoverColor.cgColor.copy(alpha: 0)
    }
    guard fillLayer.backgroundColor != color else { return }
    if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let fade = CABasicAnimation(keyPath: "backgroundColor")
      fade.fromValue = fillLayer.presentation()?.backgroundColor ?? fillLayer.backgroundColor
      fade.toValue = color
      fade.duration = Self.hoverFade
      fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
      fillLayer.add(fade, forKey: "hover")
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fillLayer.backgroundColor = color
    CATransaction.commit()
  }

  // MARK: The press

  /// Whether a change of the press is animated.
  var animatesPress: Bool { window != nil && !pressReducesMotion() }

  /// Shrinks the fill, or the whole button, and darkens the glyph, or puts
  /// them back.
  private func showPress() {
    let animated = animatesPress
    if shrinksWhole, let layer {
      Self.shrinkContents(of: layer, isPressed, animated: animated)
    } else {
      Self.shrink(fillLayer, isPressed, animated: animated)
    }
    let end: CGFloat = isPressed ? 1 : 0
    guard animated else {
      press = end
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.pressDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      animator().press = end
    }
  }

  override class func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
    key == #keyPath(press) ? CABasicAnimation() : super.defaultAnimation(forKey: key)
  }

  /// Draws `layer` at a pressed fill's size about its anchor point, or at its
  /// own, from the size it shows at now.
  static func shrink(_ layer: CALayer, _ isPressed: Bool, animated: Bool) {
    change(layer, "transform.scale", to: isPressed ? pressedScale : 1, animated: animated)
  }

  /// Draws all that a view's `layer` holds at a pressed button's size about
  /// the view's middle, or at its own, from the size it shows at now.
  static func shrinkContents(of layer: CALayer, _ isPressed: Bool, animated: Bool) {
    change(
      layer, "sublayerTransform", to: NSValue(caTransform3D: contentsTransform(of: layer, isPressed)), animated: animated)
  }

  /// What `shrinkContents` gives the layer, which a change of the view's
  /// size changes too.
  static func contentsTransform(of layer: CALayer, _ isPressed: Bool) -> CATransform3D {
    layer.scaling(isPressed ? pressedScale : 1, about: CGPoint(x: layer.bounds.midX, y: layer.bounds.midY))
  }

  private static func change(_ layer: CALayer, _ keyPath: String, to value: Any, animated: Bool) {
    if animated {
      let animation = CABasicAnimation(keyPath: keyPath)
      animation.fromValue = (layer.presentation() ?? layer).value(forKeyPath: keyPath)
      animation.toValue = value
      animation.duration = pressDuration
      animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
      layer.add(animation, forKey: "press")
    } else {
      layer.removeAnimation(forKey: "press")
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.setValue(value, forKeyPath: keyPath)
    CATransaction.commit()
  }

  /// The fill is a layer in the button's own bounds, placed by its middle, as
  /// it may be shrunk; so is the whole button's press.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fillLayer.bounds = CGRect(origin: .zero, size: bounds.size)
    fillLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
    if shrinksWhole, let layer { layer.sublayerTransform = Self.contentsTransform(of: layer, isPressed) }
    CATransaction.commit()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateFill(animated: false)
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

  /// The pointer came over the button or left it. A subclass that
  /// overrides it calls `super`.
  func hoverChanged(_ isHovered: Bool) {
    updateFill(animated: fadesHoverBackground)
    updateTooltip()
  }

  /// The app's tooltip, which tests replace.
  var tooltips = TooltipCenter.shared
  /// Whether the button put away the tooltip of a control under it.
  private var holdsTooltipsBack = false

  /// Clair's tooltip, never the system's (`sidebar`). A button with no
  /// tooltip shows none from a control under it either, as a pane header's
  /// button under a button over the page, and gives it back as the pointer leaves:
  /// owning the tooltip for a moment, then leaving, has the control under
  /// the pointer show its own after its delay.
  private func updateTooltip() {
    let center = tooltips
    let tooltip = showsTooltip && !isOpen ? Tooltip(text: help, shortcut: shortcut) : nil
    if hover.isHovered, tooltip == nil {
      center.pointer(isOver: false, self, tooltip: nil)
      center.dismiss()
      holdsTooltipsBack = true
      return
    }
    if holdsTooltipsBack {
      holdsTooltipsBack = false
      center.pointer(isOver: true, self, tooltip: Tooltip(text: help), delay: .seconds(3600))
      center.pointer(isOver: false, self, tooltip: nil)
    }
    center.pointer(isOver: hover.isHovered, self, tooltip: tooltip)
  }

  // MARK: Clicks

  /// A disabled button takes no clicks: what's behind it does.
  override func hitTest(_ point: NSPoint) -> NSView? {
    isEnabled && !ignoresClicks && super.hitTest(point) != nil ? self : nil
  }

  /// A click acts in a window that isn't key too, so one click is enough
  /// in a window in the background.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    if onPress != nil {
      trackPress(from: event)
      return
    }
    guard makeMenu != nil else {
      super.mouseDown(with: event)
      return
    }
    openMenu()
  }

  /// Begins the press, then follows the pointer until the release.
  private func trackPress(from down: NSEvent) {
    guard let onPress, let window else { return }
    onPress(.began)
    window.trackEvents(
      matching: [.leftMouseDragged, .leftMouseUp, .keyDown], timeout: NSEvent.foreverDuration, mode: .eventTracking
    ) { event, stop in
      guard let event else {
        stop.pointee = true
        return
      }
      MainActor.assumeIsolated {
        if event.type == .keyDown {
          // Esc ends the press; other keys go where they would have.
          if event.keyCode == 53 {
            onPress(.cancelled)
            stop.pointee = true
          } else {
            NSApp.sendEvent(event)
          }
          return
        }
        let point =
          event.window.map { $0.convertPoint(toScreen: event.locationInWindow) }
          ?? SystemInput.current.pointer(for: window)
        guard event.type == .leftMouseUp else {
          onPress(.moved(point))
          return
        }
        let local = window.convertPoint(fromScreen: point)
        let onButton = bounds.contains(convert(local, from: nil))
        onPress(.ended(point, after: event.timestamp - down.timestamp, onButton: onButton))
        stop.pointee = true
      }
    }
    hover.update()
  }

  private func openMenu() {
    guard let menu = makeMenu?(), window != nil else { return }
    menu.update()
    popUp(menu, at: menuPlace(menu))
  }

  /// Opens `menu` with its top-leading corner at `point`, the button held
  /// until it closes.
  final func popUp(_ menu: NSMenu, at point: NSPoint) {
    menu.followWindow(of: self)
    isOpen = true
    menu.popUp(positioning: nil, at: point, in: self)
    isOpen = false
    // The menu took the pointer's events.
    hover.update()
  }

  /// Where a pull-down's menu opens: under the button, or over it where the
  /// screen has no room below, with its items lined up with the button's
  /// leading edge.
  func menuPlace(_ menu: NSMenu) -> NSPoint {
    let below = isFlipped ? bounds.maxY + Self.menuGap + Self.menuPadding : -Self.menuGap - Self.menuPadding
    let above =
      isFlipped
      ? -Self.menuGap + Self.menuPadding - menu.size.height : bounds.maxY + Self.menuGap - Self.menuPadding + menu.size.height
    let bottom = window.map { $0.convertPoint(toScreen: convert(NSPoint(x: 0, y: below), to: nil)).y - menu.size.height }
    let fits = bottom ?? 0 >= window?.screen?.visibleFrame.minY ?? 0
    return NSPoint(x: -Self.menuPadding, y: fits ? below : above)
  }

  // MARK: The keyboard

  /// Full keyboard access reaches the button, and a click doesn't focus it.
  override var acceptsFirstResponder: Bool {
    isEnabled && NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
  }

  override func performClick(_ sender: Any?) {
    if let onPress {
      onPress(.began)
      return
    }
    guard makeMenu != nil else {
      super.performClick(sender)
      return
    }
    openMenu()
  }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { isPullDown ? .menuButton : .button }
  /// A pull-down's name is its title; empty, rather than nil, keeps its
  /// symbol's own description ("add") from standing in for a label.
  override func accessibilityLabel() -> String? { isPullDown ? "" : accessibilityText ?? help }
  override func accessibilityTitle() -> String? { isPullDown ? help : nil }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The button itself, wherever on it, as VoiceOver and XCUITest ask what's
  /// under a point, rather than its cell.
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// The button's own frame: a button's default is a point larger each side.
  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    guard isEnabled else { return false }
    if let onPress {
      // After the accessibility call returns, as a menu's.
      DispatchQueue.main.async { onPress(.began) }
      return true
    }
    guard makeMenu != nil else {
      onClick()
      return true
    }
    // After the accessibility call returns: the menu runs its own loop.
    DispatchQueue.main.async { [weak self] in self?.openMenu() }
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool {
    isPullDown ? accessibilityPerformPress() : super.accessibilityPerformShowMenu()
  }
}

/// A glyph view that takes its button's colour.
@MainActor
protocol TintedGlyph: NSView {
  var tint: NSColor { get set }
}
