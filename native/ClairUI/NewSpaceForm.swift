// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The New Space form, in place of the Space header and the tab list, as in
/// Arc (spaces spec, "Creating a Space"): "Create a Space" and its line, the
/// name field with the icon button at its leading end, focused, the profile
/// pop-up, and at the bottom "Create Space", off until a name is typed, and
/// "Cancel". Esc cancels; Return creates. Its empty room moves the window, as
/// the sidebar's does.
///
/// Laid out by constraints: a column down from the top, the buttons at the
/// bottom, or under the rows when the room is too short, where the pager cuts
/// them off. In a narrow sidebar the Profile row loses its glyph, and in the
/// narrowest its pop-up goes below its label. It reads the model in
/// `layout()`.
final class NewSpaceFormView: ElementView {
  static let rowHeight: CGFloat = 36
  /// The Profile row with its pop-up below its label, which is centred this
  /// far down, and the pop-up's place there, as far in from each side.
  static let stackedRowHeight: CGFloat = 60
  private static let stackedLabelCentre: CGFloat = 16
  private static let stackedPopupTop: CGFloat = 29
  private static let stackedPopupHeight: CGFloat = 23
  /// Where the Profile row's label starts without the glyph.
  private static let bareLabelInset: CGFloat = 16
  static let buttonHeight: CGFloat = 36
  static let horizontalInset: CGFloat = 14
  /// Arc's line wraps after "life,": its text is at most 175 pt wide.
  static let lineWidth: CGFloat = 175
  /// The rows' inset around what's in them, and the gap between those.
  fileprivate static let rowInset: CGFloat = 8
  fileprivate static let rowGap: CGFloat = 6

  /// How the Profile row fits the sidebar's width.
  enum Density {
    /// Its glyph, its label and the pop-up in one line.
    case wide
    /// Without the glyph.
    case medium
    /// Without the glyph, and the pop-up below the label.
    case narrow

    init(width: CGFloat) {
      self = width > 227 ? .wide : width > 190 ? .medium : .narrow
    }
  }

  private let model: BrowserWindowModel
  private weak var actions: (any SpaceActions)?
  /// The state last shown, which a form on its way out keeps.
  private var shown = NewSpaceFormState()
  private var density = Density.wide
  /// The Profile row's constraints with the pop-up beside the label and below
  /// it, and its height.
  private var besideLabel: [NSLayoutConstraint] = []
  private var belowLabel: [NSLayoutConstraint] = []
  private lazy var profileRowHeight = profileRow.heightAnchor.constraint(equalToConstant: Self.rowHeight)

  private let illustration = NewSpaceIllustration()
  private let title = NSTextField.label(
    String(localized: "Create a Space", bundle: #bundle, comment: "Title of the form that makes a Space, in place of the sidebar."),
    font: .systemFont(ofSize: 17, weight: .semibold))
  private let line = NSTextField(
    wrappingLabelWithString: String(
      localized: "Separate your tabs for life, work, projects, and more.", bundle: #bundle,
      comment: "Line under the title of the form that makes a Space."))
  private let nameRow = FormRowView()
  private let iconButton = NewSpaceIconButton()
  private let nameField = NewSpaceNameField()
  private let profileRow = FormRowView()
  private let profileStack = NSStackView()
  private let person = SymbolElement("person.crop.circle", size: 13)
  private let profileLabel = NSTextField.label(
    String(localized: "Profile", bundle: #bundle, comment: "The form that makes a Space: the label of its profile menu."),
    font: .systemFont(ofSize: 13, weight: .medium))
  private let popupBox = PopupCapsuleView()
  private var popup: ProfilePopupButton { popupBox.popup }
  private let info = SymbolElement("info.circle", size: 13)
  private let create = FormButton(
    String(localized: "Create Space", bundle: #bundle, comment: "Button of the form that makes a Space. Makes it."),
    font: .systemFont(ofSize: 14, weight: .semibold), identifier: "clair.createSpace")
  private let cancel = FormButton(
    String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
    font: .systemFont(ofSize: 14), identifier: "clair.cancelNewSpace")

  init(model: BrowserWindowModel, actions: (any SpaceActions)?) {
    self.model = model
    self.actions = actions
    super.init(.group, identifier: "clair.newSpaceForm")
    let infoHelp = String(
      localized: "Profiles keep a Space's history, logins, cookies, and extensions apart from other Profiles'.",
      bundle: #bundle, comment: "Tooltip of the info button beside the profile menu in the form that makes a Space.")
    info.toolTip = infoHelp
    info.setAccessibilityHelp(infoHelp)
    info.setAccessibilityLabel(
      String(
        localized: "About Profiles", bundle: #bundle,
        comment: "What VoiceOver reads for the info button beside the profile menu in the form that makes a Space."))
    create.onClick = { [weak self] in self?.createSpace() }
    cancel.onClick = { [weak actions] in actions?.cancelNewSpace() }
    cancel.textColor = .secondaryLabelColor
    create.textColor = .white
    // Off, a translucent grey, the same in Light and Dark Mode.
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
    line.font = .systemFont(ofSize: 13)
    line.textColor = .primary(opacity: 0.85)
    line.alignment = .center
    line.isSelectable = false
    line.translatesAutoresizingMaskIntoConstraints = false
    title.alignment = .center
    makeNameRow()
    makeProfileRow()
    for view in [illustration, title, line, nameRow, profileRow, create, cancel] as [NSView] {
      addSubview(constrained: view)
    }
    let inset = Self.horizontalInset
    // At the bottom, or under the rows when the room is too short.
    let atBottom = cancel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
    atBottom.priority = .init(999)
    NSLayoutConstraint.activate([
      illustration.topAnchor.constraint(equalTo: topAnchor, constant: 40),
      illustration.centerXAnchor.constraint(equalTo: centerXAnchor),
      title.topAnchor.constraint(equalTo: illustration.bottomAnchor, constant: 14),
      title.centerXAnchor.constraint(equalTo: centerXAnchor),
      title.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * inset),
      line.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
      line.centerXAnchor.constraint(equalTo: centerXAnchor),
      line.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -2 * inset),
      nameRow.topAnchor.constraint(equalTo: line.bottomAnchor, constant: 36),
      profileRow.topAnchor.constraint(equalTo: nameRow.bottomAnchor, constant: 8),
      create.topAnchor.constraint(greaterThanOrEqualTo: profileRow.bottomAnchor, constant: 16),
      cancel.topAnchor.constraint(equalTo: create.bottomAnchor, constant: 4), atBottom,
    ])
    for view in [nameRow, profileRow, create, cancel] as [NSView] {
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
        view.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
        view === profileRow
          ? profileRowHeight
          : view.heightAnchor.constraint(equalToConstant: view === nameRow ? Self.rowHeight : Self.buttonHeight),
      ])
    }
  }

  /// The icon button at the field's leading end, and the field.
  private func makeNameRow() {
    nameField.setContentHuggingPriority(.init(1), for: .horizontal)
    nameField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    for view in [iconButton, nameField] as [NSView] { nameRow.addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      iconButton.leadingAnchor.constraint(equalTo: nameRow.leadingAnchor, constant: Self.rowInset),
      iconButton.centerYAnchor.constraint(equalTo: nameRow.centerYAnchor),
      nameField.leadingAnchor.constraint(equalTo: iconButton.trailingAnchor, constant: Self.rowGap),
      nameField.trailingAnchor.constraint(equalTo: nameRow.trailingAnchor, constant: -Self.rowInset),
      nameField.centerYAnchor.constraint(equalTo: nameRow.centerYAnchor),
    ])
  }

  /// The glyph and "Profile", the pop-up in its capsule after the label or
  /// below it, and the info glyph at the end of the label's line. A long profile name truncates
  /// first, then the label, before anything widens the sidebar.
  private func makeProfileRow() {
    profileStack.orientation = .horizontal
    profileStack.alignment = .centerY
    profileStack.spacing = Self.rowGap
    profileStack.edgeInsets = NSEdgeInsets(top: 0, left: Self.rowInset, bottom: 0, right: 0)
    profileStack.detachesHiddenViews = true
    profileLabel.setContentCompressionResistancePriority(.sidebarWidth - 50, for: .horizontal)
    popupBox.setContentCompressionResistancePriority(.sidebarWidth - 200, for: .horizontal)
    profileStack.addArrangedSubview(person)
    profileStack.addArrangedSubview(profileLabel)
    // In the order VoiceOver reads them.
    for view in [profileStack, popupBox, info] as [NSView] { profileRow.addSubview(constrained: view) }
    let lineHeight = Self.rowHeight
    // As wide as its name, up to the gap's room and at least 4 pt before the
    // info glyph.
    popupBox.popup.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    besideLabel = [
      profileStack.centerYAnchor.constraint(equalTo: profileRow.centerYAnchor),
      popupBox.leadingAnchor.constraint(equalTo: profileLabel.trailingAnchor, constant: Self.rowGap),
      popupBox.trailingAnchor.constraint(lessThanOrEqualTo: info.leadingAnchor, constant: -Self.rowGap - 4),
      popupBox.centerYAnchor.constraint(equalTo: profileRow.centerYAnchor),
    ]
    belowLabel = [
      profileStack.centerYAnchor.constraint(equalTo: profileRow.topAnchor, constant: Self.stackedLabelCentre),
      popupBox.leadingAnchor.constraint(equalTo: profileRow.leadingAnchor, constant: Self.rowInset),
      popupBox.trailingAnchor.constraint(equalTo: profileRow.trailingAnchor, constant: -Self.rowInset),
      popupBox.topAnchor.constraint(equalTo: profileRow.topAnchor, constant: Self.stackedPopupTop),
      popupBox.heightAnchor.constraint(equalToConstant: Self.stackedPopupHeight),
    ]
    NSLayoutConstraint.activate([
      profileStack.leadingAnchor.constraint(equalTo: profileRow.leadingAnchor),
      profileStack.trailingAnchor.constraint(lessThanOrEqualTo: info.leadingAnchor, constant: -Self.rowGap),
      info.trailingAnchor.constraint(equalTo: profileRow.trailingAnchor, constant: -Self.rowInset),
      info.centerYAnchor.constraint(equalTo: profileStack.centerYAnchor),
      person.widthAnchor.constraint(equalToConstant: 24),
      person.heightAnchor.constraint(equalToConstant: lineHeight),
      info.widthAnchor.constraint(equalToConstant: info.glyphWidth),
      info.heightAnchor.constraint(equalToConstant: lineHeight),
    ] + besideLabel)
  }

  /// Lays the Profile row out for the sidebar's width.
  private func show(_ density: Density) {
    guard density != self.density else { return }
    self.density = density
    person.isHidden = density != .wide
    profileStack.edgeInsets.left = density == .wide ? Self.rowInset : Self.bareLabelInset
    let isStacked = density == .narrow
    NSLayoutConstraint.deactivate(isStacked ? besideLabel : belowLabel)
    NSLayoutConstraint.activate(isStacked ? belowLabel : besideLabel)
    profileRowHeight.constant = isStacked ? Self.stackedRowHeight : Self.rowHeight
  }

  // MARK: The model

  /// What the form shows, from the model; the line wraps in the room it has.
  override func layout() {
    if let form = model.newSpaceForm { shown = form }
    let form = shown
    if bounds.width > 0 { show(Density(width: bounds.width)) }
    if nameField.stringValue != form.name { nameField.stringValue = form.name }
    iconButton.icon = form.icon
    create.isEnabled = form.canCreate
    popup.show(model.spaces.profiles, selection: form.profileID)
    let lineWidth = max(0, min(Self.lineWidth, bounds.width - 2 * Self.horizontalInset))
    if line.preferredMaxLayoutWidth != lineWidth { line.preferredMaxLayoutWidth = lineWidth }
    super.layout()
  }

  private func createSpace() {
    guard let form = model.newSpaceForm, form.canCreate else { return }
    actions?.createSpace(named: SpacesLogic.cleanName(form.name), icon: form.icon, profile: form.profileID)
  }

  /// Esc, wherever in the form the keyboard is.
  override func cancelOperation(_ sender: Any?) {
    actions?.cancelNewSpace()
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

  /// The title and the line are text, not controls: a press on them is the
  /// form's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === title || hit === line ? self : hit
  }

  override func mouseDown(with event: NSEvent) {
    if isEmpty(at: event) { window?.performDrag(with: event) }
  }

  // MARK: Accessibility

  override func isAccessibilityFocused() -> Bool { holdsKeyboard }

  /// Where its content is, not its room.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let content = solidFrames.reduce(NSRect.null) { $0.union($1) }
    return window.convertToScreen(convert(content, to: nil))
  }
}

/// A symbol's description with a capital, for VoiceOver: "Add" for "add".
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
    addSubview(constrained: fill)
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Between its controls is the row's own room, which takes the press.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit is NSStackView ? self : hit
  }
}

/// The profile pop-up in its capsule, 8 pt of room each side of the pop-up's
/// text and 2 pt above and below it.
private final class PopupCapsuleView: NSView {
  let popup = ProfilePopupButton()
  private let capsule = PillView()

  init() {
    super.init(frame: .zero)
    capsule.fill = .primary(opacity: 0.07)
    // A long name truncates, and the pop-up gives its room back first.
    popup.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    for view in [capsule, popup] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      popup.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      popup.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      popup.topAnchor.constraint(equalTo: topAnchor, constant: 2),
      popup.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
      capsule.leadingAnchor.constraint(equalTo: leadingAnchor), capsule.trailingAnchor.constraint(equalTo: trailingAnchor),
      capsule.topAnchor.constraint(equalTo: topAnchor), capsule.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Its own height's capsule, drawn in its own bounds.
  override func layout() {
    super.layout()
    capsule.cornerRadius = bounds.height / 2
  }
}

/// A symbol in the secondary grey, centred in its frame, read as an image
/// named by the system's description of the symbol, with a capital.
private final class SymbolElement: ElementView {
  private let symbol: NSImageView
  private let size: CGFloat

  init(_ name: String, size: CGFloat) {
    self.size = size
    symbol = NSImageView.symbol(name, size: size)
    super.init(.image, identifier: name)
    setAccessibilityLabel(
      NSImage(systemSymbolName: name, accessibilityDescription: nil)?.accessibilityDescription.map(capitalisingFirst))
    addSubview(constrained: symbol)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor), symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  /// The symbol's width as it's laid out: its alignment rectangle's.
  var glyphWidth: CGFloat { symbol.image?.alignmentRect.width ?? 0 }

  /// The symbol is a drawing, not a control of its own.
  override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

  /// A square of the symbol's point size in the middle.
  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    let rect = NSRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size)
    return window.convertToScreen(convert(rect, to: nil))
  }
}

/// The button at the name field's leading end, which picks the Space's emoji:
/// a "+" in a dashed square, which fills under the pointer, or the icon.
private final class NewSpaceIconButton: ElementView {
  static let size: CGFloat = 24
  private static let squareSize: CGFloat = 18

  var icon: String? {
    didSet { if icon != oldValue { updateLook() } }
  }
  var onChange: (String?) -> Void = { _ in }
  var onEnd: () -> Void = {}

  private let square = DashedSquareView(cornerRadius: 4, dash: 2, gap: 2)
  private let plus = NSImageView.symbol("plus", size: 8, weight: .semibold)
  private let picker = IconPickerView()
  private var isEditing = false
  private var isTracking = false
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in
    self?.square.fill = $0 ? SidebarFill.iconSquareHoverColor : nil
  }

  init() {
    super.init(.button, identifier: "clair.newSpaceIcon")
    wantsLayer = true
    setAccessibilityLabel(
      NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?.accessibilityDescription.map(capitalisingFirst))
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
    for view in [square, plus, picker] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      square.centerXAnchor.constraint(equalTo: centerXAnchor), square.centerYAnchor.constraint(equalTo: centerYAnchor),
      square.widthAnchor.constraint(equalToConstant: Self.squareSize),
      square.heightAnchor.constraint(equalToConstant: Self.squareSize),
      plus.centerXAnchor.constraint(equalTo: centerXAnchor), plus.centerYAnchor.constraint(equalTo: centerYAnchor),
      picker.leadingAnchor.constraint(equalTo: leadingAnchor), picker.trailingAnchor.constraint(equalTo: trailingAnchor),
      picker.topAnchor.constraint(equalTo: topAnchor), picker.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    updateLook()
  }

  override var intrinsicContentSize: NSSize { NSSize(width: Self.size, height: Self.size) }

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

  // MARK: The mouse

  /// Its glyphs take no press of their own.
  override func hitTest(_ point: NSPoint) -> NSView? {
    frame.contains(point) ? self : nil
  }

  // A button: drawn at three quarters while pressed, it acts on the click
  // that brings the window forward too, as the sidebar's other buttons do.
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
    alphaValue = IconButton.pressedOpacity
  }

  override func mouseDragged(with event: NSEvent) {
    alphaValue = isTracking && contains(event) ? IconButton.pressedOpacity : 1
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

/// A dashed square where an icon goes, with continuous corners, its dashes
/// starting where `ContinuousRoundedRect`'s path starts.
final class DashedSquareView: NSView {
  private let path: (CGRect) -> CGPath
  private let dash: [CGFloat]
  /// What fills the square, if anything.
  var fill: NSColor? {
    didSet { if fill != oldValue { needsDisplay = true } }
  }

  init(cornerRadius: CGFloat, dash: CGFloat, gap: CGFloat) {
    // Inset by half the line, as `strokeBorder` insets it, corners included.
    path = { CGPath.continuousRoundedRect($0, cornerRadius: cornerRadius - 0.5) }
    self.dash = [dash, gap]
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let path = path(bounds.insetBy(dx: 0.5, dy: 0.5))
    if let fill {
      context.addPath(path)
      context.setFillColor(fill.cgColor)
      context.fillPath()
    }
    context.addPath(path)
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
/// width, on a fill or not. The whole of it is drawn at three quarters while
/// pressed; while off, its fill turns grey and its text is drawn at half,
/// each on its own. The label is centred, and cut short in a form too narrow
/// for it.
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
  private let label: NSTextField
  private var isTracking = false
  private var isPressed = false {
    didSet { if isPressed != oldValue { updateLook() } }
  }

  init(_ title: String, font: NSFont, identifier: String) {
    label = NSTextField.label(title, font: font, isElement: false)
    super.init(.button, identifier: identifier)
    setAccessibilityLabel(title)
    onAccessibilityPress = { [weak self] in
      guard let self, self.isEnabled else { return }
      self.onClick()
    }
    content.wantsLayer = true
    background.cornerRadius = 10
    addSubview(constrained: content)
    for view in [background, label] as [NSView] { content.addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: leadingAnchor), content.trailingAnchor.constraint(equalTo: trailingAnchor),
      content.topAnchor.constraint(equalTo: topAnchor), content.bottomAnchor.constraint(equalTo: bottomAnchor),
      background.leadingAnchor.constraint(equalTo: leadingAnchor),
      background.trailingAnchor.constraint(equalTo: trailingAnchor),
      background.topAnchor.constraint(equalTo: topAnchor), background.bottomAnchor.constraint(equalTo: bottomAnchor),
      label.centerXAnchor.constraint(equalTo: centerXAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor),
      label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor),
    ])
  }

  private func updateLook() {
    background.fill = fill.map { isEnabled ? $0.enabled : $0.disabled }
    label.textColor = isEnabled ? textColor : faded(textColor)
    content.alphaValue = isPressed ? IconButton.pressedOpacity : 1
    setAccessibilityEnabled(isEnabled)
  }

  /// `color` at half its opacity, in whichever appearance it's drawn in.
  private func faded(_ color: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
      var resolved = color
      appearance.performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) ?? color }
      return resolved.withAlphaComponent(resolved.alphaComponent * IconButton.disabledOpacity)
    }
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
  override var intrinsicContentSize: NSSize { Self.size }

  /// The cards' layers, in its own bounds.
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

  /// A card's emoji at 16 pt, in a bitmap the card's size, centred on the
  /// line of the system font, which is shorter than the emoji font's, and
  /// half a point higher.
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

  /// How much higher than its line's box the emoji is drawn.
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
