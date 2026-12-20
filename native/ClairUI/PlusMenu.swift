// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

// The footer's plus menu (match-arc-plus-menu): a popover of Clair's own, as
// Arc's, in a child panel that takes the keyboard while it shows.

/// What the plus menu's rows ask the window to do.
@MainActor
protocol PlusMenuActions: AnyObject {
  func beginNewSpace()
  func newFolder()
  func newTab()
}

extension BrowserWindowController: PlusMenuActions {}

/// The plus menu's highlighted row, which Return chooses (D3): the last row
/// as it opens, the row under the pointer, none once the pointer has been
/// over the rows and left them, and Up and Down stepping over the rows and
/// going round, but doing nothing while none is highlighted, as in Arc.
struct PlusMenuHighlight: Equatable {
  let rowCount: Int
  private(set) var row: Int?
  /// Whether the pointer has been over a row: until then, leaving keeps the
  /// first highlight, as the pointer starts on the button.
  private var hasBeenOverRows = false

  init(rowCount: Int) {
    self.rowCount = rowCount
    row = rowCount > 0 ? rowCount - 1 : nil
  }

  /// The pointer is over row `row`, or over none of them.
  mutating func pointer(over row: Int?) {
    if let row, (0..<rowCount).contains(row) {
      self.row = row
      hasBeenOverRows = true
    } else if hasBeenOverRows {
      self.row = nil
    }
  }

  /// Up (-1) or Down (1).
  mutating func move(by delta: Int) {
    guard let row, rowCount > 0 else { return }
    self.row = ((row + delta) % rowCount + rowCount) % rowCount
  }
}

/// What the release of the press that opened the plus menu does (D5).
enum PlusMenuRelease: Equatable {
  case choose, keepOpen, close

  /// Over a row, it chooses it; a quick click, still on the button, leaves
  /// the popover open; anywhere else it closes it.
  static func of(overRow: Bool, onButton: Bool, after elapsed: TimeInterval) -> PlusMenuRelease {
    if overRow { return .choose }
    return onButton && elapsed < Metrics.PlusMenu.clickTime ? .keepOpen : .close
  }
}

/// The plus menu's colours (D2), resolved for the appearance they're drawn
/// in: an opaque surface, and the highlight and the line tinted with the
/// Mac's accent colour, where Arc's take the Space's.
enum PlusMenuFill {
  static let surface = NSColor(name: nil) {
    $0.isDark
      ? NSColor(srgbRed: 0x16 / 255, green: 0x16 / 255, blue: 0x19 / 255, alpha: 1)
      : NSColor(srgbRed: 0xFB / 255, green: 0xFB / 255, blue: 0xFD / 255, alpha: 1)
  }
  /// The accent colour's share of the highlight and the line, as Arc's.
  static let highlight = NSColor(name: nil) {
    surface.mix(with: .controlAccentColor, by: $0.isDark ? 0.43 : 0.3)
  }
  static let line = highlight
  static let shortcut = NSColor(name: nil) {
    $0.isDark ? NSColor(white: 1, alpha: 0.33) : surface.mix(with: .controlAccentColor, by: 0.45)
  }
}

// MARK: The panel

/// The plus menu's window (D1): a borderless child of the browser window
/// above the footer, that takes the keyboard while it shows and stands for
/// the browser window meanwhile, which stays main and is drawn as key.
final class PlusMenuPanel: NSPanel, StandsForParentWhileKey {
  /// Esc where the content doesn't take it.
  var onEscape: (() -> Void)?

  init() {
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    becomesKeyOnlyIfNeeded = false
    animationBehavior = .none
    collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
    setAccessibilityIdentifier("clair.plusMenuPanel")
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  override func cancelOperation(_ sender: Any?) {
    onEscape?()
  }
}

/// The plus menu's content (D2, D3, D5): the surface with its arrow, and the
/// rows over it in a column, with a line between groups. It takes the
/// pointer, the keys and the clicks, and VoiceOver reads it as a menu of
/// items. Its items are the window's for its whole life, as a window's
/// profile is, so it's given them as it's made rather than reading them
/// from the model.
final class PlusMenuView: ElementView {
  /// A row was chosen.
  var onChoose: ((SpacesLogic.PlusMenuItem) -> Void)?
  var onEscape: (() -> Void)?
  /// The arrow tip's x, in the view's coordinates.
  var tipX: CGFloat {
    get { surface.tipX }
    set { surface.tipX = newValue }
  }

  private let surface = PlusMenuSurfaceView()
  private let column = NSStackView()
  /// The items shown, the line included, and the rows' views.
  let items: [SpacesLogic.PlusMenuItem]
  private(set) var rows: [PlusMenuRowView] = []
  private(set) var highlight = PlusMenuHighlight(rowCount: 0) {
    didSet { if highlight.row != oldValue.row { highlightChanged() } }
  }
  /// The row the press began on, which its release over it chooses.
  private var pressedRow: Int?
  private var trackingArea: NSTrackingArea?

  init(items: [SpacesLogic.PlusMenuItem]) {
    self.items = items
    super.init(.menu, identifier: "clair.plusMenu")
    wantsLayer = true
    addSubview(constrained: surface)
    column.orientation = .vertical
    column.alignment = .width
    column.spacing = 0
    addSubview(constrained: column)
    let pad = Metrics.PlusMenu.padding
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: leadingAnchor), surface.trailingAnchor.constraint(equalTo: trailingAnchor),
      surface.topAnchor.constraint(equalTo: topAnchor), surface.bottomAnchor.constraint(equalTo: bottomAnchor),
      column.leadingAnchor.constraint(equalTo: leadingAnchor), column.trailingAnchor.constraint(equalTo: trailingAnchor),
      column.topAnchor.constraint(equalTo: topAnchor, constant: pad),
      column.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -pad - Metrics.PlusMenu.arrowHeight),
    ])
    for item in items {
      if item == .divider {
        column.addArrangedSubview(PlusMenuLineView())
        continue
      }
      let index = rows.count
      let row = PlusMenuRowView(item: item)
      row.onAccessibilityPress = { [weak self] in self?.choose(index) }
      rows.append(row)
      column.addArrangedSubview(row)
    }
    highlight = PlusMenuHighlight(rowCount: rows.count)
    highlightChanged()
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var acceptsFirstResponder: Bool { true }

  // MARK: The highlight

  private func highlightChanged() {
    for (index, row) in rows.enumerated() { row.setAccessibilitySelected(index == highlight.row) }
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let inset = Metrics.PlusMenu.highlightInset
    surface.highlightRect = highlight.row.map { index in
      let frame = rows[index].convert(rows[index].bounds, to: surface)
      return NSRect(x: inset, y: frame.minY, width: bounds.width - 2 * inset, height: frame.height)
    }
  }

  /// The row under `point`, in the view's coordinates.
  func row(at point: NSPoint) -> Int? {
    rows.firstIndex { $0.convert($0.bounds, to: self).contains(point) }
  }

  /// The pointer moved to `point`, in the view's coordinates, or left.
  func pointerMoved(to point: NSPoint?) {
    highlight.pointer(over: point.flatMap(row(at:)))
  }

  func moveHighlight(by delta: Int) {
    highlight.move(by: delta)
  }

  /// Chooses row `index`.
  func choose(_ index: Int) {
    guard rows.indices.contains(index) else { return }
    onChoose?(rows[index].item)
  }

  // MARK: The pointer

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let trackingArea { removeTrackingArea(trackingArea) }
    let area = NSTrackingArea(
      rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
    addTrackingArea(area)
    trackingArea = area
  }

  override func mouseMoved(with event: NSEvent) {
    pointerMoved(to: convert(event.locationInWindow, from: nil))
  }

  override func mouseEntered(with event: NSEvent) {
    pointerMoved(to: convert(event.locationInWindow, from: nil))
  }

  override func mouseExited(with event: NSEvent) {
    pointerMoved(to: nil)
  }

  override func mouseDown(with event: NSEvent) {
    pressedRow = row(at: convert(event.locationInWindow, from: nil))
  }

  override func mouseDragged(with event: NSEvent) {
    pointerMoved(to: convert(event.locationInWindow, from: nil))
  }

  override func mouseUp(with event: NSEvent) {
    defer { pressedRow = nil }
    let row = row(at: convert(event.locationInWindow, from: nil))
    guard let row, row == pressedRow else { return }
    choose(row)
  }

  // MARK: The keys

  override func keyDown(with event: NSEvent) {
    interpretKeyEvents([event])
  }

  override func moveUp(_ sender: Any?) { moveHighlight(by: -1) }
  override func moveDown(_ sender: Any?) { moveHighlight(by: 1) }

  override func insertNewline(_ sender: Any?) {
    if let row = highlight.row { choose(row) }
  }

  override func cancelOperation(_ sender: Any?) {
    onEscape?()
  }

  /// Other keys do nothing, without the system's beep.
  override func insertText(_ insertString: Any) {}
  override func doCommand(by selector: Selector) {}

  // MARK: Accessibility

  override func accessibilityChildren() -> [Any]? { rows }
}

/// The surface and its arrow, one drawn shape (D2), and the highlight
/// behind the highlighted row.
final class PlusMenuSurfaceView: NSView {
  var tipX: CGFloat = 0 {
    didSet { if tipX != oldValue { shapeChanged() } }
  }
  var highlightRect: NSRect? {
    didSet { if highlightRect != oldValue { needsDisplay = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    // Drawn again at a new size, as the shape is the bounds'.
    layerContentsRedrawPolicy = .duringViewResize
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The body: the bounds above the arrow.
  private var body: NSRect {
    NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - Metrics.PlusMenu.arrowHeight))
  }

  /// The body's rounded rectangle joined to the arrow under it.
  var shape: NSBezierPath {
    typealias M = Metrics.PlusMenu
    let path = NSBezierPath(roundedRect: body, xRadius: M.cornerRadius, yRadius: M.cornerRadius)
    let half = M.arrowWidth / 2
    // Kept clear of the corners.
    let tip = min(max(tipX, M.cornerRadius + half), bounds.width - M.cornerRadius - half)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: tip - half, y: body.maxY - 0.5))
    arrow.line(to: NSPoint(x: tip, y: bounds.maxY))
    arrow.line(to: NSPoint(x: tip + half, y: body.maxY - 0.5))
    arrow.close()
    path.append(arrow)
    return path
  }

  override func draw(_ dirtyRect: NSRect) {
    PlusMenuFill.surface.setFill()
    shape.fill()
    if let highlightRect {
      PlusMenuFill.highlight.setFill()
      let radius = Metrics.PlusMenu.highlightRadius
      NSBezierPath(roundedRect: highlightRect, xRadius: radius, yRadius: radius).fill()
    }
  }

  /// The window's shadow follows the shape, once it's drawn.
  private func shapeChanged() {
    needsDisplay = true
    guard let window else { return }
    DispatchQueue.main.async { [weak window] in window?.invalidateShadow() }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// The line between two groups: 17 pt, the line of 1 in its middle.
final class PlusMenuLineView: NSView {
  override var isFlipped: Bool { true }
  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: Metrics.PlusMenu.lineHeight)
  }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func isAccessibilityElement() -> Bool { false }

  override func draw(_ dirtyRect: NSRect) {
    let inset = Metrics.PlusMenu.lineInset
    PlusMenuFill.line.setFill()
    NSRect(x: inset, y: Metrics.PlusMenu.padding, width: bounds.width - 2 * inset, height: 1).fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// A row (D3): its icon, its semibold title and, for New Tab, its shortcut
/// at the trailing end, 40 pt tall. VoiceOver reads it as a menu item.
final class PlusMenuRowView: ElementView {
  let item: SpacesLogic.PlusMenuItem
  let icon: NSImageView
  let titleLabel: NSTextField
  let shortcutLabel: NSTextField?

  init(item: SpacesLogic.PlusMenuItem) {
    typealias M = Metrics.PlusMenu
    self.item = item
    icon = NSImageView.symbol(item.symbol ?? "", size: M.iconSize, weight: .medium, color: .labelColor)
    titleLabel = NSTextField.label(item.title ?? "", font: M.titleFont, isElement: false, takesClicks: false)
    shortcutLabel =
      item.shortcut.isEmpty
      ? nil
      : NSTextField.label(
        item.shortcut.joined(), font: M.shortcutFont, color: PlusMenuFill.shortcut, isElement: false,
        takesClicks: false)
    super.init(.menuItem, identifier: Self.identifier(item))
    setAccessibilityLabel(item.title)
    addSubview(constrained: icon)
    addSubview(constrained: titleLabel)
    var constraints = [
      icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: M.iconCentre),
      icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.titleLeading),
      titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
    ]
    if let shortcutLabel {
      shortcutLabel.setContentCompressionResistancePriority(.control, for: .horizontal)
      addSubview(constrained: shortcutLabel)
      constraints += [
        shortcutLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -M.shortcutTrailing),
        shortcutLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: shortcutLabel.leadingAnchor, constant: -8),
      ]
    } else {
      constraints.append(
        titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -M.shortcutTrailing))
    }
    NSLayoutConstraint.activate(constraints)
  }

  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: Metrics.PlusMenu.rowHeight)
  }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  static func identifier(_ item: SpacesLogic.PlusMenuItem) -> String {
    switch item {
    case .newSpace: "clair.plusMenu.newSpace"
    case .newFolder: "clair.plusMenu.newFolder"
    case .divider: "clair.plusMenu.line"
    case .newTab: "clair.plusMenu.newTab"
    }
  }
}

// MARK: Showing and closing

/// Shows the plus menu (D6): a new panel each time, a child of the browser
/// window above the footer's plus button, that takes the keyboard and fades
/// in, growing from its arrow's tip, and gives the browser window the
/// keyboard back as it goes. One per window, owned by its controller.
@MainActor
final class PlusMenuPresenter {
  private let model: BrowserWindowModel
  private weak var actions: (any PlusMenuActions)?
  /// The browser window's key state changed, as the panel took the
  /// keyboard or gave it back.
  var onKeyChange: (() -> Void)?
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  private(set) var panel: PlusMenuPanel?
  private(set) var view: PlusMenuView?
  private weak var parentWindow: NSWindow?
  private weak var button: NSView?
  private var monitor: Any?
  private var panelObservers: [any NSObjectProtocol] = []
  private var effect: ModelEffect?

  init(model: BrowserWindowModel, actions: (any PlusMenuActions)?) {
    self.model = model
    self.actions = actions
    effect = ModelEffect { [weak self] in self?.followModel() }
  }

  isolated deinit {
    panelObservers.forEach(NotificationCenter.default.removeObserver)
    if let monitor { NSEvent.removeMonitor(monitor) }
  }

  var isOpen: Bool { panel != nil }

  /// The plus button's press, from its first event to its release (D5).
  func press(_ press: IconButton.Press, on button: NSView) {
    switch press {
    case .began:
      // A press while it's open only closes it, which the click monitor has
      // done; one that gets here anyway opens nothing.
      guard !isOpen else { return }
      show(from: button)
    case .moved(let point):
      guard let view, let panel else { return }
      view.pointerMoved(to: view.convert(panel.convertPoint(fromScreen: point), from: nil))
    case .ended(let point, let elapsed, let onButton):
      guard let view, let panel else { return }
      let row = view.row(at: view.convert(panel.convertPoint(fromScreen: point), from: nil))
      switch PlusMenuRelease.of(overRow: row != nil, onButton: onButton, after: elapsed) {
      case .choose: if let row { view.choose(row) }
      case .keepOpen: break
      case .close: close()
      }
    }
  }

  func show(from button: NSView) {
    guard panel == nil, let parent = button.window else { return }
    let view = PlusMenuView(items: SpacesLogic.plusMenu(showsSpaces: model.showsSpaces))
    view.onChoose = { [weak self] in self?.choose($0) }
    view.onEscape = { [weak self] in self?.close() }
    let panel = PlusMenuPanel()
    panel.onEscape = { [weak self] in self?.close() }
    panel.contentView = view
    // Light or dark as the browser window, as an incognito window is dark
    // whatever the system's appearance.
    panel.appearance = parent.effectiveAppearance
    self.panel = panel
    self.view = view
    self.button = button
    parentWindow = parent
    place()
    view.layoutSubtreeIfNeeded()
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      panelObservers.append(
        NotificationCenter.default.addObserver(forName: name, object: panel, queue: nil) { [weak self] _ in
          MainActor.assumeIsolated {
            self?.onKeyChange?()
            // Another window or app took the keyboard.
            if name == NSWindow.didResignKeyNotification { self?.close() }
          }
        })
    }
    panelObservers.append(
      NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: parent, queue: nil) {
        [weak self] _ in
        MainActor.assumeIsolated { self?.hide(fading: false) }
      })
    parent.addChildWindow(panel, ordered: .above)
    let animates = !reducesMotion()
    panel.alphaValue = animates ? 0 : 1
    // The browser window keeps its first responder, which it gives back as
    // it becomes key again.
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(view)
    if animates {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Metrics.PlusMenu.fade
        panel.animator().alphaValue = 1
      }
      scale(view, from: Metrics.PlusMenu.growFrom, to: 1)
    }
    panel.invalidateShadow()
    model.isPlusMenuOpen = true
    watchClicks()
  }

  /// The panel's frame (D4), set by hand, as a window's is.
  private func place() {
    guard let panel, let view, let parent = parentWindow, let button, button.window === parent else { return }
    let buttonFrame = parent.convertToScreen(button.convert(button.bounds, to: nil))
    let place = Metrics.PlusMenu.place(
      button: buttonFrame, window: parent.frame, bodyHeight: Metrics.PlusMenu.bodyHeight(view.items),
      rightToLeft: button.userInterfaceLayoutDirection == .rightToLeft)
    if panel.frame != place.frame { panel.setFrame(place.frame, display: true) }
    view.tipX = place.tipX - place.frame.minX
  }

  /// Scales the content about the arrow's tip, from `from` to `to`, as it
  /// fades: an animation's transform, which carries the translation, as
  /// AppKit owns the layer's anchor point.
  private func scale(_ view: PlusMenuView, from: CGFloat, to: CGFloat) {
    guard let layer = view.layer else { return }
    // The tip, from the layer's anchor at its origin: at the bottom, which
    // is the origin unless the layer above it is flipped.
    let flipped = layer.superlayer?.isGeometryFlipped ?? false
    let pivot = CGPoint(x: view.tipX, y: flipped ? view.bounds.height : 0)
    func transform(_ scale: CGFloat) -> CATransform3D {
      var t = CATransform3DMakeTranslation(pivot.x, pivot.y, 0)
      t = CATransform3DScale(t, scale, scale, 1)
      return CATransform3DTranslate(t, -pivot.x, -pivot.y, 0)
    }
    let animation = CABasicAnimation(keyPath: "transform")
    animation.fromValue = NSValue(caTransform3D: transform(from))
    animation.toValue = NSValue(caTransform3D: transform(to))
    animation.duration = Metrics.PlusMenu.fade
    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
    animation.fillMode = .forwards
    animation.isRemovedOnCompletion = to == 1
    layer.add(animation, forKey: "grow")
  }

  /// A press outside the popover, in the browser window, only closes it, as
  /// in Arc: it doesn't reach what it pressed (D6). One in another window
  /// goes on, and the panel closes as it loses the keyboard.
  private func watchClicks() {
    guard monitor == nil else { return }
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
      [weak self] event in
      let swallows = MainActor.assumeIsolated { self?.swallowsPress(event) ?? false }
      return swallows ? nil : event
    }
  }

  /// The click monitor's work: whether `event`, a press, only closes the
  /// popover.
  func swallowsPress(_ event: NSEvent) -> Bool {
    guard let panel, event.window !== panel, event.window === parentWindow else { return false }
    close()
    return true
  }

  /// Closes it without a choice: Esc, a click outside, another window or
  /// app, the button going away.
  func close() {
    hide(fading: true)
  }

  /// A row was chosen: the popover closes first, without waiting for its
  /// fade, so what the row opens takes the keyboard from the browser window.
  func choose(_ item: SpacesLogic.PlusMenuItem) {
    hide(fading: false)
    switch item {
    case .newSpace: actions?.beginNewSpace()
    case .newFolder: actions?.newFolder()
    case .newTab: actions?.newTab()
    case .divider: break
    }
  }

  private func hide(fading: Bool) {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    guard let panel else { return }
    panelObservers.forEach(NotificationCenter.default.removeObserver)
    panelObservers = []
    let view = self.view
    self.panel = nil
    self.view = nil
    // The browser window takes the keyboard back, which gives it to the
    // view that had it.
    if panel.isKeyWindow, let parent = parentWindow, parent.isVisible { parent.makeKey() }
    model.isPlusMenuOpen = false
    guard fading, !reducesMotion(), panel.isVisible else {
      Self.close(panel)
      return
    }
    if let view { scale(view, from: 1, to: Metrics.PlusMenu.growFrom) }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Metrics.PlusMenu.fade
      panel.animator().alphaValue = 0
    } completionHandler: {
      MainActor.assumeIsolated { Self.close(panel) }
    }
  }

  private static func close(_ panel: PlusMenuPanel) {
    panel.parent?.removeChildWindow(panel)
    panel.orderOut(nil)
    panel.contentView = nil
  }

  /// It closes as the New Space form or the command bar opens, or the
  /// sidebar hides with its button.
  private func followModel() {
    let hasForm = model.newSpaceForm != nil
    let hasCommandBar = model.commandBar != nil
    let sidebar = model.sidebar
    guard hasForm || hasCommandBar || (sidebar.isHidden && !sidebar.isRevealed) else { return }
    ModelEffect.untracked { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.isOpen else { return }
        self.close()
      }
    }
  }
}
