// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// What a key pressed in the find field does. As in the command bar, a key
/// that ends an input method's composition never reaches here.
enum FindKey: Equatable {
  case find(forward: Bool)
  case close
  /// Tab and Shift+Tab select the field's text and keep the keyboard there:
  /// find has no other control that takes it.
  case selectAll
  /// Taken, and nothing done: a held Return, and Ctrl+Return.
  case nothing
  case pass

  static func action(for selector: Selector, modifiers: NSEvent.ModifierFlags, isRepeat: Bool) -> FindKey {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
      // Return finds the next match, Shift+Return the previous.
      return isRepeat ? .nothing : .find(forward: !modifiers.contains(.shift))
    // The arrows step too, held down as well, and the caret stays.
    case #selector(NSResponder.moveUp(_:)):
      return .find(forward: false)
    case #selector(NSResponder.moveDown(_:)):
      return .find(forward: true)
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

/// The find field at the focused pane's top-trailing corner: a magnifier, the
/// field, the result, the arrows, a line and the close button, in a row, as in
/// Arc. The field holds what the user typed; the model gives it only the
/// result, which the bar reads as it lays out.
///
/// Its size is its content's. In a pane too narrow for it, which the window
/// says at `.overlayFit`, the field gives up its width first; past that the
/// bar reaches beyond its room rather than squeeze a button.
final class FindBarView: ElementView, NSTextFieldDelegate {
  enum Metrics {
    static let height: CGFloat = 32
    static let leadingPadding: CGFloat = 9
    static let magnifierSpacing: CGFloat = 8
    static let fieldWidth: CGFloat = 130
    /// The field's height. Its frame is 2 pt beyond its room each side,
    /// where its alignment rectangle, which the row places, ends; VoiceOver
    /// reads it a point larger each way.
    static let fieldHeight: CGFloat = 16
    static let fieldSpacing: CGFloat = 6
    static let resultMinimumWidth: CGFloat = 38
    static let resultSpacing: CGFloat = 7
    /// A button's side, which its hover fill takes, and its gap to the bar's
    /// top, bottom and trailing end.
    static let buttonSize: CGFloat = 26
    static let buttonInset: CGFloat = 3
    static let buttonCornerRadius: CGFloat = 5
    static let dividerSize = NSSize(width: 1, height: 18)
    static let dividerSpacing: CGFloat = 5
    static let cornerRadius: CGFloat = 5
    static let borderWidth: CGFloat = 1
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.25, 5, 3)
    static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    /// With digits of one width.
    static let resultFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    static let symbolSize: CGFloat = 13
    /// The buttons' symbols, sized so the arrows' lines and the ×'s are as
    /// thick, about 1.5 pt, as Arc's are: one size would draw the × thicker.
    static let arrowSymbolSize: CGFloat = 12.5
    static let closeSymbolSize: CGFloat = 12
    /// The buttons' symbols and the result, a little lighter than the text.
    static let foreground = NSColor.primary(opacity: 0.9)
    static let backgroundColor = NSColor(name: nil) { $0.isDark ? OverlayStyle.backgroundColor : .white }
    /// Only Dark Mode has a border: the shadow alone doesn't set the bar off
    /// from a dark page.
    static let borderColor = NSColor(name: nil) { $0.isDark ? NSColor(white: 1, alpha: 0.1) : .clear }
  }

  private let model: BrowserWindowModel
  private weak var actions: (any OverlayActions)?
  private let fill = CALayer()
  private let border = CALayer()
  private let row = NSStackView()
  private let magnifier = SymbolElementView("magnifyingglass", size: Metrics.symbolSize, weight: .medium)
  let field = OverlayTextField()
  let result = FindResultView()
  let previousButton: FindButton
  let nextButton: FindButton
  private let divider = DynamicFillView(color: .separatorColor)
  let closeButton: FindButton
  /// The text find opened with, searched once as the view joins its window,
  /// which steps to its next match.
  private var openingText: String?
  /// What's in the field but for what an input method is composing: what
  /// the keys and the buttons search: a composition isn't searched until
  /// it's committed.
  private var committedText: String
  /// The find the result was last worded for.
  private var shownFind: FindState?

  /// Opens with `text`, which it searches as it joins its window when
  /// `searches`: the text find opened with, not one Chromium gave it since
  /// and has searched itself.
  init(text: String, searches: Bool = true, model: BrowserWindowModel, actions: (any OverlayActions)?) {
    self.model = model
    self.actions = actions
    committedText = text
    previousButton = FindButton(
      symbol: "arrow.up", symbolSize: Metrics.arrowSymbolSize,
      help: String(
        localized: "Previous match", bundle: #bundle,
        comment: "Find field's up-arrow button. Selects the previous place the text is found on the page."),
      shortcut: ["⇧", "↩"])
    nextButton = FindButton(
      symbol: "arrow.down", symbolSize: Metrics.arrowSymbolSize,
      help: String(
        localized: "Next match", bundle: #bundle,
        comment: "Find field's down-arrow button. Selects the next place the text is found on the page."),
      shortcut: ["↩"])
    closeButton = FindButton(
      symbol: "xmark", symbolSize: Metrics.closeSymbolSize,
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
    // The field's room is 130 pt, which it gives up first in a narrow pane.
    let fieldWidth = field.widthAnchor.constraint(equalToConstant: Metrics.fieldWidth)
    fieldWidth.priority = .overlayText
    previousButton.onClick = { [weak self] in self?.find(forward: false) }
    nextButton.onClick = { [weak self] in self?.find(forward: true) }
    closeButton.onClick = { [weak self] in self?.actions?.closeFind() }
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = 0
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.leadingPadding, bottom: 0, right: Metrics.buttonInset)
    row.setHuggingPriority(.defaultHigh, for: .horizontal)
    for view in [magnifier, field, result, previousButton, nextButton, divider, closeButton] as [NSView] {
      row.addArrangedSubview(view)
    }
    row.setCustomSpacing(Metrics.magnifierSpacing, after: magnifier)
    row.setCustomSpacing(Metrics.fieldSpacing, after: field)
    row.setCustomSpacing(Metrics.resultSpacing, after: result)
    row.setCustomSpacing(Metrics.dividerSpacing, after: nextButton)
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
      divider.widthAnchor.constraint(equalToConstant: Metrics.dividerSize.width),
      divider.heightAnchor.constraint(equalToConstant: Metrics.dividerSize.height),
    ] + [magnifier, result].map {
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

  // MARK: The model

  private func updateButtons() {
    let isEmpty = committedText.isEmpty
    previousButton.isEnabled = !isEmpty
    nextButton.isEnabled = !isEmpty
  }

  // MARK: The keyboard

  /// Shows `text`, when given and it differs, all selected, and gives the
  /// field the keyboard with all its text selected when `takesKeyboard`, also
  /// while it's being edited, as Chrome's find bar does; otherwise the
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
    // composition isn't searched.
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
      fill.backgroundColor = Metrics.backgroundColor.cgColor
      border.borderColor = Metrics.borderColor.cgColor
      CATransaction.commit()
    }
  }

  /// The result, from the model, before the row is laid out, worded only when
  /// it changed: a lookup in the catalog isn't for every layout pass. And the
  /// bar's layers, in its own bounds.
  override func layout() {
    let find = model.find
    if find != shownFind {
      shownFind = find
      result.show(find?.resultText ?? "", spoken: find?.spokenResultText ?? "")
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

/// The find field's result, "1/3", at the trailing end of its room, at least
/// 38 pt wide. VoiceOver reads it as a static text, "1 of 3", and doesn't find
/// it while it's empty.
final class FindResultView: NSView {
  private let label = NSTextField.label(
    font: FindBarView.Metrics.resultFont, color: FindBarView.Metrics.foreground, isElement: false, takesClicks: false)

  /// What it shows, and what VoiceOver reads.
  private(set) var text = ""
  private(set) var spokenText = ""

  func show(_ text: String, spoken: String) {
    self.text = text
    spokenText = spoken
    if label.stringValue != text { label.stringValue = text }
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
  override func accessibilityValue() -> Any? { spokenText }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The text's own frame.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(label.frame, to: nil))
  }
}

/// One of find's three buttons: a square with the usual hover fill, which
/// comes and goes at once, dimmed while disabled. The keys do what they do
/// (Return, Shift+Return, Esc), so only the field takes the keyboard, even
/// with keyboard navigation on. VoiceOver finds it by its symbol's name.
final class FindButton: IconButton {
  init(symbol: String, symbolSize: CGFloat, help: String, shortcut: [String]) {
    super.init(
      glyph: .symbol(symbol, size: symbolSize, weight: .semibold),
      size: NSSize(width: FindBarView.Metrics.buttonSize, height: FindBarView.Metrics.buttonSize))
    cornerRadius = FindBarView.Metrics.buttonCornerRadius
    fadesHoverBackground = false
    foreground = FindBarView.Metrics.foreground
    self.help = help
    self.shortcut = shortcut
    setAccessibilityIdentifier(symbol)
  }

  override var acceptsFirstResponder: Bool { false }
}

/// A symbol that VoiceOver reads as an image: identified by the symbol's
/// name and labelled with the system's description of it, with a capital,
/// so the runtime tests and `compare.sh` find it: find's magnifier, the
/// command bar's, and the crashed page's warning. Its size is the symbol's.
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
