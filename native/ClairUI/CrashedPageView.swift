// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The card when the active tab's page crashed (design D5): a warning, two
/// lines of text and Reload, in a column in the middle of the pane, over the
/// window's background (migrate-window-to-appkit D15). The controller sets
/// the tab in place as the pane's tab changes.
final class CrashedPageView: ElementView {
  enum Metrics {
    static let spacing: CGFloat = 12
    static let symbolSize: CGFloat = 36
    /// The heights SwiftUI gave the symbol and the title, which AppKit
    /// measures differently: its symbol is 40 pt high and its title 20.
    static let symbolHeight: CGFloat = 39.5
    static let titleHeight: CGFloat = 20.5
    /// SwiftUI drew the symbol half a point above the middle of its room,
    /// as measured on `main`.
    static let symbolOffset: CGFloat = -0.5
  }

  /// The tab whose page crashed: the card's pane's.
  var tabID: TabID
  weak var actions: (any OverlayActions)?

  private let background = DynamicFillView(color: OverlayStyle.backgroundColor)
  private let symbol = SymbolElementView()
  private let title = TextLabel(
    String(localized: "This page crashed", bundle: #bundle, comment: "Title shown in place of a page that crashed."),
    font: CrashedPageView.titleFont, color: .labelColor)
  /// Wrapped in a pane too narrow for it, as SwiftUI's `Text` was.
  private let message: WrappingLabel = {
    let label = WrappingLabel(font: .systemFont(ofSize: 13), maximumLines: 0, alignment: .center)
    label.color = .secondaryLabelColor
    label.text = String(
      localized: "Something went wrong while showing this page.", bundle: #bundle,
      comment: "Message shown in place of a page that crashed, below its title.")
    return label
  }()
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
    symbol.show("exclamationmark.triangle", size: Metrics.symbolSize)
    reloadButton.target = self
    reloadButton.action = #selector(reload)
    // The default button, as SwiftUI's `.defaultAction`: drawn in the
    // accent colour, and Return presses it, wherever the keyboard is in the
    // window, as on `main` (migrate-window-to-appkit D15, as built).
    reloadButton.keyEquivalent = "\r"
    reloadButton.setAccessibilityIdentifier("clair.crashedReload")
    reloadButton.sizeToFit()
    for view in [background, symbol, title, message, reloadButton] as [NSView] { addSubview(view) }
  }

  /// It stands for the page, which a press doesn't move the window from.
  override var mouseDownCanMoveWindow: Bool { false }

  @objc private func reload() {
    actions?.reloadCrashedPage(of: tabID)
  }

  override func layout() {
    super.layout()
    background.frame = bounds
    let symbolWidth = symbol.image?.size.width ?? 0
    let title = self.title.intrinsicContentSize, message = self.message.size(maxWidth: bounds.width)
    let button = reloadButton.alignmentRect(forFrame: reloadButton.frame).size
    let heights = [Metrics.symbolHeight, Metrics.titleHeight, message.height, button.height]
    let total = heights.reduce(0, +) + Metrics.spacing * CGFloat(heights.count - 1)
    var y = (bounds.height - total) / 2
    func centred(_ width: CGFloat, _ height: CGFloat) -> CGRect {
      defer { y += height + Metrics.spacing }
      return CGRect(x: (bounds.width - width) / 2, y: y, width: width, height: height)
    }
    let symbolRoom = centred(symbolWidth, Metrics.symbolHeight)
    symbol.frame = onPixels(symbolRoom)
    symbol.placeSymbol(dy: Metrics.symbolOffset)
    self.title.frame = onPixels(centred(title.width, Metrics.titleHeight))
    self.message.frame = onPixels(centred(message.width, message.height))
    reloadButton.frame = reloadButton.frame(forAlignmentRect: onPixels(centred(button.width, button.height)))
  }
}

/// A push button as SwiftUI's bordered button reads to VoiceOver: its title
/// is its label, and its frame its bezel's, without the room AppKit keeps
/// around it.
final class OverlayPushButton: NSButton {
  override func accessibilityLabel() -> String? { title }
  override func accessibilityTitle() -> String? { nil }

  override func accessibilityFrame() -> NSRect {
    guard let window, let superview else { return .zero }
    return window.convertToScreen(superview.convert(alignmentRect(forFrame: frame), to: nil))
  }
}

/// A symbol that VoiceOver reads as an image, as SwiftUI's `Image` of a
/// symbol: identified by the symbol's name, labelled with the system's
/// description of it, and as big as its ink.
final class SymbolElementView: NSView {
  private let symbol = SymbolView()
  private var name = ""

  var image: NSImage? { symbol.image }

  override init(frame: NSRect) {
    super.init(frame: frame)
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .secondaryLabelColor) {
    self.name = name
    symbol.show(name, size: size, weight: weight)
    symbol.color = color
  }

  /// Centres the symbol in the view, `dy` lower.
  func placeSymbol(dy: CGFloat = 0) {
    symbol.place(in: bounds.offsetBy(dx: 0, dy: dy))
  }

  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .image }
  override func accessibilityIdentifier() -> String { name }
  override func isAccessibilityEnabled() -> Bool { true }

  /// The system's description, with a capital, as SwiftUI gives it.
  override func accessibilityLabel() -> String? {
    guard let description = symbol.image?.accessibilityDescription, let first = description.first else { return nil }
    return String(first).uppercased(with: .current) + description.dropFirst()
  }

  override func accessibilityFrame() -> NSRect {
    guard let window, let image = symbol.image else { return .zero }
    let ink = SymbolView.inkBox(of: image, scale: window.backingScaleFactor)
    return window.convertToScreen(convert(ink.offsetBy(dx: symbol.frame.minX, dy: symbol.frame.minY), to: nil))
  }
}
