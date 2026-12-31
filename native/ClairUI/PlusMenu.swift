// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

// The footer's plus menu: a popover of Clair's own, as Arc's, in a child
// panel that takes the keyboard while it shows.

/// What the plus menu's rows ask the window to do.
@MainActor
protocol PlusMenuActions: AnyObject {
  func beginNewSpace()
  func newFolder()
  func addSplitView()
  func newTab()
}

extension BrowserWindowController: PlusMenuActions {}

/// The plus menu's highlighted row, which Return chooses: the last row as it
/// opens, the row under the pointer, none once the pointer has been over the
/// rows and left them, and Up and Down stepping over the rows and going
/// round, or with none highlighted, going to the last and to the first.
struct PlusMenuHighlight: Equatable {
  let rowCount: Int
  /// The rows that can't be chosen, which it passes over: from a highlighted
  /// row that joins them it moves on, as Down does.
  var disabled: Set<Int> {
    didSet { if let row, disabled.contains(row) { move(by: 1) } }
  }
  private(set) var row: Int?
  /// Whether the pointer has been over a row: until then, leaving keeps the
  /// first highlight, as the pointer starts on the button.
  private var hasBeenOverRows = false

  init(rowCount: Int, disabled: Set<Int> = []) {
    self.rowCount = rowCount
    self.disabled = disabled
    row = (0..<rowCount).last { !disabled.contains($0) }
  }

  /// The pointer is over row `row`, or over none of them.
  mutating func pointer(over row: Int?) {
    if let row, (0..<rowCount).contains(row), !disabled.contains(row) {
      self.row = row
      hasBeenOverRows = true
    } else if hasBeenOverRows {
      self.row = nil
    }
  }

  /// Up (-1) or Down (1).
  mutating func move(by delta: Int) {
    guard rowCount > disabled.count else { return }
    // With none highlighted, from outside the end it comes in at.
    var next = row ?? (delta > 0 ? -1 : rowCount)
    repeat {
      next = ((next + delta) % rowCount + rowCount) % rowCount
    } while disabled.contains(next)
    self.row = next
  }
}

/// What the release of the press that opened the plus menu does.
enum PlusMenuRelease: Equatable {
  case choose, keepOpen, close

  /// Over a row, it chooses it; a quick click, still on the button, leaves
  /// the popover open; anywhere else it closes it.
  static func of(overRow: Bool, onButton: Bool, after elapsed: TimeInterval) -> PlusMenuRelease {
    if overRow { return .choose }
    return onButton && elapsed < Metrics.PlusMenu.clickTime ? .keepOpen : .close
  }
}

/// The plus menu's colours, resolved for the appearance they're drawn in: an
/// opaque surface, and the highlight and the line tinted with the Mac's
/// accent colour, where Arc's take the Space's.
enum PlusMenuFill {
  static let surface = NSColor(name: nil) {
    $0.isDark
      ? NSColor(srgbRed: 0x24 / 255, green: 0x24 / 255, blue: 0x28 / 255, alpha: 1)
      : NSColor(srgbRed: 0xFB / 255, green: 0xFB / 255, blue: 0xFD / 255, alpha: 1)
  }
  /// The accent colour's share of the highlight and the line, as Arc's.
  static let highlight = NSColor(name: nil) {
    surface.mix(with: .controlAccentColor, by: $0.isDark ? 0.43 : 0.3)
  }
  static let line = highlight
  /// A hairline along the outline in Dark Mode, where the shadow doesn't
  /// show against the dark sidebar.
  static let outline = NSColor(name: nil) { $0.isDark ? NSColor(white: 1, alpha: 0.1) : .clear }
  /// The titles and icons: black, or white in Dark Mode, as Arc's.
  static let title = NSColor(name: nil) { $0.isDark ? .white : .black }
  static let shortcut = NSColor(name: nil) {
    $0.isDark ? NSColor(white: 1, alpha: 0.33) : surface.mix(with: .controlAccentColor, by: 0.55)
  }
}

// MARK: The panel

/// The plus menu's window: a borderless child of the browser window above the
/// footer, that takes the keyboard while it shows and stands for the browser
/// window meanwhile, which stays main and is drawn as key.
final class PlusMenuPanel: NSPanel, StandsForParentWhileKey {
  /// Esc where the content doesn't take it.
  var onEscape: (() -> Void)?

  init() {
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    // The content draws its own, around the shape: a window's shadow has a
    // rim that Arc's popover hasn't.
    hasShadow = false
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

/// The plus menu's content: the surface with its arrow, and the rows over it
/// in a column, with a line between groups. It takes the pointer, the keys
/// and the clicks, and VoiceOver reads it as a menu of items. Its items are
/// the window's for its whole life, as a window's profile is, so it's given
/// them as it's made; which of them are off follows the model.
final class PlusMenuView: ElementView {
  /// A row was chosen.
  var onChoose: ((SpacesLogic.PlusMenuItem) -> Void)?
  var onEscape: (() -> Void)?
  /// The arrow tip's x, in the view's coordinates.
  var tipX: CGFloat {
    get { surface.tipX }
    set { surface.tipX = newValue }
  }

  let surface = PlusMenuSurfaceView()
  private let column = NSStackView()
  /// The items shown, the line included, and the rows' views.
  let items: [SpacesLogic.PlusMenuItem]
  private(set) var rows: [PlusMenuRowView] = []
  private(set) var highlight = PlusMenuHighlight(rowCount: 0) {
    didSet { if highlight.row != oldValue.row { highlightChanged() } }
  }
  /// Whether a press that began in the popover is under way: its release
  /// chooses the row it's over, as a menu's.
  private var isPressing = false
  private var trackingArea: NSTrackingArea?
  private let disabled: () -> [SpacesLogic.PlusMenuItem]

  /// `disabled` gives the items that can't be chosen now, drawn dimmed. It
  /// reads them from the model, and `layout()` follows what it reads.
  init(items: [SpacesLogic.PlusMenuItem], disabled: @escaping () -> [SpacesLogic.PlusMenuItem] = { [] }) {
    self.items = items
    self.disabled = disabled
    super.init(.menu, identifier: "clair.plusMenu")
    wantsLayer = true
    addSubview(constrained: surface)
    column.orientation = .vertical
    column.alignment = .width
    column.spacing = 0
    addSubview(constrained: column)
    let pad = Metrics.PlusMenu.padding
    let margin = Metrics.PlusMenu.shadowMargin
    NSLayoutConstraint.activate([
      surface.leadingAnchor.constraint(equalTo: leadingAnchor), surface.trailingAnchor.constraint(equalTo: trailingAnchor),
      surface.topAnchor.constraint(equalTo: topAnchor), surface.bottomAnchor.constraint(equalTo: bottomAnchor),
      column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin),
      column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -margin),
      column.topAnchor.constraint(equalTo: topAnchor, constant: margin + pad),
      column.bottomAnchor.constraint(
        lessThanOrEqualTo: bottomAnchor, constant: -margin - pad - Metrics.PlusMenu.arrowHeight),
    ])
    let off = disabled()
    for item in items {
      if item == .divider {
        column.addArrangedSubview(PlusMenuLineView())
        continue
      }
      let index = rows.count
      let row = PlusMenuRowView(item: item, isEnabled: !off.contains(item))
      row.onAccessibilityPress = { [weak self] in self?.choose(index) }
      rows.append(row)
      column.addArrangedSubview(row)
    }
    highlight = PlusMenuHighlight(
      rowCount: rows.count, disabled: Set(rows.indices.filter { !rows[$0].isEnabled }))
    highlightChanged()
  }

  /// The width the rows need to show their titles whole, without the shadow's
  /// room: what the panel, which is a window, is sized by.
  var rowsWidth: CGFloat { fittingSize.width - 2 * Metrics.PlusMenu.shadowMargin }

  override func layout() {
    let off = disabled()
    for row in rows { row.isEnabled = !off.contains(row.item) }
    highlight.disabled = Set(rows.indices.filter { !rows[$0].isEnabled })
    super.layout()
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var acceptsFirstResponder: Bool { true }

  // MARK: The highlight

  private func highlightChanged() {
    for (index, row) in rows.enumerated() { row.setAccessibilitySelected(index == highlight.row) }
    surface.highlighted = highlight.row.map { rows[$0] }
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
    guard rows.indices.contains(index), rows[index].isEnabled else { return }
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
    let point = convert(event.locationInWindow, from: nil)
    // Beside the shape, in the shadow's room, is outside the popover.
    guard surface.shape.contains(convert(point, to: surface)) else {
      onEscape?()
      return
    }
    isPressing = true
  }

  override func mouseDragged(with event: NSEvent) {
    pointerMoved(to: convert(event.locationInWindow, from: nil))
  }

  override func mouseUp(with event: NSEvent) {
    defer { isPressing = false }
    guard isPressing, let row = row(at: convert(event.locationInWindow, from: nil)) else { return }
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
  override func doCommand(by selector: Selector) {
    if responds(to: selector) { super.doCommand(by: selector) }
  }

  // MARK: Accessibility

  override func accessibilityChildren() -> [Any]? { rows }

  /// The popover's own frame, without the shadow's room around it.
  override func accessibilityFrame() -> NSRect {
    let margin = Metrics.PlusMenu.shadowMargin
    return window.map { $0.convertToScreen(convert(bounds.insetBy(dx: margin, dy: margin), to: nil)) } ?? .zero
  }
}

/// The surface and its arrow, one drawn shape, and the highlight behind the
/// highlighted row, where the row is as it's drawn.
final class PlusMenuSurfaceView: NSView {
  var tipX: CGFloat = 0 {
    didSet { if tipX != oldValue { shapeChanged() } }
  }
  weak var highlighted: NSView? {
    didSet { if highlighted !== oldValue { needsDisplay = true } }
  }

  /// The highlight's rectangle: the highlighted row's, inset from the
  /// popover's sides.
  var highlightRect: NSRect? {
    guard let highlighted else { return nil }
    let frame = highlighted.convert(highlighted.bounds, to: self)
    let body = self.body
    let inset = Metrics.PlusMenu.highlightInset
    return NSRect(x: body.minX + inset, y: frame.minY, width: body.width - 2 * inset, height: frame.height)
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

  /// The body: inside the shadow's room, above the arrow.
  private var body: NSRect {
    typealias M = Metrics.PlusMenu
    let inner = bounds.insetBy(dx: M.shadowMargin, dy: M.shadowMargin)
    return NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: max(0, inner.height - M.arrowHeight))
  }

  /// The body's rounded rectangle and the arrow under it, one outline: the
  /// arrow's sides curve out of the body's edge and meet in a rounded tip,
  /// as Arc's, rather than a triangle set against it.
  var shape: NSBezierPath {
    typealias M = Metrics.PlusMenu
    let b = body, r = M.cornerRadius, a = M.arrowHeight
    // From the tip to where a side leaves the body's edge, its curve
    // included.
    let reach = M.arrowWidth / 2 + M.arrowJoin
    let tip = min(max(tipX, b.minX + r + reach), b.maxX - r - reach)
    let bottom = b.maxY
    let path = NSBezierPath()
    path.move(to: NSPoint(x: b.minX + r, y: b.minY))
    path.appendArc(from: NSPoint(x: b.maxX, y: b.minY), to: NSPoint(x: b.maxX, y: b.minY + r), radius: r)
    path.appendArc(from: NSPoint(x: b.maxX, y: bottom), to: NSPoint(x: b.maxX - r, y: bottom), radius: r)
    path.line(to: NSPoint(x: tip + reach, y: bottom))
    // Down the trailing side, round the tip and up the leading one (the
    // view is flipped: down is towards the button).
    path.curve(
      to: NSPoint(x: tip + 1, y: bottom + a - 0.7), controlPoint1: NSPoint(x: tip + M.arrowWidth / 2, y: bottom),
      controlPoint2: NSPoint(x: tip + 2, y: bottom + a - 1.6))
    path.curve(
      to: NSPoint(x: tip - 1, y: bottom + a - 0.7), controlPoint1: NSPoint(x: tip + 0.4, y: bottom + a),
      controlPoint2: NSPoint(x: tip - 0.4, y: bottom + a))
    path.curve(
      to: NSPoint(x: tip - reach, y: bottom), controlPoint1: NSPoint(x: tip - 2, y: bottom + a - 1.6),
      controlPoint2: NSPoint(x: tip - M.arrowWidth / 2, y: bottom))
    path.appendArc(from: NSPoint(x: b.minX, y: bottom), to: NSPoint(x: b.minX, y: bottom - r), radius: r)
    path.appendArc(from: NSPoint(x: b.minX, y: b.minY), to: NSPoint(x: b.minX + r, y: b.minY), radius: r)
    path.close()
    return path
  }

  override func draw(_ dirtyRect: NSRect) {
    typealias M = Metrics.PlusMenu
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    let isDark = effectiveAppearance.isDark
    shadow.shadowColor = NSColor.black.withAlphaComponent(isDark ? M.darkShadowOpacity : M.shadowOpacity)
    shadow.shadowBlurRadius = M.shadowBlur
    shadow.shadowOffset = NSSize(width: 0, height: M.shadowOffset)
    shadow.set()
    PlusMenuFill.surface.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    if isDark {
      // Inside the outline, along the arrow too, so it's one edge.
      NSGraphicsContext.saveGraphicsState()
      let edge = shape
      edge.addClip()
      PlusMenuFill.outline.setStroke()
      edge.lineWidth = 2
      edge.stroke()
      NSGraphicsContext.restoreGraphicsState()
    }
    if let highlightRect {
      PlusMenuFill.highlight.setFill()
      let radius = Metrics.PlusMenu.highlightRadius
      NSBezierPath(roundedRect: highlightRect, xRadius: radius, yRadius: radius).fill()
    }
  }

  private func shapeChanged() {
    needsDisplay = true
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

/// A row: its icon, its semibold title and, for New Split and New Tab, its
/// shortcut at the trailing end, 40 pt tall. VoiceOver reads it as a menu item.
final class PlusMenuRowView: ElementView {
  let item: SpacesLogic.PlusMenuItem
  var isEnabled: Bool {
    didSet { if isEnabled != oldValue { enabledChanged() } }
  }
  let icon: NSImageView
  let titleLabel: NSTextField
  let shortcutLabel: NSTextField?

  init(item: SpacesLogic.PlusMenuItem, isEnabled: Bool = true) {
    typealias M = Metrics.PlusMenu
    self.item = item
    self.isEnabled = isEnabled
    icon = NSImageView.symbol(item.symbol ?? "", size: M.iconSize, weight: M.iconWeight)
    titleLabel = NSTextField.label(item.title ?? "", font: M.titleFont, isElement: false, takesClicks: false)
    shortcutLabel =
      item.shortcut.isEmpty
      ? nil
      : NSTextField.label(
        item.shortcut.joined(separator: " "), font: M.shortcutFont, color: PlusMenuFill.shortcut, isElement: false,
        takesClicks: false)
    super.init(.menuItem, identifier: Self.identifier(item))
    setAccessibilityLabel(item.title)
    enabledChanged()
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

  private func enabledChanged() {
    let color = isEnabled ? PlusMenuFill.title : .disabledControlTextColor
    icon.contentTintColor = color
    titleLabel.textColor = color
    setAccessibilityEnabled(isEnabled)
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
    case .newSplit: "clair.plusMenu.newSplit"
    case .newTab: "clair.plusMenu.newTab"
    }
  }
}

// MARK: Showing and closing

/// Shows the plus menu: a new panel each time, a child of the browser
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

  /// The plus button's press, from its first event to its release.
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
    case .cancelled:
      close()
    }
  }

  func show(from button: NSView) {
    guard panel == nil, let parent = button.window else { return }
    // New Split splits the shown tab (split-view spec, "The tab a new-tab split
    // splits").
    let view = PlusMenuView(
      items: SpacesLogic.plusMenu(showsSpaces: model.showsSpaces),
      disabled: { [model] in model.activeTabID == ClairTabIDNone ? [.newSplit] : [] })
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
            guard let self else { return }
            self.onKeyChange?()
            // Another window or app took the keyboard.
            if let panel = self.panel, !SystemInput.current.hasKeyboard(panel) { self.close() }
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
    SystemInput.current.giveKeyboard(to: panel, front: true)
    panel.makeFirstResponder(view)
    if animates {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Metrics.PlusMenu.fade
        panel.animator().alphaValue = 1
      }
      scale(view, from: Metrics.PlusMenu.growFrom, to: 1)
    }
    model.isPlusMenuOpen = true
    watchClicks()
  }

  /// The panel's frame, set by hand, as a window's is.
  private func place() {
    guard let panel, let view, let parent = parentWindow, let button, button.window === parent else { return }
    let buttonFrame = parent.convertToScreen(button.convert(button.bounds, to: nil))
    let place = Metrics.PlusMenu.place(
      button: buttonFrame, window: parent.frame, rowsWidth: view.rowsWidth,
      bodyHeight: Metrics.PlusMenu.bodyHeight(view.items),
      rightToLeft: button.userInterfaceLayoutDirection == .rightToLeft)
    // With the shadow's room around the popover.
    let margin = Metrics.PlusMenu.shadowMargin
    let frame = place.frame.insetBy(dx: -margin, dy: -margin)
    if panel.frame != frame { panel.setFrame(frame, display: true) }
    view.tipX = place.tipX - frame.minX
  }

  /// Scales the content about the arrow's tip, from `from` to `to`, as it
  /// fades: an animation's transform, which carries the translation, as
  /// AppKit owns the layer's anchor point.
  private func scale(_ view: PlusMenuView, from: CGFloat, to: CGFloat) {
    guard let layer = view.layer else { return }
    // The tip, from the layer's anchor at its origin: at the bottom, which
    // is the origin unless the layer above it is flipped.
    let flipped = layer.superlayer?.isGeometryFlipped ?? false
    let margin = Metrics.PlusMenu.shadowMargin
    let pivot = CGPoint(x: view.tipX, y: flipped ? view.bounds.height - margin : margin)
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
  /// in Arc: it doesn't reach what it pressed. One in another window goes on,
  /// and the panel closes as it loses the keyboard.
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
    case .newSplit: actions?.addSplitView()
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
    // The panel on its way out chooses and closes nothing, and takes no
    // clicks, as it fades.
    view?.onChoose = nil
    view?.onEscape = nil
    panel.onEscape = nil
    panel.ignoresMouseEvents = true
    // The browser window takes the keyboard back, which gives it to the
    // view that had it.
    if SystemInput.current.hasKeyboard(panel), let parent = parentWindow, parent.isVisible {
      SystemInput.current.giveKeyboard(to: parent)
    }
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
