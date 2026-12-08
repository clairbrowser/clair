// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What a suggestion's row shows and VoiceOver reads of it.
enum SuggestionDisplay {
  /// The symbol a row shows when the suggestion has no icon of its own.
  static func symbol(of suggestion: any ClairSuggestion) -> String {
    switch suggestion.kind {
    case .search: "magnifyingglass"
    case .URL: "globe"
    case .history: "clock"
    // A tab whose page has no favicon shows the sidebar's globe.
    case .openTab: "globe"
    // add-bookmarks-menu D8: the shape of Dia's bookmark button.
    case .bookmark: "bookmark"
    @unknown default: "globe"
    }
  }

  /// The URL's domain, when it differs from the title.
  static func domain(of suggestion: any ClairSuggestion) -> String? {
    guard suggestion.kind != .search, let host = suggestion.destination?.host() else { return nil }
    return host == suggestion.contents ? nil : host
  }

  /// "Switch to Tab", the tag of a row that switches to an open tab.
  static var switchToTab: String {
    String(
      localized: "Switch to Tab", bundle: #bundle,
      comment: """
        Command bar: a suggestion that switches to a tab already open on that page. A tag on the row, also read by \
        VoiceOver.
        """)
  }

  /// The row as VoiceOver reads it: its text, its domain, whether it
  /// switches to an open tab, and whether it's a bookmark, which its icon
  /// says (add-bookmarks-menu D8).
  static func accessibilityText(of suggestion: any ClairSuggestion) -> String {
    var parts = [suggestion.contents]
    if let domain = domain(of: suggestion) { parts.append(domain) }
    if suggestion.hasTabMatch {
      parts.append(switchToTab)
    }
    if suggestion.kind == .bookmark {
      parts.append(
        String(
          localized: "Bookmark", bundle: #bundle,
          comment: "VoiceOver, after a command bar suggestion's title and domain: the suggestion is a bookmark."))
    }
    return parts.joined(separator: ", ")
  }

  /// "Delete Suggestion": the ×'s tooltip and the row's action for VoiceOver.
  static var deleteSuggestion: String {
    String(
      localized: "Delete Suggestion", bundle: #bundle,
      comment: """
        Command bar: deletes the selected suggestion. The tooltip of a row's × button, which Option+Command+Delete \
        also does, and a VoiceOver action.
        """)
  }
}

/// What a key pressed in the command bar's field does (migrate-window-to-appkit
/// D13). The field editor turns the key into a command after the input method
/// has had its turn, so a key that ends a composition never reaches here.
enum CommandBarKey: Equatable {
  /// Up or Down, with or without modifiers, as on `main`.
  case moveSelection(Int)
  /// Tab: keyword mode, when the selected row offers it.
  case acceptKeyword
  /// Shift+Tab selects the field's text and keeps the keyboard there, as
  /// SwiftUI's focus loop, which had the field alone, did on `main`.
  case selectAll
  case submit(newTab: Bool)
  case cancel
  /// Delete in the empty field: leaves keyword mode.
  case leaveKeywordMode
  /// Option+Command+Delete.
  case deleteSelected
  /// Taken, and nothing done: a held Return, and Ctrl+Return, which did
  /// nothing on `main`.
  case nothing
  /// The field editor's own.
  case pass

  /// The modifiers that change what a key does.
  static let modifierMask: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

  /// What the field editor's command `selector` does, for a key that's an
  /// arrow (−1 up, 1 down) or not (nil), with `modifiers` held, a repeat or
  /// not, in a field that's empty or not.
  static func action(
    for selector: Selector, arrow: Int?, modifiers: NSEvent.ModifierFlags, isRepeat: Bool, fieldIsEmpty: Bool
  ) -> CommandBarKey {
    // An arrow moves the selection whatever its modifiers make of it
    // (moveDownAndModifySelection:, moveToEndOfDocument:...). Ctrl+N and
    // Ctrl+P, also moveDown: and moveUp:, edit the text, as on `main`.
    if let arrow { return .moveSelection(arrow) }
    let modifiers = modifiers.intersection(modifierMask)
    switch selector {
    case #selector(NSResponder.insertTab(_:)):
      return .acceptKeyword
    case #selector(NSResponder.insertBacktab(_:)):
      return .selectAll
    case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
      return isRepeat ? .nothing : .submit(newTab: !modifiers.isDisjoint(with: [.shift, .command]))
    case #selector(NSResponder.insertLineBreak(_:)):
      return .nothing
    case #selector(NSResponder.cancelOperation(_:)):
      return .cancel
    case #selector(NSResponder.deleteBackward(_:)):
      // A fresh press without modifiers: holding Delete to clear the query
      // stops at the empty field.
      return fieldIsEmpty && !isRepeat && modifiers.isEmpty ? .leaveKeywordMode : .pass
    default:
      return .pass
    }
  }

  /// What a key equivalent does while the command bar shows: Option+Command+
  /// Delete and Command+Return, which reach no menu (D13). Nil for every
  /// other key, which goes on to the menus and the page.
  static func keyEquivalent(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> CommandBarKey? {
    let modifiers = modifiers.intersection(modifierMask)
    switch keyCode {
    // kVK_Delete.
    case 51 where modifiers == [.option, .command]:
      return .deleteSelected
    // kVK_Return and kVK_ANSI_KeypadEnter.
    case 36 where modifiers.contains(.command), 76 where modifiers.contains(.command):
      return .submit(newTab: true)
    default:
      return nil
    }
  }

  /// Up (−1) or Down (1), for the key code of an arrow key.
  static func arrow(keyCode: UInt16) -> Int? {
    switch keyCode {
    case 126: -1
    case 125: 1
    default: nil
    }
  }
}

/// The command bar's panel (design D11, migrate-window-to-appkit D13): the
/// field and up to five rows, floating over the window, with frames set by
/// hand. It shows one `CommandBarModel`, and is made anew for the next.
final class CommandBarPanelView: ElementView, NSTextFieldDelegate {
  enum Metrics {
    static let width: CGFloat = 764
    /// Arc's metrics: a 64 pt field row, then 50 pt rows.
    static let fieldHeight: CGFloat = 64
    static let rowHeight: CGFloat = 50
    static let horizontalPadding: CGFloat = 20
    static let spacing: CGFloat = 12
    static let iconSize: CGFloat = 18
    /// The line between the field and the rows, inset each side.
    static let dividerInset: CGFloat = 12
    static let dividerHeight: CGFloat = 1
    /// Around the rows.
    static let rowsInset: CGFloat = 10
    static let rowsTop: CGFloat = 4
    static let rowsBottom: CGFloat = 8
    static let cornerRadius: CGFloat = 14
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.25, 30, 12)
    static let fieldFont = NSFont.systemFont(ofSize: 19, weight: .medium)
    /// SwiftUI's field, which VoiceOver reads a point larger each way: 2 pt
    /// beyond its room each side, and 22 pt high.
    static let fieldOutset: CGFloat = 2
    static let fieldFrameHeight: CGFloat = 22
    static let chipFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let chipPadding = CGSize(width: 8, height: 3)
    static let hintFont = NSFont.systemFont(ofSize: 13)
    static let hintSpacing: CGFloat = 7
  }

  /// The panel's height for `rows` rows: 64, or 77 + 50 for each row.
  static func height(rows: Int) -> CGFloat {
    rows == 0
      ? Metrics.fieldHeight
      : Metrics.fieldHeight + Metrics.dividerHeight + Metrics.rowsTop + Metrics.rowHeight * CGFloat(rows)
        + Metrics.rowsBottom
  }

  /// The panel's top, about a third of the way down the window, as in Arc.
  static func top(inWindowHeight height: CGFloat) -> CGFloat {
    (height * 0.34).rounded()
  }

  let model: CommandBarModel
  /// The height for the rows it shows, which the root view reads.
  private(set) var preferredHeight = CommandBarPanelView.height(rows: 0)

  private let fill = CALayer()
  private let border = CALayer()
  /// Dark Mode's second, lighter line, inside the first.
  private let innerBorder = CALayer()
  private let magnifier = SymbolElementView()
  private let engineIcon = EngineIconView()
  private let chip = KeywordChipView()
  let field = OverlayTextField()
  private let hint = KeywordHintView()
  /// SwiftUI's `Divider` here: the separator colour in Light Mode, and in
  /// Dark Mode white at 10%, fainter than AppKit's separator colour there,
  /// which measured 5 levels lighter on the panel's fill.
  private let divider = DynamicFillView(
    color: NSColor(name: nil) { appearance in
      appearance.isDark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.1) : .separatorColor
    })
  private(set) var rows: [SuggestionRowView] = []
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// The key event whose arrow last moved the selection: a key bound to two
  /// commands, as Option+Down is, moves it once.
  private var arrowEvent: (timestamp: TimeInterval, keyCode: UInt16)?

  init(model: CommandBarModel) {
    self.model = model
    super.init(.group, identifier: "clair.commandBar")
    wantsLayer = true
    layer?.masksToBounds = false
    fill.cornerCurve = .continuous
    fill.cornerRadius = Metrics.cornerRadius
    // Only the panel casts the shadow, as SwiftUI's flattened it first: the
    // selected row's fill casts none of its own.
    fill.shadowColor = NSColor.black.cgColor
    fill.shadowOpacity = Metrics.shadow.opacity
    fill.shadowRadius = Metrics.shadow.radius
    fill.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
    for line in [border, innerBorder] {
      line.cornerCurve = .continuous
      line.borderWidth = 0.5
    }
    border.cornerRadius = Metrics.cornerRadius
    innerBorder.cornerRadius = Metrics.cornerRadius - 0.5
    layer?.addSublayer(fill)
    magnifier.show("magnifyingglass", size: 16, color: .labelColor)
    field.font = Metrics.fieldFont
    field.stringValue = model.text
    field.delegate = self
    field.setAccessibilityIdentifier("clair.commandBarField")
    for view in [magnifier, engineIcon, chip, field, hint, divider] as [NSView] { addSubview(view) }
    // Above the views, as SwiftUI's overlay was.
    layer?.addSublayer(border)
    layer?.addSublayer(innerBorder)
    for index in 0..<CommandBarModel.maxRows {
      let row = SuggestionRowView(index: index)
      row.isHidden = true
      row.onClick = { [weak self] index, suggestionID in self?.click(row: index, showing: suggestionID) }
      row.onDelete = { [weak self] suggestionID in self?.delete(suggestionID) ?? false }
      rows.append(row)
      addSubview(row)
    }
    updateColors()
  }

  override var mouseDownCanMoveWindow: Bool { false }
  /// A press on the panel stays on it: the scrim under it would close it.
  override func mouseDown(with event: NSEvent) {}

  /// Focused while its field has the keyboard, as SwiftUI's group read.
  override func isAccessibilityFocused() -> Bool { field.currentEditor() != nil }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  // MARK: The model

  private func update() {
    let suggestions = model.suggestions
    let selection = model.selection
    for (index, row) in rows.enumerated() {
      if index < suggestions.count {
        row.show(suggestions[index], isSelected: index == selection)
        row.isHidden = false
      } else {
        row.hide()
      }
    }
    divider.isHidden = suggestions.isEmpty
    showKeyword(name: model.keywordName, icon: model.fieldIcon, offered: model.offeredKeywordName)
    // A backstop: Tab and Delete write the field at once (writeModelText).
    if !field.hasMarkedText, field.text != model.text {
      writeModelText()
    }
    let height = Self.height(rows: suggestions.count)
    if height != preferredHeight {
      preferredHeight = height
      // In the same pass as the content, so the panel keeps its top and
      // grows downwards (design D18).
      superview?.needsLayout = true
    }
    needsLayout = true
  }

  private func showKeyword(name: String?, icon: NSImage?, offered: String?) {
    engineIcon.image = icon
    engineIcon.isHidden = icon == nil
    magnifier.isHidden = icon != nil
    chip.text = name
    chip.isHidden = name == nil
    hint.engine = offered
    hint.isHidden = offered == nil
    // In keyword mode the field only searches that engine.
    field.placeholderString =
      name == nil
      ? String(
        localized: "Search or Enter URL…", bundle: #bundle,
        comment: """
          Placeholder of the command bar's field and of the URL field when it's empty. Type a search or a web \
          address there.
          """)
      : String(
        localized: "Search…", bundle: #bundle,
        comment: "Placeholder of the command bar's field while it searches with one search engine (keyword mode).")
  }

  /// Writes the model's text into the field, with the caret at its end,
  /// through its editor while it's edited: setting `stringValue` would end
  /// the edit. Never over marked text.
  private func writeModelText() {
    if let editor = field.currentEditor() as? NSTextView {
      guard !editor.hasMarkedText() else { return }
      editor.string = model.text
      editor.selectedRange = NSRange(location: (model.text as NSString).length, length: 0)
    } else {
      field.stringValue = model.text
    }
  }

  // MARK: The keyboard

  /// Gives the field the keyboard, with all its text selected.
  func takeKeyboard() {
    guard let window else { return }
    if field.currentEditor() == nil {
      window.makeFirstResponder(field)
    }
    field.currentEditor()?.selectAll(nil)
  }

  func controlTextDidChange(_ notification: Notification) {
    // As SwiftUI's binding did, the model hears of the text once an input
    // method has committed it.
    guard !field.hasMarkedText else { return }
    model.setText(field.text)
  }

  /// The bar mustn't close when the field loses the keyboard, nor when it
  /// leaves the window.
  func controlTextDidEndEditing(_ notification: Notification) {}

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    // An input method that sends a command while it composes has it.
    guard !textView.hasMarkedText() else { return false }
    let event = NSApp.currentEvent
    let keyDown = event?.type == .keyDown ? event : nil
    let arrow = keyDown.flatMap { CommandBarKey.arrow(keyCode: $0.keyCode) }
    let action = CommandBarKey.action(
      for: selector, arrow: arrow, modifiers: keyDown?.modifierFlags ?? [], isRepeat: keyDown?.isARepeat ?? false,
      fieldIsEmpty: textView.string.isEmpty)
    if case .moveSelection = action, let keyDown {
      // A key bound to two commands sends both.
      if let last = arrowEvent, last.timestamp == keyDown.timestamp, last.keyCode == keyDown.keyCode { return true }
      arrowEvent = (keyDown.timestamp, keyDown.keyCode)
    }
    return perform(action, in: textView)
  }

  /// Does what `action` says; false lets the field editor have the key.
  @discardableResult
  func perform(_ action: CommandBarKey, in textView: NSTextView? = nil) -> Bool {
    switch action {
    case .moveSelection(let delta):
      model.moveSelection(by: delta)
    case .acceptKeyword:
      // Tab otherwise does nothing, rather than move the keyboard on.
      if model.acceptKeyword() { writeModelText() }
    case .selectAll:
      textView?.selectAll(nil)
    case .submit(let newTab):
      model.submit(newTab: newTab)
    case .cancel:
      model.cancel()
    case .leaveKeywordMode:
      guard model.deleteBackwardInEmptyField() else { return false }
      writeModelText()
    case .deleteSelected:
      // Taken whether or not the row can go, so the text is never edited.
      model.deleteSelected()
    case .nothing:
      break
    case .pass:
      return false
    }
    return true
  }

  /// Option+Command+Delete and Command+Return (D13). AppKit asks every view
  /// in the window, wherever the keyboard is, so every other key is left
  /// alone, and these two too while an input method composes in the field.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown, !field.hasMarkedText,
      let action = CommandBarKey.keyEquivalent(keyCode: event.keyCode, modifiers: event.modifierFlags)
    else { return false }
    if case .submit = action {
      // Command+Return only while the field has the keyboard.
      guard field.currentEditor() != nil else { return false }
      if event.isARepeat { return true }
    }
    return perform(action)
  }

  // MARK: The rows

  private func click(row index: Int, showing suggestionID: Int) {
    // The release opens the row the press began on, or nothing if its
    // results changed meanwhile.
    guard model.suggestions.indices.contains(index), model.suggestions[index].suggestionID == suggestionID else {
      return
    }
    model.select(index)
    model.submit()
  }

  /// Asks to delete the suggestion `suggestionID` names, if the bar still
  /// lists it; returns whether it asked.
  private func delete(_ suggestionID: Int) -> Bool {
    guard let suggestion = model.suggestions.first(where: { $0.suggestionID == suggestionID }) else { return false }
    return model.delete(suggestion)
  }

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  /// In Dark Mode, Arc's darker fill, about (30, 32, 32) as measured, and its
  /// border: in Light Mode a hairline of solid mid-grey; in Dark Mode a point
  /// of grey, its inner half lighter. Each value is set to measure as Arc's,
  /// as the window draws greys a little lighter.
  private func updateColors() {
    let isDark = effectiveAppearance.isDark
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      fill.backgroundColor =
        (isDark ? NSColor(srgbRed: 0.085, green: 0.093, blue: 0.093, alpha: 1) : OverlayStyle.backgroundColor).cgColor
      border.borderColor = NSColor.sRGBGrey(isDark ? 0.235 : 0.65).cgColor
      innerBorder.borderColor = NSColor.sRGBGrey(0.3).cgColor
      innerBorder.isHidden = !isDark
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
    innerBorder.frame = bounds.insetBy(dx: 0.5, dy: 0.5)
    CATransaction.commit()
    layoutFieldRow()
    divider.frame = CGRect(
      x: Metrics.dividerInset, y: Metrics.fieldHeight, width: bounds.width - 2 * Metrics.dividerInset,
      height: Metrics.dividerHeight)
    let rowsTop = Metrics.fieldHeight + Metrics.dividerHeight + Metrics.rowsTop
    for (index, row) in rows.enumerated() {
      row.frame = CGRect(
        x: Metrics.rowsInset, y: rowsTop + CGFloat(index) * Metrics.rowHeight,
        width: bounds.width - 2 * Metrics.rowsInset, height: Metrics.rowHeight)
    }
  }

  /// The icon, the chip, the field and the hint, 12 pt apart, each in the
  /// middle of the 64 pt row.
  private func layoutFieldRow() {
    let middle = Metrics.fieldHeight / 2
    var x = Metrics.horizontalPadding
    let iconRoom = CGRect(x: x, y: middle - Metrics.iconSize / 2, width: Metrics.iconSize, height: Metrics.iconSize)
    magnifier.frame = iconRoom
    magnifier.placeSymbol()
    engineIcon.frame = iconRoom
    x += Metrics.iconSize + Metrics.spacing
    if !chip.isHidden {
      let size = chip.size
      chip.frame = CGRect(x: x, y: middle - size.height / 2, width: size.width, height: size.height)
      x += size.width + Metrics.spacing
    }
    var end = bounds.width - Metrics.horizontalPadding
    if !hint.isHidden {
      let size = hint.size
      hint.frame = CGRect(x: end - size.width, y: middle - size.height / 2, width: size.width, height: size.height)
      end -= size.width + Metrics.spacing
    }
    let height = Metrics.fieldFrameHeight
    field.frame = CGRect(
      x: x - Metrics.fieldOutset, y: middle - height / 2, width: max(0, end - x) + 2 * Metrics.fieldOutset,
      height: height)
  }
}

/// The command bar's field and find's: plain, with no border, background or
/// focus ring, on one line that scrolls.
final class OverlayTextField: NSTextField {
  init() {
    super.init(frame: .zero)
    isBordered = false
    drawsBackground = false
    focusRingType = .none
    cell?.usesSingleLineMode = true
    cell?.isScrollable = true
    cell?.wraps = false
    lineBreakMode = .byClipping
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var mouseDownCanMoveWindow: Bool { false }

  /// What's in the field: its editor's text while it's edited, marked text
  /// included.
  var text: String {
    (currentEditor() as? NSTextView)?.string ?? stringValue
  }

  /// Whether an input method is composing text in the field.
  var hasMarkedText: Bool {
    (currentEditor() as? NSTextView)?.hasMarkedText() ?? false
  }
}

/// The engine's icon, in the magnifier's place while its search is offered and
/// in keyword mode, as in Arc, which draws it about 1.15 times its rows'
/// favicons: stretched to 18 pt.
private final class EngineIconView: NSView {
  var image: NSImage? {
    didSet { if image !== oldValue { needsDisplay = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityIdentifier("clair.commandBarEngineIcon")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func isAccessibilityEnabled() -> Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    NSGraphicsContext.current?.imageInterpolation = .high
    image?.draw(in: bounds)
  }
}

/// The search engine's name in keyword mode: 13 pt semibold in a capsule of
/// the accent at 18%.
private final class KeywordChipView: ElementView {
  private let label = TextLabel(font: CommandBarPanelView.Metrics.chipFont, color: .labelColor)
  private let capsule = CALayer()

  var text: String? {
    didSet {
      guard text != oldValue else { return }
      label.stringValue = text ?? ""
      setAccessibilityValue(text)
      needsLayout = true
    }
  }

  init() {
    super.init(.staticText, identifier: "clair.commandBarKeyword")
    wantsLayer = true
    capsule.cornerCurve = .continuous
    layer?.addSublayer(capsule)
    label.setAccessibilityElement(false)
    addSubview(label)
    updateColors()
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The text and its padding.
  var size: CGSize {
    let text = label.intrinsicContentSize
    let padding = CommandBarPanelView.Metrics.chipPadding
    return CGSize(width: text.width + 2 * padding.width, height: text.height + 2 * padding.height)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      capsule.backgroundColor = NSColor.accent(opacity: 0.18).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = bounds
    capsule.cornerRadius = bounds.height / 2
    CATransaction.commit()
    let padding = CommandBarPanelView.Metrics.chipPadding
    label.frame = onPixels(
      CGRect(
        x: padding.width, y: padding.height, width: bounds.width - 2 * padding.width,
        height: bounds.height - 2 * padding.height))
  }
}

/// "Search <engine>" and a flat Tab key, while the selected row offers its
/// engine: Arc's hint, measured: 13 pt text, (182) on (251) in Light Mode and
/// (119) on (31) in Dark, before the key. VoiceOver reads both as one text.
private final class KeywordHintView: ElementView {
  /// The key: 30 × 24 pt at least, filled like a hovered row, its label (137)
  /// on (242) in Light Mode and (193) on (46) in Dark. Not the tooltip's key
  /// cap, which is tinted and raised.
  enum Key {
    static let minimumSize = CGSize(width: 30, height: 24)
    static let padding: CGFloat = 5
    static let cornerRadius: CGFloat = 6
  }

  private let label = TextLabel(font: CommandBarPanelView.Metrics.hintFont, color: .primary(opacity: 0.39))
  /// "Tab" is a key's name, as the tooltips' keys are, not a lookup.
  private let keyLabel = TextLabel("Tab", font: CommandBarPanelView.Metrics.hintFont, color: .labelColor)
  private let keyFill = CALayer()

  var engine: String? {
    didSet {
      guard engine != oldValue, let engine else { return }
      label.stringValue = String(
        localized: "Search \(engine)", bundle: #bundle,
        comment: """
          Command bar hint, beside a Tab key that switches the field to search with one engine. The placeholder is \
          the search engine's name, such as Google.
          """)
      setAccessibilityValue("\(label.stringValue), \(keyLabel.stringValue)")
      needsLayout = true
    }
  }

  init() {
    super.init(.staticText, identifier: "")
    wantsLayer = true
    keyFill.cornerCurve = .continuous
    keyFill.cornerRadius = Key.cornerRadius
    layer?.addSublayer(keyFill)
    for text in [label, keyLabel] {
      text.setAccessibilityElement(false)
      addSubview(text)
    }
    updateColors()
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private var keySize: CGSize {
    let text = keyLabel.intrinsicContentSize
    return CGSize(
      width: max(Key.minimumSize.width, text.width + 2 * Key.padding), height: max(Key.minimumSize.height, text.height))
  }

  var size: CGSize {
    let text = label.intrinsicContentSize, key = keySize
    return CGSize(
      width: text.width + CommandBarPanelView.Metrics.hintSpacing + key.width, height: max(text.height, key.height))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    let isDark = effectiveAppearance.isDark
    keyLabel.textColor = .primary(opacity: isDark ? 0.77 : 0.6)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      keyFill.backgroundColor = NSColor.primary(opacity: isDark ? 0.07 : 0.04).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    let text = label.intrinsicContentSize, key = keySize
    label.frame = onPixels(CGRect(x: 0, y: (bounds.height - text.height) / 2, width: text.width, height: text.height))
    let keyFrame = onPixels(
      CGRect(
        x: bounds.width - key.width, y: (bounds.height - key.height) / 2, width: key.width, height: key.height))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    keyFill.frame = keyFrame
    CATransaction.commit()
    let keyText = keyLabel.intrinsicContentSize
    keyLabel.frame = onPixels(
      CGRect(
        x: keyFrame.midX - keyText.width / 2, y: keyFrame.midY - keyText.height / 2, width: keyText.width,
        height: keyText.height))
  }
}

/// One of the command bar's five rows: 50 pt that take the pointer, with a
/// 46 pt fill in the middle (design D11). Hover tints it and never moves the
/// selection, as in Arc; a click opens it. VoiceOver reads it as one element.
final class SuggestionRowView: ElementView {
  enum Metrics {
    static let fillInset: CGFloat = 2
    static let cornerRadius: CGFloat = 8
    static let padding: CGFloat = 11
    static let spacing: CGFloat = 12
    static let iconSize: CGFloat = 16
    static let font = NSFont.systemFont(ofSize: 15)
    static let titleFont = NSFont.systemFont(ofSize: 15, weight: .medium)
    /// The "Switch to Tab" tag: `.caption`, 6 pt and 2 pt in a capsule.
    static let tagFont = NSFont.systemFont(ofSize: 10)
    static let tagPadding = CGSize(width: 6, height: 2)
    /// The ×, and the room after it: Arc's ends 15 pt inside the row.
    static let deleteSize: CGFloat = 24
    static let deleteTrailing: CGFloat = 4
  }

  let index: Int
  /// A click on the row: its index, and the suggestion it showed when the
  /// press began.
  var onClick: (Int, Int) -> Void = { _, _ in }
  /// Asks to delete a suggestion, and says whether it did.
  var onDelete: (Int) -> Bool = { _ in false }

  private(set) var suggestion: (any ClairSuggestion)?
  private(set) var isSelected = false
  private let fill = CALayer()
  private let icon = RowIconView()
  let title = TextLabel(font: Metrics.font, color: .labelColor)
  private let tabTag = TabTagView()
  let deleteButton = SuggestionDeleteButton()
  private(set) lazy var hover = HoverTracker(self) { [weak self] _ in self?.updateLook() }
  /// The suggestion the press began on, on the row or on its ×.
  private var pressedSuggestionID: Int?
  private var pressedDeleteID: Int?

  init(index: Int) {
    self.index = index
    super.init(.unknown, identifier: "clair.suggestion")
    wantsLayer = true
    fill.cornerCurve = .continuous
    fill.cornerRadius = Metrics.cornerRadius
    layer?.addSublayer(fill)
    title.setAccessibilityElement(false)
    title.lineBreakMode = .byTruncatingMiddle
    for view in [icon, title, tabTag, deleteButton] as [NSView] { addSubview(view) }
    deleteButton.onPress = { [weak self] in self?.pressedDeleteID = self?.suggestion?.suggestionID }
    // The release deletes the suggestion the press began on, and nothing if
    // the row shows another by then, as a row's click opens.
    deleteButton.onClick = { [weak self] in
      guard let self, let id = self.pressedDeleteID else { return }
      self.pressedDeleteID = nil
      guard self.suggestion?.suggestionID == id else { return }
      _ = self.onDelete(id)
    }
    onAccessibilityPress = { [weak self] in
      guard let self, let id = self.suggestion?.suggestionID else { return }
      self.onClick(self.index, id)
    }
  }

  /// Hidden, a row shows no suggestion, which a press or an action held from
  /// before could reach.
  func hide() {
    isHidden = true
    suggestion = nil
    setAccessibilityCustomActions(nil)
  }

  /// Shows `suggestion`, selected or not.
  func show(_ suggestion: any ClairSuggestion, isSelected: Bool) {
    let changed = self.suggestion !== suggestion
    self.suggestion = suggestion
    self.isSelected = isSelected
    if changed {
      setAccessibilityLabel(SuggestionDisplay.accessibilityText(of: suggestion))
      icon.show(suggestion.icon, symbol: SuggestionDisplay.symbol(of: suggestion))
      tabTag.isHidden = !suggestion.hasTabMatch
      setAccessibilityCustomActions(
        suggestion.canDelete
          ? [
            NSAccessibilityCustomAction(name: SuggestionDisplay.deleteSuggestion) {
              [weak self, id = suggestion.suggestionID] in
              // The suggestion the action was made for, and nothing if the row
              // shows another by the time VoiceOver runs it.
              MainActor.assumeIsolated {
                guard let self, self.suggestion?.suggestionID == id else { return false }
                return self.onDelete(id)
              }
            }
          ] : nil)
    }
    setAccessibilitySelected(isSelected)
    updateLook()
  }

  /// The title in medium weight, then " — domain" when it differs, one line
  /// truncated in its middle.
  static func text(of suggestion: any ClairSuggestion, isSelected: Bool) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingMiddle
    let text = NSMutableAttributedString(
      string: suggestion.contents,
      attributes: [
        .font: Metrics.titleFont, .foregroundColor: isSelected ? NSColor.white : NSColor.labelColor,
        .paragraphStyle: paragraph,
      ])
    if let domain = SuggestionDisplay.domain(of: suggestion) {
      text.append(
        NSAttributedString(
          string: " — \(domain)",
          attributes: [
            .font: Metrics.font,
            .foregroundColor: isSelected ? NSColor.white.withAlphaComponent(0.75) : NSColor.secondary(opacity: 0.8),
            .paragraphStyle: paragraph,
          ]))
    }
    return text
  }

  private var showsDelete: Bool { hover.isHovered && suggestion?.canDelete == true }

  private func updateLook() {
    guard let suggestion else { return }
    title.attributedStringValue = Self.text(of: suggestion, isSelected: isSelected)
    icon.isSelected = isSelected
    tabTag.isSelected = isSelected
    deleteButton.isOnSelectedRow = isSelected
    deleteButton.isHidden = !showsDelete
    updateFill()
    needsLayout = true
  }

  /// The accent when selected, and when hovered Arc's (242) on its (251)
  /// panel in Light Mode, about 4% black, and (47) on (31) in Dark Mode,
  /// about 7% white.
  private func updateFill() {
    let isDark = effectiveAppearance.isDark
    let color: NSColor =
      isSelected
      ? OverlayStyle.accentColor : hover.isHovered ? .primary(opacity: isDark ? 0.07 : 0.04) : .clear
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      fill.backgroundColor = color.cgColor
      CATransaction.commit()
    }
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateFill()
  }

  override func layout() {
    super.layout()
    let room = bounds.insetBy(dx: 0, dy: Metrics.fillInset)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = room
    CATransaction.commit()
    var x = Metrics.padding
    icon.frame = onPixels(
      CGRect(x: x, y: room.midY - Metrics.iconSize / 2, width: Metrics.iconSize, height: Metrics.iconSize))
    icon.needsLayout = true
    x += Metrics.iconSize + Metrics.spacing
    // From the trailing end: the ×, then the tag, each 12 pt after what's
    // before it, and the gap that fills the rest, an item too.
    var end = room.width - Metrics.padding
    if showsDelete {
      end -= Metrics.deleteTrailing
      deleteButton.frame = onPixels(
        CGRect(
          x: end - Metrics.deleteSize, y: room.midY - Metrics.deleteSize / 2, width: Metrics.deleteSize,
          height: Metrics.deleteSize))
      end -= Metrics.deleteSize + Metrics.spacing
    }
    if !tabTag.isHidden {
      let size = tabTag.size
      tabTag.frame = onPixels(
        CGRect(x: end - size.width, y: room.midY - size.height / 2, width: size.width, height: size.height))
      end -= size.width + Metrics.spacing
    }
    end -= Metrics.spacing
    let text = title.intrinsicContentSize
    title.frame = onPixels(
      CGRect(x: x, y: room.midY - text.height / 2, width: min(text.width, max(0, end - x)), height: text.height))
  }

  // MARK: The pointer

  override var mouseDownCanMoveWindow: Bool { false }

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

  /// The whole 50 pt takes the press, so the rows tile with no gap, but for
  /// the ×, which takes its own.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, frame.contains(point) else { return nil }
    if !deleteButton.isHidden, let hit = deleteButton.hitTest(convert(point, from: superview)) { return hit }
    return self
  }

  override func mouseDown(with event: NSEvent) {
    pressedSuggestionID = suggestion?.suggestionID
  }

  override func mouseUp(with event: NSEvent) {
    defer { pressedSuggestionID = nil }
    guard let pressed = pressedSuggestionID, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    onClick(index, pressed)
  }
}

/// A row's favicon stretched to 16 pt, or the symbol of its kind, grey, or
/// white on the selected row.
private final class RowIconView: NSView {
  private let symbol = SymbolView()
  private var image: NSImage?
  var isSelected = false {
    didSet { if isSelected != oldValue { symbol.color = isSelected ? .white : OverlayStyle.secondaryColor } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    symbol.color = OverlayStyle.secondaryColor
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ image: NSImage?, symbol name: String) {
    self.image = image
    symbol.isHidden = image != nil
    // The body font's size, as SwiftUI's `Image(systemName:)` has with none.
    if image == nil { symbol.show(name, size: 13) }
    needsDisplay = true
    needsLayout = true
  }

  override func layout() {
    super.layout()
    symbol.place(in: bounds)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let image else { return }
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: bounds)
  }
}

/// "Switch to Tab", in a capsule of the label colour at 15%, or white at 15%
/// on the selected row.
private final class TabTagView: NSView {
  private let label = TextLabel(
    SuggestionDisplay.switchToTab, font: SuggestionRowView.Metrics.tagFont, color: .labelColor)
  private let capsule = CALayer()
  var isSelected = false {
    didSet { if isSelected != oldValue { updateColors() } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    capsule.cornerCurve = .continuous
    layer?.addSublayer(capsule)
    label.setAccessibilityElement(false)
    addSubview(label)
    setAccessibilityElement(false)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  var size: CGSize {
    let text = label.intrinsicContentSize
    let padding = SuggestionRowView.Metrics.tagPadding
    return CGSize(width: text.width + 2 * padding.width, height: text.height + 2 * padding.height)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    label.textColor = isSelected ? .white : .labelColor
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      capsule.backgroundColor = (isSelected ? NSColor.white.withAlphaComponent(0.15) : .primary(opacity: 0.15)).cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = bounds
    capsule.cornerRadius = bounds.height / 2
    CATransaction.commit()
    let padding = SuggestionRowView.Metrics.tagPadding
    label.frame = onPixels(bounds.insetBy(dx: padding.width, dy: padding.height))
  }
}

/// The × on a suggestion that can be deleted (design D5), measured on Arc's:
/// 24 pt, a 12 pt `xmark`, under the pointer a background that darkens the
/// row by about 6% in Light Mode and lightens it by about 7% in Dark Mode. It
/// dims while pressed. VoiceOver finds the row's action instead.
final class SuggestionDeleteButton: NSControl {
  static let pressedOpacity: CGFloat = 0.75
  /// The press that may click, as it begins.
  var onPress: () -> Void = {}
  var onClick: () -> Void = {}
  var isOnSelectedRow = false {
    didSet { if isOnSelectedRow != oldValue { updateLook() } }
  }

  private let chrome = CALayer()
  private let symbol = SymbolView()
  private(set) lazy var hover = HoverTracker(self) { [weak self] _ in self?.hoverChanged() }
  private var isTracking = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { updateLook() } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    chrome.cornerCurve = .continuous
    chrome.cornerRadius = 6
    layer?.addSublayer(chrome)
    symbol.show("xmark", size: 12)
    addSubview(symbol)
    updateLook()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override func isAccessibilityElement() -> Bool { false }
  override var acceptsFirstResponder: Bool { false }

  private func updateLook() {
    symbol.color = isOnSelectedRow ? .white : OverlayStyle.secondaryColor
    let isDark = effectiveAppearance.isDark
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      chrome.backgroundColor =
        hover.isHovered ? NSColor.primary(opacity: isDark ? 0.07 : 0.06).cgColor : NSColor.clear.cgColor
      CATransaction.commit()
    }
    alphaValue = isPressed ? Self.pressedOpacity : 1
  }

  private func hoverChanged() {
    updateLook()
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self,
      tooltip: Tooltip(text: SuggestionDisplay.deleteSuggestion, shortcut: ["⌥", "⌘", "⌫"]))
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateLook()
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    chrome.frame = bounds
    CATransaction.commit()
    symbol.place(in: bounds)
  }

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

  override func hitTest(_ point: NSPoint) -> NSView? {
    !isHidden && frame.contains(point) ? self : nil
  }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
    isPressed = true
    onPress()
  }

  override func mouseDragged(with event: NSEvent) {
    isPressed = isTracking && bounds.contains(convert(event.locationInWindow, from: nil))
  }

  override func mouseUp(with event: NSEvent) {
    let clicked = isTracking && bounds.contains(convert(event.locationInWindow, from: nil))
    isTracking = false
    isPressed = false
    if clicked { onClick() }
  }
}
