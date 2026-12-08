// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What a key pressed in the find field does (migrate-window-to-appkit D13).
/// As in the command bar, a key that ends an input method's composition never
/// reaches here.
enum FindKey: Equatable {
  case find(forward: Bool)
  case close
  /// Tab and Shift+Tab select the field's text and keep the keyboard there:
  /// find has no other control that takes it (migrate-window-to-appkit D13).
  case selectAll
  /// Taken, and nothing done: a held Return, and Ctrl+Return.
  case nothing
  case pass

  static func action(for selector: Selector, modifiers: NSEvent.ModifierFlags, isRepeat: Bool) -> FindKey {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
      // Return finds the next match, Shift+Return the previous.
      return isRepeat ? .nothing : .find(forward: !modifiers.contains(.shift))
    case #selector(NSResponder.insertLineBreak(_:)):
      return .nothing
    case #selector(NSResponder.cancelOperation(_:)):
      return .close
    case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
      return .selectAll
    default:
      return .pass
    }
  }
}

/// The find field at the focused pane's top-trailing corner (design D8,
/// migrate-window-to-appkit D13, D14): a magnifier, the field, the result and
/// three buttons, with frames set by hand. The field holds what the user
/// typed; the model gives it only the result.
final class FindBarView: ElementView, NSTextFieldDelegate {
  enum Metrics {
    static let height: CGFloat = 36
    static let padding: CGFloat = 10
    static let spacing: CGFloat = 6
    static let fieldWidth: CGFloat = 180
    /// The field's frame: 2 pt beyond its room each side, and 16 pt high,
    /// which VoiceOver reads a point larger each way
    /// (migrate-window-to-appkit D13).
    static let fieldOutset: CGFloat = 2
    static let fieldHeight: CGFloat = 16
    static let resultMinimumWidth: CGFloat = 44
    static let cornerRadius: CGFloat = 10
    static let borderWidth: CGFloat = 1
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.15, 8, 3)
    static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    /// `.caption`, with digits of one width.
    static let resultFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
    /// The symbols, at the body font's size.
    static let symbolSize: CGFloat = 13
  }

  private let model: BrowserWindowModel
  private weak var actions: (any OverlayActions)?
  private let fill = CALayer()
  private let border = CALayer()
  private let magnifier = FindSymbolView()
  let field = OverlayTextField()
  let result = FindResultView()
  let previousButton: FindButtonView
  let nextButton: FindButtonView
  let closeButton: FindButtonView
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// The text find opened with, searched once as the view joins its window,
  /// which steps to its next match (migrate-window-to-appkit D13).
  private var openingText: String?
  /// What's in the field but for what an input method is composing: what
  /// the keys and the buttons search: a composition isn't searched until
  /// it's committed (migrate-window-to-appkit D13).
  private var committedText: String

  /// Opens with `text`, which it searches as it joins its window when
  /// `searches`: the text find opened with, not one Chromium gave it since
  /// and has searched itself (D14).
  init(text: String, searches: Bool = true, model: BrowserWindowModel, actions: (any OverlayActions)?) {
    self.model = model
    self.actions = actions
    committedText = text
    previousButton = FindButtonView(
      symbol: "chevron.up",
      help: String(
        localized: "Previous match", bundle: #bundle,
        comment: "Find field's up-arrow button. Selects the previous place the text is found on the page."),
      shortcut: ["⇧", "↩"])
    nextButton = FindButtonView(
      symbol: "chevron.down",
      help: String(
        localized: "Next match", bundle: #bundle,
        comment: "Find field's down-arrow button. Selects the next place the text is found on the page."),
      shortcut: ["↩"])
    closeButton = FindButtonView(
      symbol: "xmark",
      help: String(localized: "Close", bundle: #bundle, comment: "Button or menu item that closes the thing it's on."),
      shortcut: ["esc"])
    super.init(.group, identifier: "clair.find")
    wantsLayer = true
    layer?.masksToBounds = false
    for shape in [fill, border] {
      shape.cornerCurve = .continuous
      shape.cornerRadius = Metrics.cornerRadius
    }
    border.borderWidth = Metrics.borderWidth
    fill.shadowColor = NSColor.black.cgColor
    fill.shadowOpacity = Metrics.shadow.opacity
    fill.shadowRadius = Metrics.shadow.radius
    fill.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
    layer?.addSublayer(fill)
    magnifier.show("magnifyingglass")
    field.font = Metrics.font
    field.placeholderString = String(
      localized: "Find", bundle: #bundle,
      comment: "Placeholder of the find field over the page, where you type the text to find in it.")
    field.stringValue = text
    field.delegate = self
    field.setAccessibilityIdentifier("clair.findField")
    previousButton.onClick = { [weak self] in self?.find(forward: false) }
    nextButton.onClick = { [weak self] in self?.find(forward: true) }
    closeButton.onClick = { [weak self] in self?.actions?.closeFind() }
    for view in [magnifier, field, result, previousButton, nextButton, closeButton] as [NSView] { addSubview(view) }
    layer?.addSublayer(border)
    openingText = text.isEmpty || !searches ? nil : text
    updateButtons()
    updateColors()
  }

  override var mouseDownCanMoveWindow: Bool { false }
  /// A press on the bar stays on it: it doesn't move the window or reach the
  /// page.
  override func mouseDown(with event: NSEvent) {}

  /// Whether the field has the keyboard.
  var hasKeyboard: Bool { field.currentEditor() != nil }

  /// Focused, for VoiceOver, while its field has the keyboard.
  override func isAccessibilityFocused() -> Bool { hasKeyboard }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
    if window != nil, let text = openingText {
      openingText = nil
      actions?.find(text, forward: true)
    }
  }

  // MARK: Size

  /// The bar's size for `resultText`, at most `maxWidth` wide, which the
  /// field gives up first.
  static func size(resultText: String, maxWidth: CGFloat) -> CGSize {
    let width = Metrics.padding + symbolWidth("magnifyingglass") + Metrics.spacing + Metrics.fieldWidth
      + Metrics.spacing + resultWidth(resultText) + Metrics.spacing + symbolWidth("chevron.up") + Metrics.spacing
      + symbolWidth("chevron.down") + Metrics.spacing + symbolWidth("xmark") + Metrics.padding
    return CGSize(width: min(width, max(0, maxWidth)), height: Metrics.height)
  }

  func size(maxWidth: CGFloat) -> CGSize {
    Self.size(resultText: result.text, maxWidth: maxWidth)
  }

  /// A symbol's room at the body font's size: its alignment rectangle's
  /// width.
  static func symbolWidth(_ name: String) -> CGFloat {
    symbolImage(name)?.alignmentRect.width ?? 0
  }

  static func symbolImage(_ name: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: Metrics.symbolSize, weight: .regular))
  }

  /// The result's room: its text, and at least 44 pt.
  static func resultWidth(_ text: String) -> CGFloat {
    max(Metrics.resultMinimumWidth, text.isEmpty ? 0 : TextSize.of(text, font: Metrics.resultFont).width)
  }

  // MARK: The model

  private func update() {
    let text = model.find?.resultText ?? ""
    guard text != result.text else { return }
    let width = Self.resultWidth(text)
    let widthChanges = width != Self.resultWidth(result.text)
    result.text = text
    if widthChanges {
      superview?.needsLayout = true
    }
    needsLayout = true
  }

  private func updateButtons() {
    let isEmpty = committedText.isEmpty
    previousButton.isEnabled = !isEmpty
    nextButton.isEnabled = !isEmpty
  }

  // MARK: The keyboard

  /// Shows `text`, when given and it differs, all selected, and gives the
  /// field the keyboard with all its text selected when `takesKeyboard`, also
  /// while it's being edited, as Chrome's find bar does (D14); otherwise the
  /// keyboard stays where it is. A text the user is composing with an input
  /// method is left alone. Nothing is searched: the engine searches what it
  /// gives. Returns whether the field holds `text`.
  @discardableResult
  func show(_ text: String?, takesKeyboard: Bool) -> Bool {
    if let text, text != field.text, !field.hasMarkedText {
      if let editor = field.currentEditor() as? NSTextView {
        // Setting `stringValue` would end the edit.
        editor.string = text
      } else {
        field.stringValue = text
      }
      committedText = text
      updateButtons()
      if !takesKeyboard { field.currentEditor()?.selectAll(nil) }
    }
    let holdsText = text != nil && text == field.text
    guard takesKeyboard, let window else { return holdsText }
    if field.currentEditor() == nil {
      window.makeFirstResponder(field)
    }
    field.currentEditor()?.selectAll(nil)
    return holdsText
  }

  private func find(forward: Bool) {
    actions?.find(committedText, forward: forward)
  }

  func controlTextDidChange(_ notification: Notification) {
    // The search waits for an input method to commit its text, so a
    // composition isn't searched (migrate-window-to-appkit D13).
    guard !field.hasMarkedText else { return }
    committedText = field.text
    updateButtons()
    find(forward: true)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    // An input method that sends a command while it composes has it.
    guard !textView.hasMarkedText() else { return false }
    let event = NSApp.currentEvent
    let keyDown = event?.type == .keyDown ? event : nil
    switch FindKey.action(
      for: selector, modifiers: keyDown?.modifierFlags ?? [], isRepeat: keyDown?.isARepeat ?? false)
    {
    case .find(let forward):
      find(forward: forward)
    case .close:
      actions?.closeFind()
    case .selectAll:
      textView.selectAll(nil)
    case .nothing:
      break
    case .pass:
      return false
    }
    return true
  }

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      fill.backgroundColor = OverlayStyle.backgroundColor.cgColor
      border.borderColor = NSColor.labelColor.faded(by: 0.1).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    fill.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: Metrics.cornerRadius)
    border.frame = bounds
    CATransaction.commit()
    // What the field gives up when the pane is too narrow for the bar.
    let full = Self.size(resultText: result.text, maxWidth: .greatestFiniteMagnitude).width
    let fieldWidth = max(0, Metrics.fieldWidth - max(0, full - bounds.width))
    var x = Metrics.padding
    func slot(_ width: CGFloat) -> CGRect {
      defer { x += width + Metrics.spacing }
      return CGRect(x: x, y: 0, width: width, height: bounds.height)
    }
    magnifier.frame = slot(Self.symbolWidth("magnifyingglass"))
    let fieldSlot = slot(fieldWidth)
    field.frame = CGRect(
      x: fieldSlot.minX - Metrics.fieldOutset, y: (bounds.height - Metrics.fieldHeight) / 2,
      width: fieldSlot.width + 2 * Metrics.fieldOutset, height: Metrics.fieldHeight)
    result.frame = slot(Self.resultWidth(result.text))
    for button in [previousButton, nextButton, closeButton] {
      button.frame = slot(button.glyphWidth)
    }
  }
}

/// The find field's result, "1 of 3", at the trailing end of its room.
/// VoiceOver reads it as a static text, and doesn't find it while it's empty.
final class FindResultView: NSView {
  private let label = TextLabel(font: FindBarView.Metrics.resultFont, color: OverlayStyle.secondaryColor)

  var text = "" {
    didSet {
      guard text != oldValue else { return }
      label.stringValue = text
      needsLayout = true
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    label.setAccessibilityElement(false)
    addSubview(label)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    let size = label.intrinsicContentSize
    label.frame = onPixels(
      CGRect(
        x: bounds.width - size.width, y: (bounds.height - size.height) / 2, width: size.width, height: size.height))
  }

  override func isAccessibilityElement() -> Bool { !text.isEmpty }
  override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
  override func accessibilityIdentifier() -> String { "clair.findResult" }
  override func accessibilityValue() -> Any? { text }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The text's own frame.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(label.frame, to: nil))
  }
}

/// One of find's three buttons: only its glyph, in the label colour, with no
/// hover background, dimmed while disabled. The keys do what they do (Return,
/// Shift+Return, Esc), so only the field takes the keyboard, even with
/// keyboard navigation on. VoiceOver finds it by its symbol's name, and
/// reads its frame as the glyph's ink.
final class FindButtonView: IconButtonView {
  let symbolName: String

  init(symbol: String, help: String, shortcut: [String]) {
    symbolName = symbol
    let width = FindBarView.symbolWidth(symbol)
    super.init(
      glyph: .symbol(symbol, size: FindBarView.Metrics.symbolSize, weight: .regular),
      size: NSSize(width: width, height: FindBarView.Metrics.height))
    hasHoverBackground = false
    foreground = .labelColor
    self.help = help
    self.shortcut = shortcut
    setAccessibilityIdentifier(symbol)
  }

  /// Its room in the bar: the symbol's alignment rectangle's width.
  var glyphWidth: CGFloat { buttonSize.width }

  override var acceptsFirstResponder: Bool { false }

  override func accessibilityFrame() -> NSRect {
    FindSymbolView.inkFrame(of: symbolName, in: self)
  }
}

/// Find's magnifier, which VoiceOver reads as an image: identified by the
/// symbol's name, labelled with the system's description of it, as big as
/// its ink.
final class FindSymbolView: NSView {
  private let symbol = SymbolView()
  private var name = ""

  override init(frame: NSRect) {
    super.init(frame: frame)
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ name: String) {
    self.name = name
    symbol.image = FindBarView.symbolImage(name)
  }

  override func layout() {
    super.layout()
    symbol.place(in: bounds)
  }

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .image }
  override func accessibilityIdentifier() -> String { name }
  override func isAccessibilityEnabled() -> Bool { true }

  /// The system's description, with a capital.
  override func accessibilityLabel() -> String? {
    guard let description = symbol.image?.accessibilityDescription, let first = description.first else { return nil }
    return String(first).uppercased(with: .current) + description.dropFirst()
  }

  override func accessibilityFrame() -> NSRect {
    Self.inkFrame(of: name, in: self)
  }

  /// Where the symbol `name` has ink, any at all, placed in `view` as
  /// `SymbolView.place(in:)` places it, on the screen: the frame VoiceOver
  /// reads for a symbol at the body font's size (migrate-window-to-appkit
  /// D13). `SymbolView.inkBox(of:scale:)` leaves out the faintest edge
  /// pixels, half a point of them here.
  static func inkFrame(of name: String, in view: NSView) -> NSRect {
    guard let window = view.window, let image = FindBarView.symbolImage(name) else { return .zero }
    let scale = window.backingScaleFactor
    let placed = SymbolView.frame(of: image, in: view.bounds, scale: scale)
    let ink = inkBox(of: image, scale: scale).offsetBy(dx: placed.minX, dy: placed.minY)
    return window.convertToScreen(view.convert(ink, to: nil))
  }

  private static func inkBox(of image: NSImage, scale: CGFloat) -> CGRect {
    let width = Int((image.size.width * scale).rounded(.up)), height = Int((image.size.height * scale).rounded(.up))
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return CGRect(origin: .zero, size: image.size) }
    bitmap.size = image.size
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
      return CGRect(origin: .zero, size: image.size)
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    var minX = width, maxX = -1, minY = height, maxY = -1
    for y in 0..<height {
      for x in 0..<width where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0 {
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
