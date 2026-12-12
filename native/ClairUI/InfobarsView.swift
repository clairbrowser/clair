// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The tab's infobars at the top of the card (design D8), stacked with no
/// gap in a column, as tall as they make it (adopt-idiomatic-appkit-window
/// D6). Each updates in place as the tab's infobars change, so a press on
/// one of its buttons outlasts an update (migrate-window-to-appkit D15).
final class InfobarsView: NSView {
  private let column = NSStackView()
  private(set) var bars: [InfobarView] = []
  private(set) var tabID: TabID = ClairTabIDNone
  weak var actions: (any OverlayActions)?

  init(actions: (any OverlayActions)?) {
    self.actions = actions
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = 0
    column.detachesHiddenViews = true
    addSubview(constrained: column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: leadingAnchor),
      column.trailingAnchor.constraint(equalTo: trailingAnchor),
      column.topAnchor.constraint(equalTo: topAnchor),
      column.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows `infobars`, those of `tabID`: a bar still listed keeps its view,
  /// and its place in the window, so a press on it goes on.
  func show(_ infobars: [any ClairInfobar], of tabID: TabID) {
    self.tabID = tabID
    var kept: [Int: InfobarView] = [:]
    for bar in bars { kept[bar.infobarID] = bar }
    let shown = infobars.map { infobar in
      let bar = kept.removeValue(forKey: infobar.infobarID) ?? InfobarView()
      bar.show(infobar)
      bar.onChoose = { [weak self] id, action in
        guard let self else { return }
        self.actions?.infobar(id, of: self.tabID, didChoose: action)
      }
      return bar
    }
    kept.values.forEach { $0.removeFromSuperview() }
    for (index, bar) in shown.enumerated() where column.arrangedSubviews.firstIndex(of: bar) != index {
      if bar.superview === column {
        column.removeArrangedSubview(bar)
        column.insertArrangedSubview(bar, at: index)
      } else {
        column.insertArrangedSubview(bar, at: index)
        bar.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
      }
    }
    bars = shown
  }
}

/// One infobar, as Chromium describes it: its icon, its message, its link,
/// its two buttons and ×, in a row 10 pt apart and 12 pt from each end, over
/// the window's background with a line along its bottom, 40 pt high or as
/// its content needs (adopt-idiomatic-appkit-window D6).
///
/// In a pane too narrow for it, the message wraps and is cut short first,
/// and then the row reaches past the bar's end: nothing in it holds above
/// `.overlayFit`, so a bar never widens its pane.
final class InfobarView: ElementView {
  enum Metrics {
    static let minimumHeight: CGFloat = 40
    static let padding: CGFloat = 12
    static let spacing: CGFloat = 10
    static let iconSize: CGFloat = 16
    static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    static let maximumLines = 2
  }

  private(set) var infobarID = 0
  var onChoose: ((Int, InfobarAction) -> Void)?

  private let background = DynamicFillView(color: OverlayStyle.backgroundColor)
  private let line = DynamicFillView(color: InfobarView.dividerColor)

  /// The line along the bar's bottom: a tenth of black in Light Mode and of
  /// white in Dark Mode, fainter there than `separatorColor`.
  static let dividerColor = NSColor(name: nil) { $0.isDark ? .sRGBGrey(1, alpha: 0.1) : .sRGBGrey(0, alpha: 0.1) }
  private let row = NSStackView()
  private let icon = NSImageView()
  private let message = WrappingLabel.make(font: Metrics.font, maximumLines: Metrics.maximumLines)
  private let link = NSButton(title: "", target: nil, action: nil)
  /// The room between the link and the buttons, which takes the rest.
  private let gap = NSView()
  private let cancel = OverlayPushButton(title: "", target: nil, action: nil)
  private let ok = OverlayPushButton(title: "", target: nil, action: nil)
  private let dismiss = IconButton(
    glyph: .symbol("xmark", size: NSFont.systemFontSize, weight: .regular), size: InfobarView.dismissSize)

  /// The ×'s size: its symbol's.
  private static let dismissSize: NSSize = {
    let image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize, weight: .regular))
    return image?.size ?? NSSize(width: 12, height: 12)
  }()

  init() {
    super.init(.group, identifier: "clair.infobar")
    icon.imageScaling = .scaleProportionallyUpOrDown
    icon.setAccessibilityElement(false)
    link.isBordered = false
    link.setButtonType(.momentaryChange)
    for button in [link, cancel, ok] {
      button.target = self
      button.action = #selector(choose(_:))
      button.setContentCompressionResistancePriority(.control, for: .horizontal)
    }
    // The default button: Return presses it (migrate-window-to-appkit D15).
    ok.keyEquivalent = "\r"
    dismiss.help = String(
      localized: "Dismiss", bundle: #bundle,
      comment: "Tooltip of the × button on a bar a page shows above itself (an infobar). Closes the bar.")
    dismiss.hasHoverBackground = false
    dismiss.dimsWhenInactive = false
    dismiss.foreground = .labelColor
    dismiss.onClick = { [weak self] in self?.chose(.dismiss) }
    // Named after its symbol, which is the identifier the accessibility tree
    // reads for it (migrate-window-to-appkit D10).
    dismiss.setAccessibilityIdentifier("xmark")
    message.setContentCompressionResistancePriority(.overlayText, for: .horizontal)
    gap.translatesAutoresizingMaskIntoConstraints = false
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.detachesHiddenViews = true
    row.spacing = Metrics.spacing
    // The row reaches the bar's end, its gap taking the room, rather than
    // hug what it holds.
    row.setHuggingPriority(.init(1), for: .horizontal)
    for view in [icon, message, link, gap, cancel, ok, dismiss] as [NSView] {
      row.addArrangedSubview(view)
      row.holds(view)
    }
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.padding, bottom: 0, right: Metrics.padding)
    for view in [background, line, row] as [NSView] { addSubview(constrained: view) }
    // The row's end at the bar's, unless the bar is too narrow for it.
    let end = row.trailingAnchor.constraint(equalTo: trailingAnchor)
    end.priority = .overlayFit
    NSLayoutConstraint.activate([
      background.leadingAnchor.constraint(equalTo: leadingAnchor),
      background.trailingAnchor.constraint(equalTo: trailingAnchor),
      background.topAnchor.constraint(equalTo: topAnchor),
      background.bottomAnchor.constraint(equalTo: bottomAnchor),
      line.leadingAnchor.constraint(equalTo: leadingAnchor),
      line.trailingAnchor.constraint(equalTo: trailingAnchor),
      line.bottomAnchor.constraint(equalTo: bottomAnchor),
      line.heightAnchor.constraint(equalToConstant: 1),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      end,
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(greaterThanOrEqualToConstant: Metrics.minimumHeight),
      // 40 pt, or as tall as what's in it.
      {
        let least = heightAnchor.constraint(equalToConstant: 0)
        least.priority = .fittingSizeCompression
        return least
      }(),
      icon.widthAnchor.constraint(equalToConstant: Metrics.iconSize),
      icon.heightAnchor.constraint(equalToConstant: Metrics.iconSize),
      gap.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
      gap.heightAnchor.constraint(equalToConstant: 0),
    ])
  }

  /// A bar at the card's top, under the title bar's height, doesn't move
  /// the window from its blank part.
  override var mouseDownCanMoveWindow: Bool { false }

  /// Shows `infobar`'s content in place.
  func show(_ infobar: any ClairInfobar) {
    infobarID = infobar.infobarID
    icon.image = infobar.icon
    icon.isHidden = infobar.icon == nil
    message.stringValue = infobar.message
    message.setAccessibilityValue(infobar.message)
    Self.setTitle(infobar.linkText, of: link, isLink: true)
    Self.setTitle(infobar.cancelButtonLabel, of: cancel)
    Self.setTitle(infobar.okButtonLabel, of: ok)
  }

  private static func setTitle(_ title: String?, of button: NSButton, isLink: Bool = false) {
    button.isHidden = title == nil
    guard let title else { return }
    if isLink {
      let attributed = NSAttributedString(
        string: title, attributes: [.font: Metrics.font, .foregroundColor: NSColor.linkColor])
      if button.attributedTitle != attributed { button.attributedTitle = attributed }
    } else if button.title != title {
      button.title = title
    }
  }

  @objc private func choose(_ sender: NSButton) {
    chose(sender === ok ? .OK : sender === cancel ? .cancel : .link)
  }

  private func chose(_ action: InfobarAction) {
    onChoose?(infobarID, action)
  }
}

/// Text that wraps in the width it's given, onto as many lines as it's
/// allowed, the last cut short, or with no limit onto as many as it needs.
/// VoiceOver reads it as a static text whose value is the text.
///
/// Its intrinsic width is its text on one line, which a row narrower than
/// that squeezes by its compression resistance; its intrinsic height is the
/// text wrapped at the width it was last laid out at, which it works out
/// again in the next pass when that changes.
final class WrappingLabel: NSTextField {
  /// A width no line reaches: a text container as wide as the greatest
  /// finite number lays nothing out.
  static let unlimited: CGFloat = 100_000

  /// The width its height was last worked out for.
  private var measuredWidth: CGFloat = 0

  static func make(
    _ text: String = "", font: NSFont, maximumLines: Int, alignment: NSTextAlignment = .left,
    color: NSColor = .labelColor
  ) -> WrappingLabel {
    let label = WrappingLabel(wrappingLabelWithString: text)
    label.font = font
    label.textColor = color
    label.alignment = alignment
    label.isSelectable = false
    label.maximumNumberOfLines = maximumLines
    label.lineBreakMode = .byWordWrapping
    label.cell?.truncatesLastVisibleLine = true
    label.translatesAutoresizingMaskIntoConstraints = false
    label.setAccessibilityRole(.staticText)
    label.setAccessibilityIdentifier("")
    label.setAccessibilityValue(text)
    label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    label.setContentHuggingPriority(.defaultHigh, for: .vertical)
    label.setContentCompressionResistancePriority(.required, for: .vertical)
    return label
  }

  override var stringValue: String {
    didSet { if stringValue != oldValue { invalidateIntrinsicContentSize() } }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override var intrinsicContentSize: NSSize {
    guard let cell else { return super.intrinsicContentSize }
    let line = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: Self.unlimited, height: Self.unlimited))
    let width = measuredWidth > 0 && measuredWidth < line.width ? measuredWidth : line.width
    let wrapped = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: Self.unlimited))
    return NSSize(width: line.width.rounded(.up), height: wrapped.height.rounded(.up))
  }

  override func layout() {
    super.layout()
    if bounds.width != measuredWidth {
      measuredWidth = bounds.width
      invalidateIntrinsicContentSize()
    }
  }
}
