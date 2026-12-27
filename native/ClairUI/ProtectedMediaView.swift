// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The balloon that says Clair can't play a page's protected media, on the
/// site-controls popover. A new one each time it opens; its size is its
/// content's fitting size.
final class ProtectedMediaViewController: NSViewController {
  private let content: ProtectedMediaView

  /// - Parameter dismiss: clears the model's popover, before a button's
  ///   action.
  init(tabID: TabID, actions: (any WindowActions)?, dismiss: @escaping () -> Void) {
    content = ProtectedMediaView()
    super.init(nibName: nil, bundle: nil)
    content.onOpen = { [weak actions] in
      dismiss()
      actions?.openInSafari(tabID)
    }
    content.onCopy = { [weak actions] in
      dismiss()
      actions?.copyURL(of: tabID)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    view = content
    content.layoutSubtreeIfNeeded()
    preferredContentSize = content.fittingSize
  }

  /// With Full Keyboard Access, "Open in Safari" has the keyboard, as the
  /// first control of the Site Control Center has.
  override func viewWillAppear() {
    super.viewWillAppear()
    content.open.takeFocusAsPopoverOpens(initially: true)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    content.open.takeFocusAsPopoverOpens(initially: false)
  }
}

/// The balloon's content: a column of the title, the text and a row of its
/// two buttons. "Open in Safari" isn't the default button: the balloon can
/// open while the user types, and a Return meant for the page would press it.
final class ProtectedMediaView: NSView {
  static let title = String(
    localized: "Can't play protected media", bundle: #bundle,
    comment: """
      Title of the balloon, and text of the notice, shown on a page such as Netflix, whose video or audio is \
      protected against copying (DRM), which Clair can't play.
      """)
  static let text = String(
    localized: "Clair can't play copyright-protected video or audio on this page. Open it in Safari instead.",
    bundle: #bundle, comment: "Text of the balloon titled Can't play protected media, above an Open in Safari button.")
  static let openInSafari = String(
    localized: "Open in Safari", bundle: #bundle,
    comment: "Button on the message that Clair can't play a page's protected media. Opens the page in Safari.")

  enum Metrics {
    static let width: CGFloat = 264
    static let padding: CGFloat = 14
    static let titleGap: CGFloat = 4
    static let buttonsGap: CGFloat = 12
    static let buttonGap: CGFloat = 6
    static let copySize: CGFloat = 26
  }

  var onOpen: () -> Void = {}
  var onCopy: () -> Void = {}

  let open = NSButton()
  let copy = IconButton(
    glyph: .symbol("link", size: 13, weight: .medium),
    size: NSSize(width: Metrics.copySize, height: Metrics.copySize))

  init() {
    super.init(frame: .zero)
    let titleLabel = WrappingLabel.make(Self.title, font: .systemFont(ofSize: 13.5, weight: .bold), maximumLines: 2)
    let textLabel = WrappingLabel.make(
      Self.text, font: .systemFont(ofSize: NSFont.systemFontSize), maximumLines: 0, color: .secondaryLabelColor)
    open.title = Self.openInSafari
    open.bezelStyle = .push
    open.target = self
    open.action = #selector(openPressed)
    open.setAccessibilityIdentifier("clair.openInSafari")
    open.setContentCompressionResistancePriority(.control, for: .horizontal)
    open.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    copy.help = PinsLogic.copyLinkTitle
    copy.dimsWhenInactive = false
    copy.onClick = { [weak self] in self?.onCopy() }
    copy.setAccessibilityIdentifier("clair.copyProtectedMediaLink")
    let buttons = NSStackView()
    buttons.orientation = .horizontal
    buttons.alignment = .centerY
    buttons.distribution = .fill
    buttons.spacing = Metrics.buttonGap
    buttons.hugsItsViewsAcross()
    for button in [open, copy] as [NSView] {
      buttons.addArrangedSubview(button)
      buttons.holds(button)
    }
    let column = NSStackView()
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = Metrics.titleGap
    for view in [titleLabel, textLabel, buttons] as [NSView] { column.addArrangedSubview(view) }
    column.setCustomSpacing(Metrics.buttonsGap, after: textLabel)
    addSubview(constrained: column)
    let pad = Metrics.padding
    NSLayoutConstraint.activate([
      widthAnchor.constraint(equalToConstant: Metrics.width),
      column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
      column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
      column.topAnchor.constraint(equalTo: topAnchor, constant: pad),
      column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
      titleLabel.widthAnchor.constraint(equalTo: column.widthAnchor),
      textLabel.widthAnchor.constraint(equalTo: column.widthAnchor),
    ])
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityIdentifier("clair.protectedMedia")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  @objc private func openPressed() { onOpen() }
}
