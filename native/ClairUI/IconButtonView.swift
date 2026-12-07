// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A square button in Clair's style, as in Arc: a grey glyph, a rounded hover
/// background that fades in under the pointer, Clair's tooltip, and dimmed
/// while disabled or while the window isn't key (migrate-sidebar-to-appkit
/// D16).
class IconButtonView: NSControl {
  /// What the button shows, in its middle.
  enum Glyph: Equatable {
    case symbol(String, size: CGFloat, weight: NSFont.Weight)
    /// A view that draws itself and takes no events. One that's a
    /// `TintedGlyph` is told the button's grey.
    case view(NSView)
  }

  /// How much of a disabled button, and of a pressed one, shows.
  static let disabledOpacity: CGFloat = 0.5
  static let pressedOpacity: CGFloat = 0.75
  /// The hover background's share of the label colour.
  static let hoverOpacity: CGFloat = 0.08
  /// How fast it fades.
  static let hoverFade: CFTimeInterval = 0.15

  var glyph: Glyph {
    didSet { if glyph != oldValue { updateGlyph(from: oldValue) } }
  }
  var buttonSize: NSSize {
    didSet { if buttonSize != oldValue { invalidateIntrinsicContentSize() } }
  }
  var cornerRadius: CGFloat = Metrics.IconButton.cornerRadius {
    didSet { chrome.cornerRadius = cornerRadius }
  }
  /// Whether the glyph dims while the window isn't key. The tab row's buttons
  /// don't: the row has its own inactive styling.
  var dimsWhenInactive = true {
    didSet { if dimsWhenInactive != oldValue { updateLook() } }
  }
  /// Whether a background fades in under the pointer.
  var hasHoverBackground = true {
    didSet { if hasHoverBackground != oldValue { updateLook() } }
  }
  /// Whether the whole button dims while pressed. A subclass that dims only
  /// part of it does so itself.
  var dimsWhenPressed = true {
    didSet { if dimsWhenPressed != oldValue { updateLook() } }
  }
  /// Whether the window is key, as its owner tells it.
  var isWindowKey = true {
    didSet { if isWindowKey != oldValue { updateLook() } }
  }
  /// A fixed colour in place of the dimming greys.
  var foreground: NSColor? {
    didSet { if foreground != oldValue { updateLook() } }
  }
  /// The tooltip, and what VoiceOver reads unless `accessibilityText` says
  /// otherwise.
  var help = "" {
    didSet { if help != oldValue { updateTooltip() } }
  }
  var shortcut: [String] = [] {
    didSet { if shortcut != oldValue { updateTooltip() } }
  }
  /// Whether `help` shows as a tooltip under the pointer. Peek's Close shows
  /// none while it asks to confirm (migrate-window-to-appkit D15).
  var showsTooltip = true {
    didSet { if showsTooltip != oldValue { updateTooltip() } }
  }
  /// What VoiceOver reads, where it isn't the tooltip: Peek's Expand reads
  /// "Expand Peek into a tab" under its "Expand" (D15).
  var accessibilityText: String?
  var onClick: () -> Void = {}
  /// Whether clicks pass through the button, as SwiftUI's
  /// `allowsHitTesting(false)`, while it looks as it does.
  var ignoresClicks = false

  private let chrome = CALayer()
  private let symbol = SymbolView()
  /// What dims as a whole while disabled or pressed: the background and the
  /// glyph.
  private let content = ContentView()
  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.hoverChanged($0) }

  /// Whether a press that began here may still click.
  private var isTracking = false

  /// Whether the button is drawn pressed.
  var isPressed = false {
    didSet { if isPressed != oldValue { updateLook() } }
  }

  init(glyph: Glyph, size: NSSize) {
    self.glyph = glyph
    buttonSize = size
    super.init(frame: NSRect(origin: .zero, size: size))
    wantsLayer = true
    content.wantsLayer = true
    content.frame = bounds
    content.autoresizingMask = [.width, .height]
    chrome.cornerRadius = cornerRadius
    chrome.cornerCurve = .continuous
    chrome.opacity = 0
    content.layer?.addSublayer(chrome)
    content.addSubview(symbol)
    addSubview(content)
    updateGlyph(from: nil)
    updateLook()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  // MARK: Look

  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize { buttonSize }
  override var mouseDownCanMoveWindow: Bool { false }

  override var isEnabled: Bool {
    didSet {
      guard isEnabled != oldValue else { return }
      // A press that began before the button went off does nothing.
      if !isEnabled {
        isTracking = false
        isPressed = false
      }
      updateLook()
      refreshWindowDragArea()
    }
  }

  /// Makes AppKit work out again which parts of the title bar move the
  /// window. An enabled button blocks a window drag and a disabled one
  /// doesn't, but AppKit keeps the area it last worked out until a view in
  /// the window is hidden or shown, so a button enabled after its window
  /// showed, such as back once a page loads, still let the press drag the
  /// window. Hiding and showing the content, in the same turn, draws nothing.
  private func refreshWindowDragArea() {
    guard window != nil else { return }
    content.isHidden = true
    content.isHidden = false
  }

  /// The glyph's grey, dimmed while disabled or in a window that isn't key.
  private var grey: NSColor {
    isEnabled && (isWindowKey || !dimsWhenInactive) ? .secondaryLabelColor : .tertiaryLabelColor
  }

  /// The glyph's colour: `foreground`, or the grey.
  var glyphColor: NSColor { foreground ?? grey }

  private func updateGlyph(from old: Glyph?) {
    if case .view(let view)? = old { view.removeFromSuperview() }
    switch glyph {
    case .symbol(let name, let size, let weight):
      symbol.isHidden = false
      symbol.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
    case .view(let view):
      symbol.isHidden = true
      view.frame = content.bounds
      view.autoresizingMask = [.width, .height]
      content.addSubview(view)
      (view as? TintedGlyph)?.tint = glyphColor
    }
    needsLayout = true
  }

  private func updateLook() {
    content.alphaValue = (isEnabled ? 1 : Self.disabledOpacity) * (isPressed && dimsWhenPressed ? Self.pressedOpacity : 1)
    updateColors()
    updateChrome(animated: false)
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      chrome.backgroundColor = NSColor.labelColor.cgColor
      CATransaction.commit()
    }
    symbol.color = glyphColor
    if case .view(let view as TintedGlyph) = glyph { view.tint = glyphColor }
  }

  private func updateChrome(animated: Bool) {
    let opacity = Float(hover.isHovered && isEnabled && hasHoverBackground ? Self.hoverOpacity : 0)
    guard chrome.opacity != opacity else { return }
    CATransaction.begin()
    if animated {
      CATransaction.setAnimationDuration(Self.hoverFade)
      CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
    } else {
      CATransaction.setDisableActions(true)
    }
    chrome.opacity = opacity
    CATransaction.commit()
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    chrome.frame = content.bounds
    CATransaction.commit()
    symbol.place(in: content.bounds)
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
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

  func hoverChanged(_ isHovered: Bool) {
    updateChrome(animated: true)
    updateTooltip()
  }

  /// Whether the button put away the tooltip of a control under it.
  private var holdsTooltipsBack = false

  private func updateTooltip() {
    let center = TooltipCenter.shared
    let tooltip = showsTooltip ? Tooltip(text: help, shortcut: shortcut) : nil
    if hover.isHovered, tooltip == nil {
      // A button with no tooltip shows none from a control under it either,
      // as a pane header's button under Peek's Confirm.
      center.pointer(isOver: false, self, tooltip: nil)
      center.dismiss()
      holdsTooltipsBack = true
      return
    }
    if holdsTooltipsBack {
      // And gives it back as the pointer leaves, or as it shows its own:
      // owning the tooltip for a moment, then leaving, has the control under
      // the pointer show its own after its delay.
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

  /// A click acts in a window that isn't key too, as a SwiftUI button's.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTracking = isEnabled
    isPressed = isTracking
  }

  override func mouseDragged(with event: NSEvent) {
    isPressed = isTracking && contains(event)
  }

  override func mouseUp(with event: NSEvent) {
    let clicked = isTracking && contains(event)
    isTracking = false
    isPressed = false
    if clicked { onClick() }
  }

  private func contains(_ event: NSEvent) -> Bool {
    bounds.contains(convert(event.locationInWindow, from: nil))
  }

  // MARK: The keyboard

  /// Full keyboard access reaches the button, and a click doesn't focus it.
  override var acceptsFirstResponder: Bool {
    isEnabled && NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }

  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() { bounds.fill() }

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
  override func accessibilityLabel() -> String? { accessibilityText ?? help }
  override func isAccessibilityEnabled() -> Bool { isEnabled }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The button itself, wherever on it. A control's default asks its cell,
  /// and this one has none, so it answered nothing: VoiceOver and XCUITest,
  /// which ask what's under a point, then missed the button. While the
  /// sidebar was a SwiftUI hosting view, that view answered for it.
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// The button's own frame: a control's default is a point larger each side.
  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    guard isEnabled else { return false }
    onClick()
    return true
  }

  /// The background and the glyph, which take no clicks of their own.
  private final class ContentView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
}

/// A glyph view that takes its button's colour.
@MainActor
protocol TintedGlyph: NSView {
  var tint: NSColor { get set }
}

/// A pull-down menu in the icon buttons' style: the same hover background,
/// grey and dimming, with a menu that opens on the press.
final class IconMenuButtonView: IconButtonView {
  /// Builds the menu, as it opens.
  var makeMenu: () -> NSMenu? = { nil }

  /// The gap between the button and its menu, and the menu's own room around
  /// its items.
  static let menuGap: CGFloat = 3
  static let menuPadding: CGFloat = 5

  override func mouseDown(with event: NSEvent) {
    openMenu()
  }

  override func mouseDragged(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {}

  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " {
      openMenu()
    } else {
      super.keyDown(with: event)
    }
  }

  /// Opens the menu under the button, or over it where the screen has no
  /// room below.
  private func openMenu() {
    guard let menu = makeMenu(), let window else { return }
    menu.update()
    // Where the first item's corner goes, as a SwiftUI menu's: as far out of
    // the button's leading edge as the menu's room around its items.
    let below = bounds.maxY + Self.menuGap + Self.menuPadding
    let above = -Self.menuGap + Self.menuPadding - menu.size.height
    let bottom = window.convertPoint(toScreen: convert(NSPoint(x: 0, y: below), to: nil)).y - menu.size.height
    let fits = bottom >= window.screen?.visibleFrame.minY ?? 0
    isPressed = true
    menu.popUp(positioning: nil, at: NSPoint(x: -Self.menuPadding, y: fits ? below : above), in: self)
    isPressed = false
    // The menu took the pointer's events.
    hover.update()
  }

  override func accessibilityRole() -> NSAccessibility.Role? { .menuButton }
  override func accessibilityLabel() -> String? { nil }
  override func accessibilityTitle() -> String? { help }

  override func accessibilityPerformPress() -> Bool {
    guard isEnabled else { return false }
    // After the accessibility call returns: the menu runs its own loop.
    DispatchQueue.main.async { [weak self] in self?.openMenu() }
    return true
  }

  override func accessibilityPerformShowMenu() -> Bool { accessibilityPerformPress() }
}
