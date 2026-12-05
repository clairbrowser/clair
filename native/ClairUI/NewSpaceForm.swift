// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// The New Space form, in place of the Space header and the tab list, as in
/// Arc (spaces spec, "Creating a Space"; migrate-sidebar-to-appkit D18):
/// "Create a Space" and its line, the name field with the icon button at its
/// leading end, focused, the profile pop-up, and at the bottom "Create
/// Space", off until a name is typed, and "Cancel". Esc cancels; Return
/// creates. Its empty room moves the window, as the sidebar's does.
final class NewSpaceFormView: ElementView {
  static let rowHeight: CGFloat = 36
  static let buttonHeight: CGFloat = 36
  static let horizontalInset: CGFloat = 14
  /// The rows' inset around what's in them, and the gap between those.
  private static let rowInset: CGFloat = 8
  private static let rowGap: CGFloat = 6

  private let model: BrowserWindowModel
  private weak var actions: (any SpaceActions)?

  private let illustration = NewSpaceIllustration()
  private let title = TextLabel(
    String(localized: "Create a Space", bundle: #bundle, comment: "Title of the form that makes a Space, in place of the sidebar."),
    font: .systemFont(ofSize: 17, weight: .semibold), color: .labelColor)
  private let line = CentredText(
    String(
      localized: "Separate your tabs for life, work, projects, and more.", bundle: #bundle,
      comment: "Line under the title of the form that makes a Space."),
    font: .systemFont(ofSize: 13), color: .primary(opacity: 0.85),
    // Arc's line wraps after "life,".
    maxWidth: 175)
  private let nameRow = FormRowView()
  private let iconButton = NewSpaceIconButton()
  private let nameField = NewSpaceNameField()
  private let profileRow = FormRowView()
  private let person = SymbolElement("person.crop.circle", size: 13)
  private let profileLabel = TextLabel(
    String(localized: "Profile", bundle: #bundle, comment: "The form that makes a Space: the label of its profile menu."),
    font: .systemFont(ofSize: 13, weight: .medium), color: .labelColor)
  private let popupCapsule = PillView()
  private let popup = ProfilePopupButton()
  private let info = SymbolElement("info.circle", size: 13)
  private let create = FormButton(
    String(localized: "Create Space", bundle: #bundle, comment: "Button of the form that makes a Space. Makes it."),
    font: .systemFont(ofSize: 14, weight: .semibold), identifier: "clair.createSpace")
  private let cancel = FormButton(
    String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
    font: .systemFont(ofSize: 14), identifier: "clair.cancelNewSpace")
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  init(model: BrowserWindowModel, actions: (any SpaceActions)?) {
    self.model = model
    self.actions = actions
    super.init(.group, identifier: "clair.newSpaceForm")
    profileLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    let infoHelp = String(
      localized: "Profiles keep a Space's history, logins, cookies and extensions apart from other Profiles'.",
      bundle: #bundle, comment: "Tooltip of the info button beside the profile menu in the form that makes a Space.")
    info.toolTip = infoHelp
    info.setAccessibilityHelp(infoHelp)
    info.setAccessibilityLabel(
      String(
        localized: "About Profiles", bundle: #bundle,
        comment: "What VoiceOver reads for the info button beside the profile menu in the form that makes a Space."))
    popupCapsule.fill = .primary(opacity: 0.07)
    create.onClick = { [weak self] in self?.createSpace() }
    cancel.onClick = { [weak actions] in actions?.cancelNewSpace() }
    cancel.textColor = .secondaryLabelColor
    create.textColor = .white
    // Off, SwiftUI draws the accent colour grey, as measured, in Light and
    // Dark Mode.
    create.fill = (.controlAccentColor, NSColor(white: 0.49, alpha: 0.157))
    nameField.onChange = { [weak model] name in model?.newSpaceForm?.name = name }
    nameField.onSubmit = { [weak self] in self?.createSpace() }
    nameField.onCancel = { [weak actions] in actions?.cancelNewSpace() }
    iconButton.onChange = { [weak model] icon in model?.newSpaceForm?.icon = icon }
    iconButton.onEnd = { [weak self] in
      guard let self else { return }
      self.window?.makeFirstResponder(self.nameField)
    }
    popup.onSelect = { [weak model] profileID in model?.newSpaceForm?.profileID = profileID }
    popup.onNewProfile = { [weak actions] in actions?.newProfileForNewSpace() }
    nameRow.addSubview(iconButton)
    nameRow.addSubview(nameField)
    for view in [person, profileLabel, popupCapsule, popup, info] { profileRow.addSubview(view) }
    for view in [illustration, title, line, nameRow, profileRow, create, cancel] { addSubview(view) }
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  private var form: NewSpaceFormState { model.newSpaceForm ?? NewSpaceFormState() }

  private func update() {
    let form = form
    if nameField.stringValue != form.name { nameField.stringValue = form.name }
    iconButton.icon = form.icon
    create.isEnabled = form.canCreate
    popup.show(model.spaces.profiles, selection: form.profileID)
    needsLayout = true
  }

  private func createSpace() {
    let form = form
    guard form.canCreate else { return }
    actions?.createSpace(named: SpacesLogic.cleanName(form.name), icon: form.icon, profile: form.profileID)
  }

  /// Esc, wherever in the form the keyboard is.
  override func cancelOperation(_ sender: Any?) {
    actions?.cancelNewSpace()
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let inset = Self.horizontalInset
    let width = max(0, bounds.width - 2 * inset)
    let midX = bounds.midX
    let cards = NewSpaceIllustration.size
    illustration.frame = NSRect(x: pixel(midX - cards.width / 2), y: 40, width: cards.width, height: cards.height)
    let titleSize = title.intrinsicContentSize
    title.frame = NSRect(
      x: pixel(midX - titleSize.width / 2), y: illustration.frame.maxY + 14, width: min(titleSize.width, width),
      height: titleSize.height)
    let lineSize = line.fittingSize(in: width)
    line.frame = NSRect(
      x: pixel(midX - lineSize.width / 2), y: title.frame.maxY + 12, width: lineSize.width, height: lineSize.height)
    nameRow.frame = NSRect(x: inset, y: line.frame.maxY + 36, width: width, height: Self.rowHeight)
    profileRow.frame = NSRect(x: inset, y: nameRow.frame.maxY + 8, width: width, height: Self.rowHeight)
    layoutNameRow()
    layoutProfileRow()
    let cancelY = max(bounds.height - 8 - Self.buttonHeight, profileRow.frame.maxY + 16 + Self.buttonHeight + 4)
    cancel.frame = NSRect(x: inset, y: cancelY, width: width, height: Self.buttonHeight)
    create.frame = NSRect(x: inset, y: cancelY - 4 - Self.buttonHeight, width: width, height: Self.buttonHeight)
  }

  private func layoutNameRow() {
    let height = nameRow.bounds.height
    let size = NewSpaceIconButton.size
    iconButton.frame = NSRect(x: Self.rowInset, y: (height - size) / 2, width: size, height: size)
    let x = iconButton.frame.maxX + Self.rowGap
    let fieldHeight = nameField.intrinsicContentSize.height
    let alignment = nameField.alignmentRect(forFrame: NSRect(x: 0, y: 0, width: 100, height: fieldHeight))
    nameField.frame = nameField.frame(
      forAlignmentRect: NSRect(
        x: x, y: pixel((height - alignment.height) / 2), width: max(0, nameRow.bounds.width - Self.rowInset - x),
        height: alignment.height))
  }

  /// The glyph, "Profile", the pop-up in its capsule, and the info glyph at
  /// the end; a long profile name truncates, not the label.
  private func layoutProfileRow() {
    let height = profileRow.bounds.height
    let gap = Self.rowGap
    let capsulePadding: CGFloat = 8
    person.frame = NSRect(x: Self.rowInset, y: 0, width: 24, height: height)
    let labelSize = profileLabel.intrinsicContentSize
    profileLabel.frame = NSRect(
      x: person.frame.maxX + gap, y: pixel((height - labelSize.height) / 2), width: labelSize.width,
      height: labelSize.height)
    let infoWidth = info.glyphWidth
    info.frame = NSRect(x: profileRow.bounds.width - Self.rowInset - infoWidth, y: 0, width: infoWidth, height: height)
    // The spacer between the capsule and the info glyph keeps at least 4 pt,
    // with the row's gap on each side of it.
    let room = info.frame.minX - (gap + 4 + gap) - (profileLabel.frame.maxX + gap) - 2 * capsulePadding
    let popupSize = popup.intrinsicContentSize
    let popupWidth = max(0, min(popupSize.width, room))
    popup.frame = popup.frame(
      forAlignmentRect: NSRect(
        x: profileLabel.frame.maxX + gap + capsulePadding, y: pixel((height - popupSize.height) / 2),
        width: popupWidth, height: popupSize.height))
    let aligned = popup.alignmentRect(forFrame: popup.frame)
    popupCapsule.frame = aligned.insetBy(dx: -capsulePadding, dy: -2)
    popupCapsule.cornerRadius = popupCapsule.frame.height / 2
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  // MARK: The mouse

  /// What takes the mouse itself; the rest of the form moves the window.
  private var solidFrames: [NSRect] {
    [illustration.frame, title.frame, line.frame, nameRow.frame, profileRow.frame, create.frame, cancel.frame]
  }

  private func isEmpty(at event: NSEvent) -> Bool {
    let point = convert(event.locationInWindow, from: nil)
    return !solidFrames.contains { $0.contains(point) }
  }

  override var mouseDownCanMoveWindow: Bool { false }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    event.map(isEmpty) ?? false
  }

  override func mouseDown(with event: NSEvent) {
    if isEmpty(at: event) { window?.performDrag(with: event) }
  }

  // MARK: Accessibility

  override func isAccessibilityFocused() -> Bool { holdsKeyboard }

  /// Where its content is, as SwiftUI reports a stack.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let content = solidFrames.reduce(NSRect.null) { $0.union($1) }
    return window.convertToScreen(convert(content, to: nil))
  }
}

/// A symbol's description as SwiftUI reads it out: "Add" for "add".
private func capitalisingFirst(_ text: String) -> String {
  text.prefix(1).localizedUppercase + text.dropFirst()
}

extension NSView {
  /// Whether the keyboard is in the view, in a field's editor or elsewhere.
  var holdsKeyboard: Bool {
    guard let responder = window?.firstResponder else { return false }
    let view = ((responder as? NSText)?.delegate as? NSView) ?? (responder as? NSView)
    return view?.isDescendant(of: self) ?? false
  }
}

/// A rounded row of the form, nearly white in Light Mode, as Arc's.
private final class FormRowView: NSView {
  private let fill = PillView()

  init() {
    super.init(frame: .zero)
    fill.cornerRadius = 10
    fill.fill = NSColor(name: nil) { $0.isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 1, alpha: 0.75) }
    fill.shadow(color: NSColor(name: nil) { $0.isDark ? .clear : NSColor(white: 0, alpha: 0.05) }, radius: 0.5, y: 0.5)
    addSubview(fill)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func layout() {
    super.layout()
    fill.frame = bounds
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}

/// A symbol in the secondary grey, centred in its frame, read as an image
/// named as SwiftUI names it.
private final class SymbolElement: ElementView {
  private let symbol = SymbolView()
  private let size: CGFloat

  init(_ name: String, size: CGFloat) {
    self.size = size
    super.init(.image, identifier: name)
    symbol.show(name, size: size)
    setAccessibilityLabel(symbol.image?.accessibilityDescription.map(capitalisingFirst))
    addSubview(symbol)
  }

  /// The symbol's width, as SwiftUI lays it out.
  var glyphWidth: CGFloat { symbol.image?.alignmentRect.width ?? 0 }

  override func layout() {
    super.layout()
    symbol.place(in: bounds)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// A square of the symbol's point size in the middle, as SwiftUI gives
  /// an image.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let rect = NSRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size)
    return window.convertToScreen(convert(rect, to: nil))
  }
}

/// The button at the name field's leading end, which picks the Space's emoji:
/// Arc's "+" in a dashed square, or the icon.
private final class NewSpaceIconButton: ElementView {
  static let size: CGFloat = 24
  private static let squareSize: CGFloat = 18

  var icon: String? {
    didSet { if icon != oldValue { updateLook() } }
  }
  var onChange: (String?) -> Void = { _ in }
  var onEnd: () -> Void = {}

  private let square = DashedSquareView(cornerRadius: 4, dash: 2, gap: 2)
  private let plus = SymbolView()
  private let picker = IconPickerView()
  private var isEditing = false
  private var isTracking = false

  init() {
    super.init(.button, identifier: "clair.newSpaceIcon")
    wantsLayer = true
    plus.show("plus", size: 8, weight: .semibold)
    setAccessibilityLabel(plus.image?.accessibilityDescription.map(capitalisingFirst))
    let help = String(
      localized: "Choose an Icon", bundle: #bundle, comment: "Tooltip of the button that picks a Space's emoji icon.")
    toolTip = help
    setAccessibilityHelp(help)
    picker.size = 15
    picker.onChange = { [weak self] icon in self?.onChange(icon) }
    picker.onEnd = { [weak self] in
      self?.isEditing = false
      self?.updateLook()
      self?.onEnd()
    }
    onAccessibilityPress = { [weak self] in self?.beginEditing() }
    for view in [square, plus, picker] { addSubview(view) }
    updateLook()
  }

  private func beginEditing() {
    isEditing = true
    updateLook()
    picker.beginPicking()
  }

  private func updateLook() {
    let showsIcon = isEditing || icon != nil
    picker.isHidden = !showsIcon
    picker.icon = icon
    square.isHidden = showsIcon
    plus.isHidden = showsIcon
  }

  override func layout() {
    super.layout()
    let inner = bounds.insetBy(dx: (bounds.width - Self.squareSize) / 2, dy: (bounds.height - Self.squareSize) / 2)
    square.frame = inner
    plus.place(in: inner)
    picker.frame = bounds
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// The dashed square, or the icon.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(square.isHidden ? bounds : square.frame, to: nil))
  }

  override func accessibilityChildren() -> [Any]? { [] }

  // Full keyboard access reaches it, and Space picks.
  override var acceptsFirstResponder: Bool {
    NSApp.isFullKeyboardAccessEnabled && NSApp.currentEvent?.type != .leftMouseDown
  }
  override var canBecomeKeyView: Bool { NSApp.isFullKeyboardAccessEnabled }
  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() { bounds.fill() }

  /// Space picks; other keys go through the key bindings, so Esc reaches
  /// the form as a cancel.
  override func keyDown(with event: NSEvent) {
    if event.charactersIgnoringModifiers == " " { beginEditing() } else { interpretKeyEvents([event]) }
  }

  // A SwiftUI button: drawn at three quarters while pressed, it acts on the
  // click that brings the window forward too.
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
    alphaValue = IconButtonView.pressedOpacity
  }

  override func mouseDragged(with event: NSEvent) {
    alphaValue = isTracking && contains(event) ? IconButtonView.pressedOpacity : 1
  }

  override func mouseUp(with event: NSEvent) {
    alphaValue = 1
    guard isTracking else { return }
    isTracking = false
    if contains(event) { beginEditing() }
  }

  private func contains(_ event: NSEvent) -> Bool {
    bounds.contains(convert(event.locationInWindow, from: nil))
  }
}

/// A dashed square where an icon goes, with SwiftUI's continuous corners,
/// its dashes starting where SwiftUI's do.
final class DashedSquareView: NSView {
  private let path: (CGRect) -> CGPath
  private let dash: [CGFloat]

  init(cornerRadius: CGFloat, dash: CGFloat, gap: CGFloat) {
    // Inset by half the line, as `strokeBorder` insets it, corners included.
    path = { RoundedRectangle(cornerRadius: cornerRadius - 0.5, style: .continuous).path(in: $0).cgPath }
    self.dash = [dash, gap]
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.addPath(path(bounds.insetBy(dx: 0.5, dy: 0.5)))
    context.setLineWidth(1)
    context.setLineDash(phase: 0, lengths: dash)
    context.setStrokeColor(NSColor.secondaryLabelColor.cgColor)
    context.strokePath()
  }
}

/// The form's name field: plain, 14 pt. It takes the keyboard once it's in the
/// window.
private final class NewSpaceNameField: FocusingField, NSTextFieldDelegate {
  var onChange: (String) -> Void = { _ in }
  var onSubmit: () -> Void = {}
  var onCancel: () -> Void = {}

  init() {
    super.init(frame: .zero)
    isBordered = false
    drawsBackground = false
    focusRingType = .none
    font = .systemFont(ofSize: 14)
    placeholderString = String(
      localized: "Space name…", bundle: #bundle, comment: "Placeholder of the name field in the form that makes a Space.")
    lineBreakMode = .byClipping
    cell?.usesSingleLineMode = true
    cell?.isScrollable = true
    delegate = self
    setAccessibilityIdentifier("clair.newSpaceName")
    onWindow = { [weak self] in
      guard let self else { return }
      self.window?.makeFirstResponder(self)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  func controlTextDidChange(_ notification: Notification) {
    onChange(stringValue)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)):
      onChange(textView.string)
      onSubmit()
      return true
    case #selector(NSResponder.cancelOperation(_:)):
      onCancel()
      return true
    default:
      return false
    }
  }
}

/// One of the form's two buttons at its bottom: a label across the form's
/// width, on a fill or not. As a SwiftUI button, the whole of it is drawn at
/// three quarters while pressed; while off, its fill turns grey and its text
/// is drawn at half, each on its own.
private final class FormButton: ElementView {
  var onClick: () -> Void = {}
  var isEnabled = true {
    didSet { if isEnabled != oldValue { updateLook() } }
  }
  var textColor: NSColor = .labelColor {
    didSet { updateLook() }
  }
  /// The fill behind the label, or none.
  var fill: (enabled: NSColor, disabled: NSColor)? {
    didSet { updateLook() }
  }

  private let background = PillView()
  private let content = NSView()
  private let label: TextLabel
  private var isTracking = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { updateLook() } }
  }

  init(_ title: String, font: NSFont, identifier: String) {
    label = TextLabel(title, font: font, color: .labelColor)
    super.init(.button, identifier: identifier)
    setAccessibilityLabel(title)
    onAccessibilityPress = { [weak self] in
      guard let self, self.isEnabled else { return }
      self.onClick()
    }
    content.wantsLayer = true
    background.cornerRadius = 10
    content.addSubview(background)
    content.addSubview(label)
    addSubview(content)
  }

  private func updateLook() {
    background.fill = fill.map { isEnabled ? $0.enabled : $0.disabled }
    label.textColor = isEnabled ? textColor : faded(textColor)
    content.alphaValue = isPressed ? IconButtonView.pressedOpacity : 1
    setAccessibilityEnabled(isEnabled)
  }

  /// `color` at half its opacity, in whichever appearance it's drawn in.
  private func faded(_ color: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
      var resolved = color
      appearance.performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) ?? color }
      return resolved.withAlphaComponent(resolved.alphaComponent * IconButtonView.disabledOpacity)
    }
  }

  override func layout() {
    super.layout()
    content.frame = bounds
    background.frame = bounds
    let size = label.intrinsicContentSize
    label.frame = NSRect(
      x: pixel(bounds.midX - size.width / 2), y: pixel(bounds.midY - size.height / 2), width: min(size.width, bounds.width),
      height: size.height)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    isEnabled ? super.hitTest(point).map { _ in self } : nil
  }

  override var mouseDownCanMoveWindow: Bool { false }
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
}

/// Text on more than one line, centred, as wide as its widest line. Given
/// too little height, it keeps the lines that fit and ends the last with
/// "…", as SwiftUI cuts a `Text`.
final class CentredText: ElementView {
  private let text: NSAttributedString
  private let font: NSFont
  private let maxWidth: CGFloat
  /// The width it was last measured in, which it wraps in.
  private var room: CGFloat
  /// The lines it shows when they don't all fit, laid out. The storage owns
  /// its layout manager, not the other way round, so it's kept too.
  private var cut: (storage: NSTextStorage, layout: NSLayoutManager, container: NSTextContainer)?

  init(_ string: String, font: NSFont, color: NSColor, maxWidth: CGFloat) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    text = NSAttributedString(
      string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
    self.font = font
    self.maxWidth = maxWidth
    room = maxWidth
    super.init(.staticText, identifier: "")
    setAccessibilityValue(string)
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Its size in `width` at most, and `height` at most, in whole pixels.
  func fittingSize(in width: CGFloat, height: CGFloat = .greatestFiniteMagnitude) -> NSSize {
    room = min(width, maxWidth)
    needsDisplay = true
    var size = text.boundingRect(
      with: NSSize(width: room, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]
    ).size
    cut = nil
    if size.height > height + 0.5 {
      let storage = NSTextStorage(attributedString: text)
      let layout = NSLayoutManager()
      storage.addLayoutManager(layout)
      let container = NSTextContainer(size: NSSize(width: room, height: .greatestFiniteMagnitude))
      container.lineFragmentPadding = 0
      container.lineBreakMode = .byTruncatingTail
      container.maximumNumberOfLines = max(1, Int(height / layout.defaultLineHeight(for: font)))
      layout.addTextContainer(container)
      layout.ensureLayout(for: container)
      size = layout.usedRect(for: container).size
      cut = (storage, layout, container)
    }
    let scale = window?.backingScaleFactor ?? 2
    return NSSize(width: (size.width * scale).rounded(.up) / scale, height: (size.height * scale).rounded(.up) / scale)
  }

  override func draw(_ dirtyRect: NSRect) {
    // Laid out in the room it was measured in, so it wraps there.
    if let cut {
      cut.layout.drawGlyphs(
        forGlyphRange: cut.layout.glyphRange(for: cut.container), at: NSPoint(x: bounds.midX - room / 2, y: 0))
      return
    }
    text.draw(
      with: NSRect(x: bounds.midX - room / 2, y: 0, width: room, height: bounds.height),
      options: [.usesLineFragmentOrigin])
  }
}

/// Arc's picture above the form: three cards fanned out, with an emoji each.
final class NewSpaceIllustration: NSView {
  static let cards: [(emoji: String, angle: CGFloat, x: CGFloat)] = [("🌴", -14, -18), ("📚", 14, 18), ("💻", 0, 0)]
  private static let cardSize = CGSize(width: 28, height: 34)
  /// The cards' room, which takes the mouse: as wide as they lie, unturned.
  static let size = CGSize(width: cardSize.width + 2 * 18, height: 40)

  private var cards: [(card: CALayer, emoji: CALayer)] = []

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    for _ in Self.cards {
      let card = CALayer()
      card.cornerRadius = 5
      card.cornerCurve = .continuous
      card.shadowRadius = 2
      card.shadowOpacity = 0.15
      card.shadowColor = .black
      // Down, as the layer's geometry runs.
      card.shadowOffset = CGSize(width: 0, height: 1)
      card.allowsEdgeAntialiasing = true
      let emoji = CALayer()
      emoji.contentsGravity = .center
      card.addSublayer(emoji)
      layer?.addSublayer(card)
      cards.append((card, emoji))
    }
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func accessibilityChildren() -> [Any]? { [] }

  override func layout() {
    super.layout()
    redraw()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    redraw()
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    redraw()
  }

  private func redraw() {
    let scale = window?.backingScaleFactor ?? 2
    let isDark = effectiveAppearance.isDark
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for ((card, emoji), model) in zip(cards, Self.cards) {
      card.transform = CATransform3DIdentity
      card.bounds = CGRect(origin: .zero, size: Self.cardSize)
      card.position = CGPoint(x: bounds.midX + model.x, y: bounds.midY)
      card.backgroundColor = isDark ? NSColor(white: 0.3, alpha: 1).cgColor : NSColor.white.cgColor
      card.transform = CATransform3DMakeRotation(model.angle * .pi / 180, 0, 0, 1)
      emoji.contents = Self.image(of: model.emoji, scale: scale)
      emoji.contentsScale = scale
      emoji.frame = card.bounds
    }
    CATransaction.commit()
  }

  /// A card's emoji at 16 pt, in a bitmap the card's size, centred as SwiftUI
  /// centres it: on the line of the system font, which is shorter than the
  /// emoji font's, half a point higher, as measured.
  private static func image(of emoji: String, scale: CGFloat) -> CGImage? {
    let font = NSFont.systemFont(ofSize: 16)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    let size = cardSize
    guard
      let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.scaleBy(x: scale, y: scale)
    // Up from the bottom: the line's box, centred, and its baseline above the
    // box's bottom by the font's descent.
    let lineHeight = font.ascender - font.descender
    context.textPosition = CGPoint(
      x: (size.width - width) / 2, y: (size.height - lineHeight) / 2 - font.descender + baselineRaise)
    CTLineDraw(line, context)
    return context.makeImage()
  }

  /// How much higher than its line's box SwiftUI draws the emoji.
  private static let baselineRaise: CGFloat = 0.5
}

/// A profile pop-up, as Arc's (profiles spec, "Choosing a profile for a new
/// Space"): closed, the chosen profile's name; open, every profile with a
/// checkmark on the chosen one, a separator and "New Profile…". The name
/// truncates when the pop-up has no room for it, and its tooltip gives it
/// whole.
final class ProfilePopupButton: NSPopUpButton {
  var onSelect: (ProfileID) -> Void = { _ in }
  var onNewProfile: () -> Void = {}
  private var shown: (names: [String], selection: ProfileID?)?

  init() {
    super.init(frame: .zero, pullsDown: true)
    isBordered = false
    font = .systemFont(ofSize: 13)
    (cell as? NSPopUpButtonCell)?.lineBreakMode = .byTruncatingTail
    setAccessibilityIdentifier("clair.profilePopup")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  /// Esc goes on as a cancel, as from the form's other controls.
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 53 { interpretKeyEvents([event]) } else { super.keyDown(with: event) }
  }

  func show(_ profiles: [any ClairProfile], selection: ProfileID?) {
    let names = profiles.map(\.name)
    guard shown?.names != names || shown?.selection != selection else { return }
    shown = (names, selection)
    let selected = profiles.first { $0.profileID == selection }?.name ?? ""
    let entries: [MenuBuilder.Entry] = SpacesLogic.profileMenu(profiles, checked: selection).map { item in
      guard let item else { return .separator }
      switch item.command {
      case .profile(let profileID):
        let choose: () -> Void = { [weak self] in self?.onSelect(profileID) }
        return item.isChecked ? .checked(item.title, choose) : .action(item.title, choose)
      case .newProfile:
        return .action(item.title) { [weak self] in self?.onNewProfile() }
      }
    }
    let menu = MenuBuilder.menu(entries)
    // A pull-down's first item is its title.
    menu.insertItem(NSMenuItem(title: selected, action: nil, keyEquivalent: ""), at: 0)
    self.menu = menu
    toolTip = selected
    invalidateIntrinsicContentSize()
  }
}

/// `ProfilePopupButton` for Manage Spaces, which is SwiftUI.
struct ProfilePopup: NSViewRepresentable {
  let profiles: [any ClairProfile]
  let selection: ProfileID?
  let onSelect: (ProfileID) -> Void
  let onNewProfile: () -> Void

  func makeNSView(context: Context) -> ProfilePopupButton {
    ProfilePopupButton()
  }

  func updateNSView(_ popup: ProfilePopupButton, context: Context) {
    popup.onSelect = onSelect
    popup.onNewProfile = onNewProfile
    popup.show(profiles, selection: selection)
    popup.isEnabled = context.environment.isEnabled
  }

  /// As wide as the name, or narrower with the name truncated.
  func sizeThatFits(_ proposal: ProposedViewSize, nsView popup: ProfilePopupButton, context: Context) -> CGSize? {
    let size = popup.intrinsicContentSize
    return CGSize(width: min(size.width, proposal.width ?? size.width), height: size.height)
  }
}
