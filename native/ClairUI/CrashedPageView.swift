// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The card when the active tab's page crashed (design D5): a warning, two
/// lines of text and Reload, in a column in the middle of the pane, over the
/// window's background (migrate-window-to-appkit D15,
/// adopt-idiomatic-appkit-window D6). The controller sets the tab in place
/// as the pane's tab changes.
///
/// In a pane too narrow for it, the message wraps and the title is cut
/// short; nothing in it holds above `.overlayFit`, so it never widens its
/// pane.
final class CrashedPageView: ElementView {
  enum Metrics {
    static let spacing: CGFloat = 12
    static let symbolSize: CGFloat = 36
  }

  /// The tab whose page crashed: the card's pane's.
  var tabID: TabID
  weak var actions: (any OverlayActions)?

  private let background = DynamicFillView(color: OverlayStyle.backgroundColor)
  private let column = NSStackView()
  private let symbol = SymbolElementView("exclamationmark.triangle", size: Metrics.symbolSize)
  private let title = NSTextField.label(
    String(localized: "This page crashed", bundle: #bundle, comment: "Title shown in place of a page that crashed."),
    font: CrashedPageView.titleFont, color: .labelColor)
  /// Wrapped in a pane too narrow for it, so all of it shows.
  private let message = WrappingLabel.make(
    String(
      localized: "Something went wrong while showing this page.", bundle: #bundle,
      comment: "Message shown in place of a page that crashed, below its title."),
    font: .systemFont(ofSize: 13), maximumLines: 0, alignment: .center, color: .secondaryLabelColor)
  let reloadButton = OverlayPushButton(
    title: String(
      localized: "Reload", bundle: #bundle,
      comment: "Button shown in place of a page that crashed. Loads the page again."),
    target: nil, action: nil)

  /// `.title2`, semibold.
  static let titleFont: NSFont = {
    let base = NSFont.preferredFont(forTextStyle: .title2)
    return NSFont.systemFont(ofSize: base.pointSize, weight: .semibold)
  }()

  init(tabID: TabID, actions: (any OverlayActions)?) {
    self.tabID = tabID
    self.actions = actions
    super.init(.group, identifier: "clair.crashedPage")
    reloadButton.target = self
    reloadButton.action = #selector(reload)
    // The default button: drawn in the accent colour, and Return presses
    // it, wherever the keyboard is in the window (migrate-window-to-appkit
    // D15).
    reloadButton.keyEquivalent = "\r"
    reloadButton.setAccessibilityIdentifier("clair.crashedReload")
    title.setContentCompressionResistancePriority(.overlayText, for: .horizontal)
    message.setContentCompressionResistancePriority(.overlayText, for: .horizontal)
    column.orientation = .vertical
    column.alignment = .centerX
    column.distribution = .fill
    column.spacing = Metrics.spacing
    for view in [symbol, title, message, reloadButton] as [NSView] {
      column.addArrangedSubview(view)
      column.holds(view)
    }
    column.hugsItsViewsAcross()
    addSubview(constrained: background)
    addSubview(constrained: column)
    // In the middle of the pane, and no wider than it, unless it can't be.
    let fits = [
      column.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
      column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
    ]
    for constraint in fits { constraint.priority = .overlayFit }
    NSLayoutConstraint.activate(
      [
        background.leadingAnchor.constraint(equalTo: leadingAnchor),
        background.trailingAnchor.constraint(equalTo: trailingAnchor),
        background.topAnchor.constraint(equalTo: topAnchor),
        background.bottomAnchor.constraint(equalTo: bottomAnchor),
        column.centerXAnchor.constraint(equalTo: centerXAnchor),
        column.centerYAnchor.constraint(equalTo: centerYAnchor),
      ] + fits)
  }

  /// It stands for the page, which a press doesn't move the window from.
  override var mouseDownCanMoveWindow: Bool { false }

  @objc private func reload() {
    actions?.reloadCrashedPage(of: tabID)
  }
}

/// A push button that VoiceOver reads where it's drawn: its title is its
/// label, and its frame its bezel's, without the room AppKit keeps around
/// it.
final class OverlayPushButton: NSButton {
  override func accessibilityLabel() -> String? { title }
  override func accessibilityTitle() -> String? { nil }

  override func accessibilityFrame() -> NSRect {
    guard let window, let superview else { return .zero }
    return window.convertToScreen(superview.convert(alignmentRect(forFrame: frame), to: nil))
  }
}
