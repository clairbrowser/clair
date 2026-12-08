// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The tab's infobars at the top of the card (design D8), stacked with no
/// gap. Each updates in place as the tab's infobars change, so a press on
/// one of its buttons outlasts an update (migrate-window-to-appkit D15).
final class InfobarsView: NSView {
  private(set) var bars: [InfobarView] = []
  private(set) var tabID: TabID = ClairTabIDNone
  weak var actions: (any OverlayActions)?

  init(actions: (any OverlayActions)?) {
    self.actions = actions
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows `infobars`, those of `tabID`: a bar still listed keeps its view.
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
    for bar in shown where bar.superview !== self { addSubview(bar) }
    if shown.map(ObjectIdentifier.init) != bars.map(ObjectIdentifier.init) {
      bars = shown
      superview?.needsLayout = true
    }
    needsLayout = true
  }

  /// The bars' height in `width`.
  func height(forWidth width: CGFloat) -> CGFloat {
    bars.map { $0.height(forWidth: width) }.reduce(0, +)
  }

  override func layout() {
    super.layout()
    var y: CGFloat = 0
    for bar in bars {
      let height = bar.height(forWidth: bounds.width)
      bar.frame = CGRect(x: 0, y: y, width: bounds.width, height: height)
      y += height
    }
  }
}

/// One infobar, as Chromium describes it: its icon, its message, its link,
/// its two buttons and ×, in a row 10 pt apart and 12 pt from each end, over
/// the window's background with a line along its bottom.
final class InfobarView: ElementView {
  enum Metrics {
    static let minimumHeight: CGFloat = 40
    static let padding: CGFloat = 12
    static let spacing: CGFloat = 10
    static let iconSize: CGFloat = 16
    static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    static let maximumLines = 2
    /// The room ×'s button takes, 12 pt square, with the glyph's ink at its
    /// leading edge and in the middle of its height.
    static let dismissRoom: CGFloat = 12
  }

  private(set) var infobarID = 0
  var onChoose: ((Int, InfobarAction) -> Void)?

  private let background = DynamicFillView(color: OverlayStyle.backgroundColor)
  private let line = DynamicFillView(color: InfobarView.dividerColor)

  /// The line along the bar's bottom: a tenth of black in Light Mode and of
  /// white in Dark Mode, fainter there than `separatorColor`.
  static let dividerColor = NSColor(name: nil) { $0.isDark ? .sRGBGrey(1, alpha: 0.1) : .sRGBGrey(0, alpha: 0.1) }
  private let icon = NSImageView()
  private let message = WrappingLabel(font: Metrics.font, maximumLines: Metrics.maximumLines)
  private let link = NSButton(title: "", target: nil, action: nil)
  private let cancel = OverlayPushButton(title: "", target: nil, action: nil)
  private let ok = OverlayPushButton(title: "", target: nil, action: nil)
  private let dismiss = InkButtonView(glyph: .symbol("xmark", size: NSFont.systemFontSize, weight: .regular), size: .zero)

  init() {
    super.init(.group, identifier: "clair.infobar")
    icon.imageScaling = .scaleProportionallyUpOrDown
    icon.setAccessibilityElement(false)
    link.isBordered = false
    link.setButtonType(.momentaryChange)
    for button in [link, cancel, ok] {
      button.target = self
      button.action = #selector(choose(_:))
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
    for view in [background, line, icon, message, link, cancel, ok, dismiss] as [NSView] { addSubview(view) }
  }

  /// A bar at the card's top, under the title bar's height, doesn't move
  /// the window from its blank part.
  override var mouseDownCanMoveWindow: Bool { false }

  /// Shows `infobar`'s content in place.
  func show(_ infobar: any ClairInfobar) {
    infobarID = infobar.infobarID
    icon.image = infobar.icon
    icon.isHidden = infobar.icon == nil
    message.text = infobar.message
    Self.setTitle(infobar.linkText, of: link, isLink: true)
    Self.setTitle(infobar.cancelButtonLabel, of: cancel)
    Self.setTitle(infobar.okButtonLabel, of: ok)
    needsLayout = true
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
    button.sizeToFit()
  }

  @objc private func choose(_ sender: NSButton) {
    chose(sender === ok ? .OK : sender === cancel ? .cancel : .link)
  }

  private func chose(_ action: InfobarAction) {
    onChoose?(infobarID, action)
  }

  /// A push button's size as the bar lays it out: its bezel's, without the
  /// room AppKit leaves around it.
  private static func bezel(_ button: NSButton) -> CGSize {
    button.alignmentRect(forFrame: button.frame).size
  }

  /// The controls at the trailing end, as they're laid out, and the gap
  /// before them.
  private var trailingWidth: CGFloat {
    let widths = [cancel, ok].filter { !$0.isHidden }.map { Self.bezel($0).width } + [Metrics.dismissRoom]
    return widths.reduce(0, +) + Metrics.spacing * CGFloat(widths.count)
  }

  private var leadingWidth: CGFloat {
    icon.isHidden ? 0 : Metrics.iconSize + Metrics.spacing
  }

  private func messageWidth(in width: CGFloat) -> CGFloat {
    let linkWidth = link.isHidden ? 0 : link.frame.width + Metrics.spacing
    let room = width - 2 * Metrics.padding - leadingWidth - trailingWidth - linkWidth
    return max(0, min(message.size(maxWidth: WrappingLabel.unlimited).width, room))
  }

  /// The bar's height in `width`: 40 pt, or what its content needs.
  func height(forWidth width: CGFloat) -> CGFloat {
    let buttons = [ok, cancel].filter { !$0.isHidden }.map { Self.bezel($0).height }
    let content = [message.size(maxWidth: messageWidth(in: width)).height] + buttons
    return max(Metrics.minimumHeight, content.max() ?? 0)
  }

  override func layout() {
    super.layout()
    background.frame = bounds
    line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    func centred(_ x: CGFloat, _ size: CGSize) -> CGRect {
      onPixels(CGRect(x: x, y: (bounds.height - size.height) / 2, width: size.width, height: size.height))
    }
    var x = Metrics.padding
    if !icon.isHidden {
      icon.frame = centred(x, CGSize(width: Metrics.iconSize, height: Metrics.iconSize))
      x += Metrics.iconSize + Metrics.spacing
    }
    let width = messageWidth(in: bounds.width)
    message.frame = centred(x, message.size(maxWidth: width))
    x += width + Metrics.spacing
    if !link.isHidden {
      link.frame = centred(x, link.frame.size)
    }
    // From the trailing end: ×, then OK, then the other button.
    var end = bounds.width - Metrics.padding - Metrics.dismissRoom
    let room = centred(end, CGSize(width: Metrics.dismissRoom, height: Metrics.dismissRoom))
    dismiss.placeInk(in: room, scale: window?.backingScaleFactor ?? 2)
    end -= Metrics.spacing
    for button in [ok, cancel] where !button.isHidden {
      let size = Self.bezel(button)
      end -= size.width
      button.frame = button.frame(forAlignmentRect: centred(end, size))
      end -= Metrics.spacing
    }
  }
}

/// A plain button whose glyph is placed and measured for VoiceOver by its
/// ink, as the infobar's × is: no hover background, the label colour, and a
/// frame for VoiceOver that's the glyph's ink.
final class InkButtonView: IconButtonView {
  /// The glyph's image and its ink in it, from its top-leading corner.
  private var image: NSImage? {
    guard case .symbol(let name, let size, let weight) = glyph else { return nil }
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
  }
  private var ink: CGRect = .zero

  /// Puts the glyph's ink at the leading edge of `room` and in the middle of
  /// its height, on the window's pixels, in the superview's coordinates: the
  /// button is the glyph's image, which the button centres in itself.
  func placeInk(in room: CGRect, scale: CGFloat) {
    guard let image else { return }
    ink = SymbolView.inkBox(of: image, scale: scale)
    let origin = CGPoint(x: room.minX - ink.minX, y: room.midY - ink.height / 2 - ink.minY)
    let size = CGSize(width: image.alignmentRect.width, height: image.size.height)
    frame = superview?.onPixels(CGRect(origin: origin, size: size)) ?? CGRect(origin: origin, size: size)
  }

  override func accessibilityFrame() -> NSRect {
    guard let window else { return .zero }
    return window.convertToScreen(convert(ink, to: nil))
  }
}

/// Text that wraps onto as many lines as it's allowed and truncates the
/// last, or, with no limit, wraps onto as many as it needs. VoiceOver reads it as a static text whose value is
/// the text.
final class WrappingLabel: ElementView {
  /// A width no line reaches: a text container as wide as the greatest
  /// finite number lays nothing out.
  static let unlimited: CGFloat = 100_000

  var text = "" {
    didSet {
      guard text != oldValue else { return }
      setAccessibilityValue(text)
      needsDisplay = true
    }
  }
  private let font: NSFont
  /// How many lines it may take, or 0 for as many as it needs.
  private let maximumLines: Int
  private let alignment: NSTextAlignment
  var color = NSColor.labelColor {
    didSet { needsDisplay = true }
  }

  init(font: NSFont, maximumLines: Int, alignment: NSTextAlignment = .left) {
    self.font = font
    self.maximumLines = maximumLines
    self.alignment = alignment
    super.init(.staticText, identifier: "")
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The text, its lines aligned as asked, or from the leading edge on one
  /// line, which is as wide as the view: as `TextLabel` draws it, so its
  /// glyphs fall where the window's other text puts them.
  private func attributed(aligned: Bool = true) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = aligned ? alignment : .left
    paragraph.lineBreakMode = .byWordWrapping
    return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
  }

  private var attributed: NSAttributedString { attributed() }

  /// Its size in `maxWidth` at most, in whole pixels: as many lines as it
  /// needs, up to its limit. Measured and drawn as `TextLabel` draws, so its
  /// glyphs fall where the window's other text puts them.
  func size(maxWidth: CGFloat) -> CGSize {
    let used = attributed.boundingRect(
      with: NSSize(width: min(maxWidth, Self.unlimited), height: Self.unlimited), options: [.usesLineFragmentOrigin]
    ).size
    var height = used.height
    if maximumLines > 0 {
      height = min(height, NSLayoutManager().defaultLineHeight(for: font) * CGFloat(maximumLines))
    }
    // Never wider than its room, which a word longer than the room is broken
    // to fit, and drawing stays inside the view.
    let scale = window?.backingScaleFactor ?? 2
    return CGSize(
      width: min((used.width * scale).rounded(.up) / scale, max(0, maxWidth)),
      height: (height * scale).rounded(.up) / scale)
  }

  override func draw(_ dirtyRect: NSRect) {
    let oneLine = bounds.height <= NSLayoutManager().defaultLineHeight(for: font) + 0.5
    attributed(aligned: !oneLine).draw(
      with: bounds, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
  }
}
