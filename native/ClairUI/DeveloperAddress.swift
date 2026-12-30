// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The URL being edited in a developer bar (`developer-mode`): Chromium's
/// suggestions for it, without what the command bar adds to them, and the
/// header whose URL it is.
struct AddressEdit {
  let bar: CommandBarModel
  let slot: PageHeaderSlot
}

/// The developer bar's URL as a field, in the URL's place and font while it's
/// edited, in the panel over the bar (`DeveloperAddressPanelView`). It writes
/// what's typed to the model, whose suggestions the panel lists, and takes the
/// command bar's keys, but for Tab, as nothing there offers a site search. It
/// ends the edit as it loses the keyboard.
final class DeveloperAddressField: OverlayTextField, NSTextFieldDelegate {
  let model: CommandBarModel
  /// Whether the edit ends because something else took the keyboard, which
  /// then keeps it.
  private(set) var lostKeyboard = false
  private var textEffect: ModelEffect?

  init(model: CommandBarModel) {
    self.model = model
    super.init()
    // As wide as the URL's place, whatever it holds.
    setContentCompressionResistancePriority(.init(1), for: .horizontal)
    font = Metrics.DeveloperBar.urlFont
    textColor = .labelColor
    stringValue = model.fieldText
    delegate = self
    setAccessibilityIdentifier("clair.developerURLField")
    setAccessibilityLabel(
      String(
        localized: "Page address", bundle: #bundle,
        comment: "VoiceOver label of the developer bar's address field, while the page's address is edited in the bar."))
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      textEffect = nil
    } else if textEffect == nil {
      textEffect = ModelEffect { [weak self] in self?.followText() }
    }
  }

  /// A backstop, as the command bar's: the keys write the field at once, and
  /// what else changes it, such as a row that goes from under the arrow keys,
  /// writes it a turn later.
  private func followText() {
    let text = model.fieldText
    ModelEffect.untracked { [weak self] in
      guard let self, !self.hasMarkedText, self.text != text, self.model.fieldText == text else { return }
      self.write(text)
    }
  }

  // MARK: The keyboard

  func controlTextDidChange(_ notification: Notification) {
    // Once an input method has committed it.
    guard !hasMarkedText else { return }
    model.setText(text)
  }

  func controlTextDidEndEditing(_ notification: Notification) { keyboardWasTaken() }

  /// Something else has the keyboard: another view, or another window or app,
  /// which leaves the field first responder in a window that isn't key.
  func keyboardWasTaken() {
    guard !model.isClosed else { return }
    lostKeyboard = true
    model.cancel()
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    // An input method that sends a command while it composes has it.
    guard !textView.hasMarkedText() else { return false }
    return perform(CommandBarKey.current(for: selector, fieldIsEmpty: textView.string.isEmpty), in: textView)
  }

  /// Does what `action` says; false lets the field editor have the key.
  @discardableResult
  func perform(_ action: CommandBarKey, in textView: NSTextView? = nil) -> Bool {
    switch action {
    case .moveSelection(let delta):
      model.moveSelection(by: delta)
      if text != model.fieldText { write(model.fieldText) }
    case .selectAll: textView?.selectAll(nil)
    case .submit(let target): model.submit(target)
    case .cancel: model.cancel()
    case .deleteSelected: model.deleteSelected()
    // Tab does nothing, rather than move the keyboard on.
    case .acceptKeyword, .nothing: break
    case .leaveKeywordMode, .pass: return false
    }
    return true
  }

  /// Option+Command+Delete and Command+Return, which reach no menu. AppKit
  /// asks every view in the window, wherever the keyboard is.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown, currentEditor() != nil, !hasMarkedText,
      let action = CommandBarKey.keyEquivalent(keyCode: event.keyCode, modifiers: event.modifierFlags)
    else { return super.performKeyEquivalent(with: event) }
    if case .submit = action, event.isARepeat { return true }
    return perform(action)
  }
}

/// The panel over a developer bar while its URL is edited, as Arc's: one piece
/// that covers the bar, as wide as the page's card, and drops across the page.
/// Its first row is the bar's height, with "i" and the URL, now a field, where
/// the bar draws them; then a hairline, and Chromium's suggestions in the
/// command bar's rows. It's as tall as those, and the first row alone while
/// there are none.
final class DeveloperAddressPanelView: ElementView {
  /// Arc's, as measured (docs/reference/arc-toolbar.md, "Developer
  /// Mode"): five rows make the panel 303.5 pt tall.
  enum Metrics {
    static let fieldHeight = ClairUI.Metrics.DeveloperBar.height
    static let hairline: CGFloat = 0.5
    /// From the first row's end, the hairline in it, to the suggestions.
    static let rowsTop: CGFloat = 6
    static let rowsBottom: CGFloat = 11.5
    /// The card's, so that the bar doesn't show at the panel's top corners.
    static let cornerRadius = PageCardView.cornerRadius
    /// From the middle of "i" to the URL, as in the bar.
    static let siteInfoToField = PageHeaderView.buttonSize.width / 2 + ClairUI.Metrics.PageHeader.hostPadding
    /// From the field to the panel's end.
    static let trailing: CGFloat = 16
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.3, 24, 14)
  }

  let model: CommandBarModel
  let field: DeveloperAddressField
  let siteInfo = NSImageView.symbol(
    "info", size: ClairUI.Metrics.IconButton.toolbarGlyph, weight: .bold, color: .secondaryLabelColor)
  private let list: SuggestionRowsView
  var rows: [SuggestionRowView] { list.rows }
  private let column = NSStackView()
  /// The room of the field's row.
  let fieldRow = NSView()
  private let hairline = DynamicFillView(color: .separatorColor)
  private let shadowLayer = CALayer()
  private let fill = CALayer()
  private let border = CALayer()
  private let innerBorder = CALayer()

  init(model: CommandBarModel) {
    self.model = model
    field = DeveloperAddressField(model: model)
    let bar = CommandBarPanelView.Metrics.self
    list = SuggestionRowsView(
      model: model, rowHeight: bar.rowHeight, spacing: bar.rowSpacing,
      insets: NSEdgeInsets(
        top: Metrics.rowsTop, left: bar.rowsInset, bottom: Metrics.rowsBottom, right: bar.rowsInset))
    super.init(.group, identifier: "clair.developerAddress")
    wantsLayer = true
    layer?.masksToBounds = false
    shadowLayer.shadowColor = NSColor.black.cgColor
    shadowLayer.shadowOpacity = Metrics.shadow.opacity
    shadowLayer.shadowRadius = Metrics.shadow.radius
    shadowLayer.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
    for line in [border, innerBorder] { line.borderWidth = 0.5 }
    for layer in [shadowLayer, fill] { self.layer?.addSublayer(layer) }
    fieldRow.translatesAutoresizingMaskIntoConstraints = false
    for view in [siteInfo, field, hairline] as [NSView] { fieldRow.addSubview(constrained: view) }
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.detachesHiddenViews = true
    column.spacing = 0
    column.setHuggingPriority(.init(1), for: .horizontal)
    for view in [fieldRow, list] { column.addArrangedSubview(view) }
    addSubview(constrained: column)
    let end = field.trailingAnchor.constraint(equalTo: fieldRow.trailingAnchor, constant: -Metrics.trailing)
    end.priority = .overlayText
    // Where the bar has "i" first, until the overlays put the URL over its own.
    let start = siteInfo.centerXAnchor.constraint(
      equalTo: fieldRow.leadingAnchor, constant: ClairUI.Metrics.PageHeader.margin + PageHeaderView.buttonSize.width / 2)
    start.priority = .init(NSLayoutConstraint.Priority.overlayText.rawValue - 1)
    NSLayoutConstraint.activate(
      PageCardView.pin(column, to: self) + [fieldRow, list].map { $0.widthAnchor.constraint(equalTo: column.widthAnchor) }
        + [
          fieldRow.heightAnchor.constraint(equalToConstant: Metrics.fieldHeight),
          siteInfo.centerYAnchor.constraint(equalTo: fieldRow.centerYAnchor),
          siteInfo.leadingAnchor.constraint(greaterThanOrEqualTo: fieldRow.leadingAnchor),
          field.leadingAnchor.constraint(equalTo: siteInfo.centerXAnchor, constant: Metrics.siteInfoToField),
          field.centerYAnchor.constraint(equalTo: fieldRow.centerYAnchor),
          field.widthAnchor.constraint(greaterThanOrEqualToConstant: 0), start, end,
          hairline.leadingAnchor.constraint(equalTo: fieldRow.leadingAnchor),
          hairline.trailingAnchor.constraint(equalTo: fieldRow.trailingAnchor),
          hairline.bottomAnchor.constraint(equalTo: fieldRow.bottomAnchor),
          hairline.heightAnchor.constraint(equalToConstant: Metrics.hairline),
        ])
    // Above the views, as the command bar's.
    for layer in [border, innerBorder] { self.layer?.addSublayer(layer) }
    updateColors()
  }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  /// A press on the panel stays on it.
  override func mouseDown(with event: NSEvent) {}

  override func updateConstraints() {
    list.showSuggestions()
    hairline.isHidden = list.isHidden
    super.updateConstraints()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    guard !trackingAreas.contains(where: { $0.owner === self }) else { return }
    addTrackingArea(
      NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
  }

  override func mouseMoved(with event: NSEvent) { list.pointerMoved(event) }

  // MARK: Look

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      CommandBarPaint.apply(fill: fill, border: border, innerBorder: innerBorder, isDark: effectiveAppearance.isDark)
      CATransaction.commit()
    }
  }

  /// The layers, in the view's own bounds.
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let radius = Metrics.cornerRadius
    for (layer, inset) in [(fill, 0), (border, 0), (innerBorder, 0.5)] as [(CALayer, CGFloat)] {
      layer.frame = bounds.insetBy(dx: inset, dy: inset)
      layer.cornerCurve = .continuous
      layer.cornerRadius = radius - inset
    }
    shadowLayer.frame = bounds
    shadowLayer.shadowPath = CGPath.continuousRoundedRect(bounds, cornerRadius: radius)
    CATransaction.commit()
  }
}
