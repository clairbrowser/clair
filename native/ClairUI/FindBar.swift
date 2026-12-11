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
/// three buttons, in a row (adopt-idiomatic-appkit-window D6). The field holds
/// what the user typed; the model gives it only the result, which the bar
/// reads as it lays out (D9).
///
/// Its size is its content's. In a pane too narrow for it, which the window
/// says at `.overlayFit`, the field gives up its width first; past that the
/// bar reaches beyond its room rather than squeeze a button.
final class FindBarView: ElementView, NSTextFieldDelegate {
  enum Metrics {
    static let height: CGFloat = 36
    static let padding: CGFloat = 10
    static let spacing: CGFloat = 6
    static let fieldWidth: CGFloat = 180
    /// The field's height. Its frame is 2 pt beyond its room each side,
    /// where its alignment rectangle, which the row places, ends; VoiceOver
    /// reads it a point larger each way (migrate-window-to-appkit D13).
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
  private let row = NSStackView()
  private let magnifier = SymbolElementView("magnifyingglass", size: Metrics.symbolSize, color: .labelColor)
  let field = OverlayTextField()
  let result = FindResultView()
  let previousButton: FindButton
  let nextButton: FindButton
  let closeButton: FindButton
  /// The text find opened with, searched once as the view joins its window,
  /// which steps to its next match (migrate-window-to-appkit D13).
  private var openingText: String?
  /// What's in the field but for what an input method is composing: what
  /// the keys and the buttons search: a composition isn't searched until
  /// it's committed (migrate-window-to-appkit D13).
  private var committedText: String
  /// The find the result was last worded for.
  private var shownFind: FindState?

  /// Opens with `text`, which it searches as it joins its window when
  /// `searches`: the text find opened with, not one Chromium gave it since
  /// and has searched itself (D14).
  init(text: String, searches: Bool = true, model: BrowserWindowModel, actions: (any OverlayActions)?) {
    self.model = model
    self.actions = actions
    committedText = text
    previousButton = FindButton(
      symbol: "chevron.up",
      help: String(
        localized: "Previous match", bundle: #bundle,
        comment: "Find field's up-arrow button. Selects the previous place the text is found on the page."),
      shortcut: ["⇧", "↩"])
    nextButton = FindButton(
      symbol: "chevron.down",
      help: String(
        localized: "Next match", bundle: #bundle,
        comment: "Find field's down-arrow button. Selects the next place the text is found on the page."),
      shortcut: ["↩"])
    closeButton = FindButton(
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
    field.font = Metrics.font
    field.placeholderString = String(
      localized: "Find", bundle: #bundle,
      comment: "Placeholder of the find field over the page, where you type the text to find in it.")
    field.stringValue = text
    field.delegate = self
    field.setAccessibilityIdentifier("clair.findField")
    // The field's room is 180 pt, which it gives up first in a narrow pane.
    let fieldWidth = field.widthAnchor.constraint(equalToConstant: Metrics.fieldWidth)
    fieldWidth.priority = .overlayText
    previousButton.onClick = { [weak self] in self?.find(forward: false) }
    nextButton.onClick = { [weak self] in self?.find(forward: true) }
    closeButton.onClick = { [weak self] in self?.actions?.closeFind() }
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = Metrics.spacing
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.padding, bottom: 0, right: Metrics.padding)
    row.setHuggingPriority(.defaultHigh, for: .horizontal)
    for view in [magnifier, field, result, previousButton, nextButton, closeButton] as [NSView] {
      row.addArrangedSubview(view)
    }
    addSubview(constrained: row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(equalToConstant: Metrics.height),
      fieldWidth,
      field.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
      field.heightAnchor.constraint(equalToConstant: Metrics.fieldHeight),
    ] + [magnifier, result, previousButton, nextButton, closeButton].map {
      $0.heightAnchor.constraint(equalTo: row.heightAnchor)
    })
    // Above the views: the border over the field's room.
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
    if window != nil, let text = openingText {
      openingText = nil
      actions?.find(text, forward: true)
    }
  }

  /// A symbol at the body font's size.
  static func symbolImage(_ name: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: Metrics.symbolSize, weight: .regular))
  }

  // MARK: The model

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

  /// The result, from the model, before the row is laid out (D9), worded
  /// only when it changed: a lookup in the catalog isn't for every layout
  /// pass. And the bar's layers, in its own bounds.
  override func layout() {
    let find = model.find
    if find != shownFind {
      shownFind = find
      result.text = find?.resultText ?? ""
    }
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    fill.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: Metrics.cornerRadius)
    border.frame = bounds
    CATransaction.commit()
  }
}

/// The find field's result, "1 of 3", at the trailing end of its room, at
/// least 44 pt wide. VoiceOver reads it as a static text, and doesn't find it
/// while it's empty.
final class FindResultView: NSView {
  private let label = NSTextField.label(
    font: FindBarView.Metrics.resultFont, color: OverlayStyle.secondaryColor, isElement: false, takesClicks: false)

  var text = "" {
    didSet {
      guard text != oldValue else { return }
      label.stringValue = text
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    translatesAutoresizingMaskIntoConstraints = false
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    addSubview(constrained: label)
    // The text's end at the room's; the room as narrow as the text allows.
    let narrow = widthAnchor.constraint(equalToConstant: FindBarView.Metrics.resultMinimumWidth)
    narrow.priority = .fittingSizeCompression
    NSLayoutConstraint.activate([
      label.trailingAnchor.constraint(equalTo: trailingAnchor),
      label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
      widthAnchor.constraint(greaterThanOrEqualToConstant: FindBarView.Metrics.resultMinimumWidth),
      narrow,
    ])
    setContentHuggingPriority(.defaultHigh, for: .horizontal)
    setContentCompressionResistancePriority(.control, for: .horizontal)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
/// hover fill, dimmed while disabled, as wide as its symbol and as tall as the
/// bar. The keys do what they do (Return, Shift+Return, Esc), so only the
/// field takes the keyboard, even with keyboard navigation on. VoiceOver finds
/// it by its symbol's name.
final class FindButton: IconButton {
  init(symbol: String, help: String, shortcut: [String]) {
    let width = FindBarView.symbolImage(symbol)?.size.width ?? FindBarView.Metrics.symbolSize
    super.init(
      glyph: .symbol(symbol, size: FindBarView.Metrics.symbolSize, weight: .regular),
      size: NSSize(width: width, height: FindBarView.Metrics.height))
    hasHoverBackground = false
    foreground = .labelColor
    self.help = help
    self.shortcut = shortcut
    setAccessibilityIdentifier(symbol)
  }

  override var acceptsFirstResponder: Bool { false }
}

/// A symbol that VoiceOver reads as an image: identified by the symbol's
/// name and labelled with the system's description of it, with a capital,
/// so the runtime tests and `compare.sh` find it (migrate-window-to-appkit
/// D10): find's magnifier, the command bar's, and the crashed page's
/// warning. Its size is the symbol's.
final class SymbolElementView: NSImageView {
  private let name: String

  init(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .secondaryLabelColor) {
    self.name = name
    super.init(frame: .zero)
    image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
    contentTintColor = color
    imageScaling = .scaleNone
    translatesAutoresizingMaskIntoConstraints = false
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .image }
  override func accessibilityIdentifier() -> String { name }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The system's description, with a capital, as VoiceOver reads it.
  override func accessibilityLabel() -> String? {
    guard let description = image?.accessibilityDescription, let first = description.first else { return nil }
    return String(first).uppercased(with: .current) + description.dropFirst()
  }
}
