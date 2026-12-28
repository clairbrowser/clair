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
    // A tab whose page has no favicon, as in Arc.
    case .openTab: "globe"
    // The shape of Dia's bookmark button.
    case .bookmark: "bookmark"
    @unknown default: "globe"
    }
  }

  /// The most characters of an address a row shows.
  static let maxAddressLength = 70

  /// The page's address with its path, without the scheme and "www.", when it
  /// says more than the title; none for a search, or for an open tab, which the
  /// row switches to.
  static func address(of suggestion: any ClairSuggestion) -> String? {
    guard suggestion.kind != .search, !suggestion.hasTabMatch else { return nil }
    let address = shortened(suggestion.fieldText)
    guard !address.isEmpty, address.lowercased() != shortened(suggestion.contents).lowercased() else { return nil }
    return address.count > maxAddressLength ? address.prefix(maxAddressLength - 3) + "…" : address
  }

  private static func shortened(_ address: String) -> String {
    var rest = address[...]
    for scheme in ["https://", "http://"] where rest.lowercased().hasPrefix(scheme) { rest = rest.dropFirst(scheme.count) }
    let text = URLDisplay.withoutWWW(String(rest))
    return text.hasSuffix("/") ? String(text.dropLast()) : text
  }

  /// "Switch to Tab", at the end of a row that switches to an open tab.
  static var switchToTab: String {
    String(
      localized: "Switch to Tab", bundle: #bundle,
      comment: """
        Command bar: a suggestion that switches to a tab already open on that page. At the row's end, also read by \
        VoiceOver.
        """)
  }

  /// The row as VoiceOver reads it: its text, its address, whether it
  /// switches to an open tab, and whether it's a bookmark, which its icon
  /// says.
  static func accessibilityText(of suggestion: any ClairSuggestion) -> String {
    var parts = [suggestion.contents]
    if let address = address(of: suggestion) { parts.append(address) }
    if suggestion.hasTabMatch {
      parts.append(switchToTab)
    }
    if suggestion.kind == .bookmark {
      parts.append(
        String(
          localized: "Bookmark", bundle: #bundle,
          comment: "VoiceOver, after a command bar suggestion's title and address: the suggestion is a bookmark."))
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

/// What a key pressed in the command bar's field does. The field editor turns
/// the key into a command after the input method has had its turn, so a key
/// that ends a composition never reaches here.
enum CommandBarKey: Equatable {
  /// Up or Down alone. With modifiers they move the caret, or select.
  case moveSelection(Int)
  /// Tab: keyword mode, when the selected row offers it.
  case acceptKeyword
  /// Shift+Tab selects the field's text and keeps the keyboard there: the
  /// panel has no other control that takes it.
  case selectAll
  case submit(CommandBarTarget)
  /// Esc: leaves keyword mode, or closes the bar.
  case cancel
  /// Delete in the empty field: leaves keyword mode.
  case leaveKeywordMode
  /// Option+Command+Delete.
  case deleteSelected
  /// Taken, and nothing done: a held Return, and Ctrl+Return.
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
    let modifiers = modifiers.intersection(modifierMask)
    // Ctrl+N and Ctrl+P, also moveDown: and moveUp:, aren't arrows, and edit
    // the text.
    if let arrow { return modifiers.isEmpty ? .moveSelection(arrow) : .pass }
    switch selector {
    case #selector(NSResponder.insertTab(_:)):
      return .acceptKeyword
    case #selector(NSResponder.insertBacktab(_:)):
      return .selectAll
    case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
      return isRepeat ? .nothing : .submit(target(for: modifiers))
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

  /// Where Return opens the row with `modifiers` held.
  static func target(for modifiers: NSEvent.ModifierFlags) -> CommandBarTarget {
    if modifiers.contains(.shift) { return .newTab }
    if modifiers.contains(.command) { return .backgroundTab }
    return modifiers.contains(.option) ? .split : .usual
  }

  /// What a key equivalent does while the command bar shows: Option+Command+
  /// Delete and Command+Return, which reach no menu. Nil for every other key,
  /// which goes on to the menus and the page.
  static func keyEquivalent(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> CommandBarKey? {
    let modifiers = modifiers.intersection(modifierMask)
    switch keyCode {
    // kVK_Delete.
    case 51 where modifiers == [.option, .command]:
      return .deleteSelected
    // kVK_Return and kVK_ANSI_KeypadEnter.
    case 36 where modifiers.contains(.command), 76 where modifiers.contains(.command):
      return .submit(target(for: modifiers))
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

/// The command bar's panel: the field and up to five rows, floating over the
/// window, in a column: the field's row, the line under it and a column of
/// the rows, whose hidden ones it leaves out, so its height is its content's
/// and it grows downwards from its top. It shows one `CommandBarModel`, which
/// it reads as it updates its constraints, and is made anew for the next.
final class CommandBarPanelView: ElementView, NSTextFieldDelegate {
  enum Metrics {
    static let width: CGFloat = 766
    static let fieldHeight: CGFloat = 64
    /// The rows, and the gap between them, which takes no hover or click.
    static let rowHeight: CGFloat = 46
    static let rowSpacing: CGFloat = 4
    static let horizontalPadding: CGFloat = 20
    /// Between the field's icon and its text, whose column the rows' titles
    /// share, and between the rest of the field's row.
    static let iconSpacing: CGFloat = 8
    static let spacing: CGFloat = 12
    /// The icon's column, over the rows' icons', and the icon of a page in it.
    static let iconColumn: CGFloat = 24
    static let iconSize: CGFloat = 20
    static let iconCornerRadius: CGFloat = 5
    /// The line between the field and the rows, inset each side.
    static let dividerInset: CGFloat = 16
    static let dividerHeight: CGFloat = 1
    /// Around the rows.
    static let rowsInset: CGFloat = 10
    static let rowsTop: CGFloat = 5
    static let rowsBottom: CGFloat = 12
    static let cornerRadius: CGFloat = 14
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.25, 30, 12)
    static let fieldFont = NSFont.systemFont(ofSize: 19, weight: .medium)
    /// The field's height. Its frame is 2 pt beyond its room each side,
    /// where its alignment rectangle, which the row places, ends; VoiceOver
    /// reads it a point larger each way.
    static let fieldFrameHeight: CGFloat = 22
    static let chipFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let chipPadding: CGFloat = 10.5
    static let chipHeight: CGFloat = 23
    static let chipShadow: (opacity: Float, radius: CGFloat) = (0.3, 8)
    static let hintFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static let hintKeyFont = NSFont.systemFont(ofSize: 13)
    static let hintSpacing: CGFloat = 7
    /// The panel's top, as a share of the window's height: about a third of
    /// the way down, as in Arc.
    static let topShare: CGFloat = 0.34
    /// Over a split's pane, the panel's top above the pane's middle.
    static let riseOverPane: CGFloat = 168
    /// The panel's height with every row, which it opens with room for.
    static let tallest: CGFloat = {
      let rows = CGFloat(CommandBarModel.maxRows)
      return fieldHeight + dividerHeight + rowsTop + rows * rowHeight + (rows - 1) * rowSpacing + rowsBottom
    }()
  }

  let model: CommandBarModel

  private let fill = CALayer()
  private let border = CALayer()
  /// Dark Mode's second, lighter line, inside the first.
  private let innerBorder = CALayer()
  private let column = NSStackView()
  private let fieldRow = NSStackView()
  /// The magnifier, the globe or a page's icon.
  private let iconSlot = NSView()
  private let magnifier = SymbolElementView("magnifyingglass", size: 16, color: .labelColor)
  private let globe = SymbolElementView("globe", size: 16, color: .labelColor)
  private let pageIcon = FieldIconView()
  private let chip = KeywordChipView()
  let field = OverlayTextField()
  private let hint = KeywordHintView()
  private let divider = DynamicFillView(color: .primary(opacity: 0.08))
  /// The line's room, as wide as the panel.
  private let dividerRow = NSView()
  /// The rows, in a column that leaves out the hidden ones.
  private let rowsColumn = NSStackView()
  private(set) var rows: [SuggestionRowView] = []
  /// Writes the model's text into the field when it changes elsewhere, which
  /// isn't layout.
  private var textEffect: ModelEffect?
  /// The field's placeholders, worded once: a lookup in the catalog isn't
  /// for a layout pass.
  private let placeholder = String(
    localized: "Search or Enter URL…", bundle: #bundle,
    comment: """
      Placeholder of the command bar's field and of the URL field when it's empty. Type a search or a web \
      address there.
      """)
  private let keywordPlaceholder = String(
    localized: "Search…", bundle: #bundle,
    comment: "Placeholder of the command bar's field while it searches with one search engine (keyword mode).")
  /// The rows listed, by suggestion, and where the pointer was as they last
  /// changed: until it moves from there, a row that comes under it isn't
  /// hovered.
  private var listedIDs: [Int] = []
  private var restingPointer: NSPoint?
  /// Where the pointer is on the screen. Tests replace it.
  var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The site's colour while a site search is entered: round the panel, and
  /// through it.
  private let glow = CALayer()
  private let wash = CALayer()

  init(model: CommandBarModel) {
    self.model = model
    super.init(.group, identifier: "clair.commandBar")
    wantsLayer = true
    layer?.masksToBounds = false
    fill.cornerCurve = .continuous
    fill.cornerRadius = Metrics.cornerRadius
    // Only the panel casts the shadow: the selected row's fill casts none of
    // its own.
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
    glow.shadowOffset = .zero
    glow.shadowOpacity = 0
    wash.cornerCurve = .continuous
    wash.cornerRadius = Metrics.cornerRadius
    wash.opacity = 0
    for layer in [glow, fill, wash] { self.layer?.addSublayer(layer) }
    field.font = Metrics.fieldFont
    field.stringValue = model.fieldText
    field.placeholderString = placeholder
    field.delegate = self
    field.setAccessibilityIdentifier("clair.commandBarField")
    makeFieldRow()
    makeRows()
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.detachesHiddenViews = true
    column.spacing = 0
    // Its width is the window's to give (`WindowOverlaysView`), below what
    // a stack hugs its views with: so are its rows'.
    column.setHuggingPriority(.init(1), for: .horizontal)
    for view in [fieldRow, dividerRow, rowsColumn] { column.addArrangedSubview(view) }
    addSubview(constrained: column)
    NSLayoutConstraint.activate(
      [
        column.leadingAnchor.constraint(equalTo: leadingAnchor),
        column.trailingAnchor.constraint(equalTo: trailingAnchor),
        column.topAnchor.constraint(equalTo: topAnchor),
        column.bottomAnchor.constraint(equalTo: bottomAnchor),
      ] + [fieldRow, dividerRow, rowsColumn].map { $0.widthAnchor.constraint(equalTo: column.widthAnchor) })
    // Above the views, so the rows' fills don't cover the border.
    layer?.addSublayer(border)
    layer?.addSublayer(innerBorder)
    updateColors()
  }

  /// The icon, the chip, the field and the hint, each in the middle of the
  /// 64 pt row.
  private func makeFieldRow() {
    iconSlot.translatesAutoresizingMaskIntoConstraints = false
    for icon in [magnifier, globe, pageIcon] as [NSView] {
      iconSlot.addSubview(constrained: icon)
      NSLayoutConstraint.activate([
        icon.centerXAnchor.constraint(equalTo: iconSlot.centerXAnchor),
        icon.centerYAnchor.constraint(equalTo: iconSlot.centerYAnchor),
      ])
    }
    globe.isHidden = true
    pageIcon.isHidden = true
    NSLayoutConstraint.activate([
      iconSlot.widthAnchor.constraint(equalToConstant: Metrics.iconColumn),
      iconSlot.heightAnchor.constraint(equalToConstant: Metrics.iconColumn),
      pageIcon.widthAnchor.constraint(equalToConstant: Metrics.iconSize),
      pageIcon.heightAnchor.constraint(equalToConstant: Metrics.iconSize),
      field.heightAnchor.constraint(equalToConstant: Metrics.fieldFrameHeight),
      field.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
    ])
    chip.isHidden = true
    hint.isHidden = true
    fieldRow.orientation = .horizontal
    fieldRow.alignment = .centerY
    fieldRow.distribution = .fill
    fieldRow.detachesHiddenViews = true
    fieldRow.setHuggingPriority(.init(1), for: .horizontal)
    fieldRow.spacing = Metrics.spacing
    fieldRow.edgeInsets = NSEdgeInsets(
      top: 0, left: Metrics.horizontalPadding, bottom: 0, right: Metrics.horizontalPadding)
    for view in [iconSlot, chip, field, hint] as [NSView] { fieldRow.addArrangedSubview(view) }
    fieldRow.setCustomSpacing(Metrics.iconSpacing, after: iconSlot)
    fieldRow.heightAnchor.constraint(equalToConstant: Metrics.fieldHeight).isActive = true
  }

  /// The line, and the rows' column.
  private func makeRows() {
    dividerRow.translatesAutoresizingMaskIntoConstraints = false
    dividerRow.addSubview(constrained: divider)
    NSLayoutConstraint.activate([
      divider.leadingAnchor.constraint(equalTo: dividerRow.leadingAnchor, constant: Metrics.dividerInset),
      divider.trailingAnchor.constraint(equalTo: dividerRow.trailingAnchor, constant: -Metrics.dividerInset),
      divider.topAnchor.constraint(equalTo: dividerRow.topAnchor),
      divider.bottomAnchor.constraint(equalTo: dividerRow.bottomAnchor),
      dividerRow.heightAnchor.constraint(equalToConstant: Metrics.dividerHeight),
    ])
    dividerRow.isHidden = true
    rowsColumn.orientation = .vertical
    rowsColumn.alignment = .leading
    rowsColumn.distribution = .fill
    rowsColumn.detachesHiddenViews = true
    rowsColumn.setHuggingPriority(.init(1), for: .horizontal)
    rowsColumn.spacing = Metrics.rowSpacing
    rowsColumn.edgeInsets = NSEdgeInsets(
      top: Metrics.rowsTop, left: Metrics.rowsInset, bottom: Metrics.rowsBottom, right: Metrics.rowsInset)
    rowsColumn.isHidden = true
    for index in 0..<CommandBarModel.maxRows {
      let row = SuggestionRowView(index: index)
      row.isHidden = true
      row.onClick = { [weak self] index, suggestionID in self?.click(row: index, showing: suggestionID) }
      row.onDelete = { [weak self] suggestionID in self?.delete(suggestionID) ?? false }
      rows.append(row)
      rowsColumn.addArrangedSubview(row)
      NSLayoutConstraint.activate([
        row.heightAnchor.constraint(equalToConstant: Metrics.rowHeight),
        row.widthAnchor.constraint(equalTo: rowsColumn.widthAnchor, constant: -2 * Metrics.rowsInset),
      ])
    }
  }

  override var mouseDownCanMoveWindow: Bool { false }
  /// A press on the panel stays on it: the scrim under it would close it.
  override func mouseDown(with event: NSEvent) {}

  /// Focused, for VoiceOver, while its field has the keyboard.
  override func isAccessibilityFocused() -> Bool { field.currentEditor() != nil }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      textEffect?.stop()
    } else if let textEffect {
      textEffect.start()
    } else {
      textEffect = ModelEffect { [weak self] in self?.followText() }
    }
  }

  // MARK: The model

  /// The rows, the keyword's chip and hint, from the model: what the panel
  /// holds, which changes its column, so here and not in `layout()`.
  override func updateConstraints() {
    let suggestions = model.suggestions
    let selection = model.selection
    let ids = suggestions.map(\.suggestionID)
    if ids != listedIDs {
      listedIDs = ids
      restingPointer = pointerLocation()
    }
    for (index, row) in rows.enumerated() {
      if index < suggestions.count {
        row.show(suggestions[index], isSelected: index == selection)
        row.isHidden = false
      } else if !row.isHidden || row.suggestion != nil {
        row.hide()
      }
    }
    dividerRow.isHidden = suggestions.isEmpty
    rowsColumn.isHidden = suggestions.isEmpty
    showIcon(model.fieldIcon)
    showKeyword(name: model.keywordName, color: model.siteSearchColor, offered: model.offeredKeywordName)
    super.updateConstraints()
  }

  /// A backstop for the field's text: the keys write it at once
  /// (`writeModelText`), and anything else that changes what the field shows,
  /// such as a row that goes from under the arrow keys, writes it here, a turn
  /// later, never over marked text.
  private func followText() {
    let text = model.fieldText
    ModelEffect.untracked { [weak self] in
      guard let self, !self.field.hasMarkedText, self.field.text != text, self.model.fieldText == text else { return }
      self.writeModelText()
    }
  }

  private func showIcon(_ icon: CommandBarFieldIcon) {
    var image: NSImage?
    if case .image(let shown) = icon { image = shown }
    pageIcon.image = image
    pageIcon.isHidden = image == nil
    globe.isHidden = icon != .page
    magnifier.isHidden = icon != .search
  }

  private func showKeyword(name: String?, color: NSColor?, offered: String?) {
    chip.text = name
    chip.color = color
    chip.isHidden = name == nil
    hint.engine = offered
    hint.isHidden = offered == nil
    // In keyword mode the field only searches that engine.
    let placeholder = name == nil ? self.placeholder : keywordPlaceholder
    if field.placeholderString != placeholder { field.placeholderString = placeholder }
  }

  /// Writes the model's text into the field, with the caret at its end,
  /// through its editor while it's edited: setting `stringValue` would end
  /// the edit. Never over marked text.
  private func writeModelText() {
    if let editor = field.currentEditor() as? NSTextView {
      guard !editor.hasMarkedText() else { return }
      let text = model.fieldText
      editor.string = text
      editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
    } else {
      field.stringValue = model.fieldText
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
    // The model hears of the text once an input method has committed it, so
    // the rows don't follow a composition.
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
    return perform(action, in: textView)
  }

  /// Does what `action` says; false lets the field editor have the key.
  @discardableResult
  func perform(_ action: CommandBarKey, in textView: NSTextView? = nil) -> Bool {
    switch action {
    case .moveSelection(let delta):
      model.moveSelection(by: delta)
      if field.text != model.fieldText { writeModelText() }
    case .acceptKeyword:
      // Tab otherwise does nothing, rather than move the keyboard on.
      if model.acceptKeyword() {
        writeModelText()
        siteSearchChanged()
      }
    case .selectAll:
      textView?.selectAll(nil)
    case .submit(let target):
      model.submit(target)
    case .cancel:
      guard model.escapeKeywordMode() else {
        model.cancel()
        break
      }
      // As the bar opened: its text selected.
      writeModelText()
      field.currentEditor()?.selectAll(nil)
      siteSearchChanged()
    case .leaveKeywordMode:
      guard model.deleteBackwardInEmptyField() else { return false }
      writeModelText()
      siteSearchChanged()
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

  /// Option+Command+Delete and Command+Return. AppKit asks every view in the
  /// window, wherever the keyboard is, so every other key is left alone, and
  /// these two too while an input method composes in the field.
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

  // MARK: Entering and leaving a site search

  /// The panel dips and comes back, and on entering a site search the site's
  /// colour glows round it and washes through it. None of it with Reduce
  /// Motion.
  private func siteSearchChanged() {
    for layer in [glow, wash] { layer.removeAllAnimations() }
    guard !reducesMotion(), let layer else { return }
    if layer.animation(forKey: SiteSearchMotion.dipKey) == nil {
      layer.add(SiteSearchMotion.dip(of: layer), forKey: SiteSearchMotion.dipKey)
    }
    guard let color = model.siteSearchColor else { return }
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      glow.shadowColor = color.cgColor
      wash.backgroundColor = color.cgColor
      CATransaction.commit()
    }
    glow.add(SiteSearchMotion.glow(), forKey: "glow")
    wash.add(SiteSearchMotion.wash(), forKey: "wash")
  }

  // MARK: The rows

  /// The pointer's moves over the panel.
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    guard !trackingAreas.contains(where: { $0.owner === self }) else { return }
    addTrackingArea(
      NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
  }

  /// The row the pointer moves over is selected, once it has moved since the
  /// rows last changed: AppKit also reports moves of a pointer at rest, as rows
  /// come under it.
  override func mouseMoved(with event: NSEvent) {
    if let restingPointer {
      guard pointerLocation() != restingPointer else { return }
      self.restingPointer = nil
    }
    guard let row = rows.first(where: { !$0.isHidden && $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) })
    else { return }
    model.hover(row.index)
  }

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

  /// The panel's layers, in its own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    fill.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: Metrics.cornerRadius)
    glow.frame = bounds
    glow.shadowPath = fill.shadowPath
    wash.frame = bounds
    border.frame = bounds
    innerBorder.frame = bounds.insetBy(dx: 0.5, dy: 0.5)
    CATransaction.commit()
  }
}

/// The command bar's field and find's: plain, with no border, background or
/// focus ring, on one line that scrolls.
final class OverlayTextField: NSTextField {
  init() {
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    // Its room is the row's to give: it takes what the row leaves, and gives
    // it up first.
    setContentHuggingPriority(.init(1), for: .horizontal)
    setContentCompressionResistancePriority(.overlayText, for: .horizontal)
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

/// A page's icon before the field, with rounded corners.
private final class FieldIconView: NSView {
  var image: NSImage? {
    didSet { if image !== oldValue { needsDisplay = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.cornerCurve = .continuous
    layer?.cornerRadius = CommandBarPanelView.Metrics.iconCornerRadius
    layer?.masksToBounds = true
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityIdentifier("clair.commandBarPageIcon")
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

/// The search engine's name in keyword mode: white in a capsule of its site's
/// colour, which glows a little, as wide as its text.
private final class KeywordChipView: ElementView {
  private let label = NSTextField.label(
    font: CommandBarPanelView.Metrics.chipFont, color: .white, isElement: false, takesClicks: false)
  private let capsule = CALayer()

  var text: String? {
    didSet {
      guard text != oldValue else { return }
      label.stringValue = text ?? ""
      setAccessibilityValue(text)
    }
  }
  var color: NSColor? {
    didSet { if color != oldValue { updateColors() } }
  }

  init() {
    super.init(.staticText, identifier: "clair.commandBarKeyword")
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    let shadow = CommandBarPanelView.Metrics.chipShadow
    capsule.shadowOffset = .zero
    capsule.shadowOpacity = shadow.opacity
    capsule.shadowRadius = shadow.radius
    capsule.cornerCurve = .continuous
    layer?.addSublayer(capsule)
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    addSubview(constrained: label)
    let padding = CommandBarPanelView.Metrics.chipPadding
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
      heightAnchor.constraint(equalToConstant: CommandBarPanelView.Metrics.chipHeight),
    ])
    updateColors()
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      capsule.backgroundColor = color?.cgColor
      capsule.shadowColor = color?.cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = bounds
    capsule.cornerRadius = bounds.height / 2
    capsule.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: bounds.height / 2)
    CATransaction.commit()
  }
}

/// "Search <engine>" and a flat Tab key, while the first row offers its engine:
/// 13 pt semibold text, (182) on (251) in Light Mode and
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

  private let label = NSTextField.label(
    font: CommandBarPanelView.Metrics.hintFont, color: .primary(opacity: 0.39), isElement: false, takesClicks: false)
  /// "Tab" is a key's name, as the tooltips' keys are, not a lookup.
  private let keyLabel = NSTextField.label(
    "Tab", font: CommandBarPanelView.Metrics.hintKeyFont, color: .labelColor, isElement: false, takesClicks: false)
  private let key = NSView()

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
    }
  }

  init() {
    super.init(.staticText, identifier: "")
    translatesAutoresizingMaskIntoConstraints = false
    key.wantsLayer = true
    key.layer?.cornerCurve = .continuous
    key.layer?.cornerRadius = Key.cornerRadius
    for text in [label, keyLabel] {
      text.setContentCompressionResistancePriority(.control, for: .horizontal)
    }
    addSubview(constrained: label)
    addSubview(constrained: key)
    key.addSubview(constrained: keyLabel)
    let spacing = CommandBarPanelView.Metrics.hintSpacing
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
      label.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
      key.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: spacing),
      key.trailingAnchor.constraint(equalTo: trailingAnchor),
      key.topAnchor.constraint(equalTo: topAnchor),
      key.bottomAnchor.constraint(equalTo: bottomAnchor),
      key.widthAnchor.constraint(greaterThanOrEqualToConstant: Key.minimumSize.width),
      key.heightAnchor.constraint(greaterThanOrEqualToConstant: Key.minimumSize.height),
      keyLabel.centerXAnchor.constraint(equalTo: key.centerXAnchor),
      keyLabel.centerYAnchor.constraint(equalTo: key.centerYAnchor),
      keyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: key.leadingAnchor, constant: Key.padding),
      keyLabel.topAnchor.constraint(greaterThanOrEqualTo: key.topAnchor),
    ])
    // As small as its content lets it be.
    for (anchor, priority) in [(key.widthAnchor, NSLayoutConstraint.Priority.defaultLow), (key.heightAnchor, .defaultLow)] {
      let least = anchor.constraint(equalToConstant: 0)
      least.priority = priority
      least.isActive = true
    }
    updateColors()
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
      key.layer?.backgroundColor = NSColor.primary(opacity: isDark ? 0.07 : 0.04).cgColor
      CATransaction.commit()
    }
  }
}

/// One of the command bar's five rows. The pointer moving over it selects it
/// (`CommandBarPanelView`), and a click opens it. VoiceOver reads it as one
/// element.
///
/// A row of its icon, its title and address, a gap that takes the rest, and at
/// its end "Switch to Tab" with an arrow, or the × while the pointer is on the
/// row; the text is cut short in its middle first.
final class SuggestionRowView: ElementView {
  enum Metrics {
    static let cornerRadius: CGFloat = 8
    static let leading: CGFloat = 10
    static let trailing: CGFloat = 12
    static let spacing: CGFloat = 12
    static let iconSpacing: CGFloat = 8
    /// The icon's and the arrow's tiles, and the ×.
    static let tileSize: CGFloat = 24
    static let tileCornerRadius: CGFloat = 4
    static let tileSpacing: CGFloat = 10
    static let iconSize: CGFloat = 16
    static let font = NSFont.systemFont(ofSize: 13)
    static let titleFont = NSFont.systemFont(ofSize: 13, weight: .medium)
    /// The selected row's fill, a little of the panel showing through.
    static let selectedOpacity: CGFloat = 0.86
    /// The address and "Switch to Tab", on a row that isn't selected.
    static let detailColor = NSColor.secondary(opacity: 0.8)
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
  private let row = NSStackView()
  private let icon = RowIconView()
  let title = NSTextField.label(font: Metrics.font, color: .labelColor, isElement: false, takesClicks: false)
  /// The room between the title and the end, which takes the rest.
  private let gap = NSView()
  private let tabLabel = NSTextField.label(
    SuggestionDisplay.switchToTab, font: Metrics.titleFont, color: Metrics.detailColor, isElement: false,
    takesClicks: false)
  private let arrow = ArrowTileView()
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
    title.lineBreakMode = .byTruncatingMiddle
    title.setContentCompressionResistancePriority(.overlayText, for: .horizontal)
    gap.translatesAutoresizingMaskIntoConstraints = false
    gap.setContentHuggingPriority(.init(1), for: .horizontal)
    NSLayoutConstraint.activate([
      gap.widthAnchor.constraint(greaterThanOrEqualToConstant: 0), gap.heightAnchor.constraint(equalToConstant: 0),
    ])
    tabLabel.setContentCompressionResistancePriority(.control, for: .horizontal)
    tabLabel.isHidden = true
    arrow.isHidden = true
    deleteButton.isHidden = true
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.detachesHiddenViews = true
    row.setHuggingPriority(.init(1), for: .horizontal)
    row.spacing = Metrics.spacing
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.leading, bottom: 0, right: Metrics.trailing)
    for view in [icon, title, gap, tabLabel, arrow, deleteButton] as [NSView] { row.addArrangedSubview(view) }
    row.setCustomSpacing(Metrics.iconSpacing, after: icon)
    row.setCustomSpacing(Metrics.tileSpacing, after: tabLabel)
    addSubview(constrained: row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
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
      tabLabel.isHidden = !suggestion.hasTabMatch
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

  /// The title in medium weight, then " — address" when it says more, one line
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
    if let address = SuggestionDisplay.address(of: suggestion) {
      text.append(
        NSAttributedString(
          string: " — \(address)",
          attributes: [
            .font: Metrics.font,
            .foregroundColor: isSelected ? NSColor.white.withAlphaComponent(0.75) : Metrics.detailColor,
            .paragraphStyle: paragraph,
          ]))
    }
    return text
  }

  /// While the pointer is on the row, and the row selected by it.
  private var showsDelete: Bool { hover.isHovered && isSelected && suggestion?.canDelete == true }

  private func updateLook() {
    guard let suggestion else { return }
    let text = Self.text(of: suggestion, isSelected: isSelected)
    if title.attributedStringValue != text { title.attributedStringValue = text }
    icon.isSelected = isSelected
    tabLabel.textColor = isSelected ? .white : Metrics.detailColor
    arrow.isSelected = isSelected
    deleteButton.isOnSelectedRow = isSelected
    let showsDelete = self.showsDelete
    if deleteButton.isHidden == showsDelete { deleteButton.isHidden = !showsDelete }
    // The × takes the arrow's place.
    let showsArrow = suggestion.hasTabMatch && !showsDelete
    if arrow.isHidden == showsArrow { arrow.isHidden = !showsArrow }
    updateFill()
  }

  private func updateFill() {
    let color: NSColor = isSelected ? .accent(opacity: Metrics.selectedOpacity) : .clear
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

  /// The fill, in the row's own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    CATransaction.commit()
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

  /// The whole row takes the press, but for the ×, which takes its own.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard !isHidden, frame.contains(point) else { return nil }
    let local = convert(point, from: superview)
    if !deleteButton.isHidden, let hit = deleteButton.hitTest(deleteButton.superview?.convert(local, from: self) ?? local) {
      return hit
    }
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

/// A row's favicon stretched to 16 pt, on a white tile on the selected row; or
/// the symbol of its kind, grey, or white on the selected row.
private final class RowIconView: NSView {
  private let symbol = NSImageView.symbol("globe", size: 13, color: OverlayStyle.secondaryColor)
  private var image: NSImage?
  var isSelected = false {
    didSet {
      guard isSelected != oldValue else { return }
      symbol.contentTintColor = isSelected ? .white : OverlayStyle.secondaryColor
      needsDisplay = true
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    translatesAutoresizingMaskIntoConstraints = false
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
      symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override var intrinsicContentSize: NSSize {
    NSSize(width: SuggestionRowView.Metrics.tileSize, height: SuggestionRowView.Metrics.tileSize)
  }

  /// The favicon, or the symbol `name` at the body font's size, 13 pt.
  func show(_ image: NSImage?, symbol name: String) {
    self.image = image
    symbol.isHidden = image != nil
    if image == nil { symbol.image = NSImage(systemSymbolName: name, accessibilityDescription: nil) }
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let image, let context = NSGraphicsContext.current else { return }
    let metrics = SuggestionRowView.Metrics.self
    if isSelected {
      context.cgContext.addPath(CGPath.continuousRoundedRect(bounds, cornerRadius: metrics.tileCornerRadius))
      context.cgContext.setFillColor(.white)
      context.cgContext.fillPath()
    }
    context.imageInterpolation = .high
    let inset = (metrics.tileSize - metrics.iconSize) / 2
    let place = bounds.insetBy(dx: inset, dy: inset)
    // A white glyph, lost on the tile, takes the row's colour.
    let isLost = isSelected && IconColor.glyphTone(of: image) == .white
    if isLost { context.cgContext.beginTransparencyLayer(in: place, auxiliaryInfo: nil) }
    image.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    if isLost {
      context.cgContext.setBlendMode(.sourceIn)
      context.cgContext.setFillColor(OverlayStyle.accentColor.cgColor)
      context.cgContext.fill(place)
      context.cgContext.endTransparencyLayer()
    }
  }
}

/// The arrow after "Switch to Tab", on a faint tile, or on the selected row in
/// the row's colour on a white one.
private final class ArrowTileView: NSView {
  private let symbol = NSImageView.symbol("arrow.forward", size: 12, weight: .medium)
  var isSelected = false {
    didSet { if isSelected != oldValue { updateColors() } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    layer?.cornerCurve = .continuous
    layer?.cornerRadius = SuggestionRowView.Metrics.tileCornerRadius
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
      symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    setAccessibilityElement(false)
    updateColors()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override var intrinsicContentSize: NSSize {
    NSSize(width: SuggestionRowView.Metrics.tileSize, height: SuggestionRowView.Metrics.tileSize)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    symbol.contentTintColor = isSelected ? OverlayStyle.accentColor : .primary(opacity: 0.75)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer?.backgroundColor = (isSelected ? NSColor.white : .primary(opacity: 0.05)).cgColor
      CATransaction.commit()
    }
  }
}

/// The × on a suggestion that can be deleted, measured on Arc's: 24 pt, a 12
/// pt `xmark`, under the pointer a background that darkens the row by about
/// 6% in Light Mode and lightens it by about 7% in Dark Mode. It dims while
/// pressed. VoiceOver finds the row's action instead.
final class SuggestionDeleteButton: NSControl {
  static let pressedOpacity: CGFloat = 0.75
  /// The press that may click, as it begins.
  var onPress: () -> Void = {}
  var onClick: () -> Void = {}
  var isOnSelectedRow = false {
    didSet { if isOnSelectedRow != oldValue { updateLook() } }
  }

  private let chrome = CALayer()
  private let symbol = NSImageView.symbol("xmark", size: 12)
  private(set) lazy var hover = HoverTracker(self) { [weak self] _ in self?.hoverChanged() }
  private var isTracking = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { updateLook() } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    translatesAutoresizingMaskIntoConstraints = false
    wantsLayer = true
    chrome.cornerCurve = .continuous
    chrome.cornerRadius = 6
    layer?.addSublayer(chrome)
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
      symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    updateLook()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  override var intrinsicContentSize: NSSize {
    NSSize(width: SuggestionRowView.Metrics.tileSize, height: SuggestionRowView.Metrics.tileSize)
  }
  override func isAccessibilityElement() -> Bool { false }
  override var acceptsFirstResponder: Bool { false }

  private func updateLook() {
    symbol.contentTintColor = isOnSelectedRow ? .white : OverlayStyle.secondaryColor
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

  /// The hover fill, in its own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    chrome.frame = bounds
    CATransaction.commit()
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
