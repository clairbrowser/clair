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
/// edited. It writes what's typed to the model, whose suggestions show in the
/// dropdown under it (`DeveloperSuggestionsView`), and takes the command bar's
/// keys, but for Tab, as nothing there offers a site search. It ends
/// the edit as it loses the keyboard.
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

  func controlTextDidEndEditing(_ notification: Notification) {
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

/// The dropdown under the developer bar's URL while it's edited: Chromium's
/// suggestions over the page, plain as Chrome's. It hangs from the bar, in the
/// bar's colour and with no gap or line between the two, its rows' icons under
/// the site info button and their text under the URL. It's as tall as its rows,
/// and gone while there are none. It never takes the keyboard, which stays in
/// the field.
final class DeveloperSuggestionsView: ElementView {
  static let rowHeight: CGFloat = 32
  /// Under the last row.
  static let bottomInset: CGFloat = 6
  static let cornerRadius: CGFloat = 10

  let model: CommandBarModel
  private let list: SuggestionRowsView
  var rows: [SuggestionRowView] { list.rows }
  private let shadowLayer = CALayer()
  private let fill = CALayer()

  init(model: CommandBarModel) {
    self.model = model
    list = SuggestionRowsView(
      model: model, look: .addressBar, rowHeight: Self.rowHeight, spacing: 0,
      insets: NSEdgeInsets(top: 0, left: 0, bottom: Self.bottomInset, right: 0))
    super.init(.group, identifier: "clair.developerSuggestions")
    wantsLayer = true
    layer?.masksToBounds = false
    fill.cornerCurve = .continuous
    fill.cornerRadius = Self.cornerRadius
    // The bottom ones, in the view's flipped coordinates.
    fill.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
    shadowLayer.shadowColor = NSColor.black.cgColor
    shadowLayer.shadowOpacity = 0.22
    shadowLayer.shadowRadius = 8
    shadowLayer.shadowOffset = CGSize(width: 0, height: 4)
    // Under the bar, whose own page it falls on: none above.
    let mask = CALayer()
    mask.backgroundColor = .black
    shadowLayer.mask = mask
    for layer in [shadowLayer, fill] { self.layer?.addSublayer(layer) }
    addSubview(constrained: list)
    NSLayoutConstraint.activate(PageCardView.pin(list, to: self))
    isHidden = true
    updateColors()
  }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }
  /// A press between two rows stays here.
  override func mouseDown(with event: NSEvent) {}

  override func updateConstraints() {
    list.showSuggestions()
    if isHidden != list.isHidden { isHidden = list.isHidden }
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
      fill.backgroundColor = DeveloperBarFill.background.cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fill.frame = bounds
    shadowLayer.frame = bounds
    shadowLayer.shadowPath = CGPath(rect: bounds, transform: nil)
    let reach = 4 * shadowLayer.shadowRadius
    shadowLayer.mask?.frame = CGRect(x: -reach, y: 0, width: bounds.width + 2 * reach, height: bounds.height + reach)
    CATransaction.commit()
  }
}
