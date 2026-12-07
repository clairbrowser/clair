// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A key in a new tab page key cap (add-new-tab-page-shortcuts D5): an SF
/// Symbol for a modifier, Tab and the click, the mark itself for a letter.
/// `text` is what VoiceOver reads.
struct NewTabPageKey: Equatable {
  let text: String
  /// The SF Symbols to try in turn; the first macOS has is drawn. Empty for a
  /// letter, which is drawn as text.
  let symbols: [String]

  init(_ text: String, symbols: [String] = []) {
    self.text = text
    self.symbols = symbols
  }

  static let command = NewTabPageKey("⌘", symbols: ["command"])
  static let control = NewTabPageKey("⌃", symbols: ["control"])
  static let shift = NewTabPageKey("⇧", symbols: ["shift"])
  static let option = NewTabPageKey("⌥", symbols: ["option"])

  static var tab: NewTabPageKey {
    NewTabPageKey(
      String(
        localized: "Tab", bundle: #bundle,
        comment: "The Tab key's name, as keyboards label it, which VoiceOver reads on the new tab page: Control Tab."),
      symbols: ["arrow.right.to.line"])
  }

  /// `pointer.arrow.rays` is new in macOS 26; macOS 15 draws
  /// `cursorarrow.rays`.
  static var click: NewTabPageKey {
    NewTabPageKey(
      String(
        localized: "Click", bundle: #bundle,
        comment: "A mouse click, which VoiceOver reads on the new tab page after the Option key: Option-click a link."),
      symbols: ["pointer.arrow.rays", "cursorarrow.rays"])
  }

  static func letter(_ letter: String) -> NewTabPageKey { NewTabPageKey(letter) }
}

/// One row of the new tab page's list: what the shortcut does and its keys,
/// each drawn as its own key cap (add-new-tab-page-shortcuts D6).
struct NewTabPageShortcut: Equatable {
  let label: String
  let keys: [NewTabPageKey]

  /// What VoiceOver reads as the row's value: its keys, joined by spaces
  /// (D7).
  var keysText: String { keys.map(\.text).joined(separator: " ") }

  /// The four rows, top to bottom. The modifiers' glyphs and the letters are
  /// the keys' own marks; the words are Clair's.
  static var all: [NewTabPageShortcut] {
    [
      NewTabPageShortcut(label: MainMenuTitles.focusLocationTitle, keys: [.command, .letter("L")]),
      NewTabPageShortcut(
        label: String(
          localized: "Switch to a Recent Tab", bundle: #bundle,
          comment: "New tab page: what Control-Tab does, which opens the switcher of recently used tabs."),
        keys: [.control, .tab]),
      NewTabPageShortcut(
        label: String(
          localized: "Copy Page URL", bundle: #bundle,
          comment: "New tab page: what Shift-Command-C does, which copies the page's address."),
        keys: [.shift, .command, .letter("C")]),
      NewTabPageShortcut(
        label: String(
          localized: "Open Link in Split View", bundle: #bundle,
          comment: "New tab page: what Option-clicking a link does, which opens it beside the page in a split view."),
        keys: [.option, .click]),
    ]
  }
}

/// When a card shows the new tab page's logo and shortcuts (D3): in a
/// regular window, over a tab's own page, not a still, while that tab is on
/// its new tab page and hasn't crashed. Incognito and guest windows keep
/// Chromium's pages, which explain those modes.
enum NewTabPageVisibility {
  static func shows(tab: (any ClairTab)?, profileKind: ProfileKind, showsStill: Bool) -> Bool {
    guard profileKind == .regular, !showsStill, let tab else { return false }
    return tab.isNewTabPage && !tab.isCrashed
  }
}

/// Where the logo and the rows go in a page (D4), in whole points, in the
/// view's flipped coordinates: the whole block, the logo alone, or nothing,
/// centred.
struct NewTabPageLayout: Equatable {
  enum Content: Equatable {
    case nothing, logo, shortcuts
  }

  static let logoSide: CGFloat = 72
  static let logoToList: CGFloat = 28
  /// The list's width, unless a row needs more.
  static let listWidth: CGFloat = 280
  static let rowHeight: CGFloat = 22
  static let rowSpacing: CGFloat = 10
  static let margin: CGFloat = 24

  var content: Content
  var logo: CGRect
  var rows: [CGRect]

  /// The logo and `rowCount` rows `listWidth` wide, centred together.
  static func blockSize(listWidth: CGFloat = listWidth, rowCount: Int) -> CGSize {
    let list = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * rowSpacing
    return CGSize(width: max(listWidth, logoSide), height: logoSide + logoToList + list)
  }

  init(size: CGSize, listWidth: CGFloat = Self.listWidth, rowCount: Int) {
    let listWidth = listWidth.rounded(.up)
    let block = Self.blockSize(listWidth: listWidth, rowCount: rowCount)
    let room = CGSize(width: size.width - 2 * Self.margin, height: size.height - 2 * Self.margin)
    func centred(_ inner: CGSize) -> CGPoint {
      CGPoint(x: ((size.width - inner.width) / 2).rounded(.down), y: ((size.height - inner.height) / 2).rounded(.down))
    }
    if room.width >= block.width, room.height >= block.height {
      let origin = centred(block)
      content = .shortcuts
      logo = CGRect(
        x: origin.x + ((block.width - Self.logoSide) / 2).rounded(.down), y: origin.y,
        width: Self.logoSide, height: Self.logoSide)
      let listTop = origin.y + Self.logoSide + Self.logoToList
      let listLeft = origin.x + ((block.width - listWidth) / 2).rounded(.down)
      rows = (0..<rowCount).map { index in
        CGRect(
          x: listLeft, y: listTop + CGFloat(index) * (Self.rowHeight + Self.rowSpacing),
          width: listWidth, height: Self.rowHeight)
      }
    } else if room.width >= Self.logoSide, room.height >= Self.logoSide {
      content = .logo
      logo = CGRect(origin: centred(CGSize(width: Self.logoSide, height: Self.logoSide)), size: CGSize(width: Self.logoSide, height: Self.logoSide))
      rows = []
    } else {
      content = .nothing
      logo = .zero
      rows = []
    }
  }
}

/// A key cap on the new tab page (D5): a filled rounded square with the key's
/// symbol or letter centred in it. Every cap is the same size, so the caps
/// line up in columns from the list's trailing edge. Neutral, unlike the
/// tooltip's and the dialogs'.
enum NewTabKeyCap {
  static let side: CGFloat = 22
  static let cornerRadius: CGFloat = 5
  static let spacing: CGFloat = 4
  static let font = NSFont.systemFont(ofSize: 12, weight: .medium)

  /// The caps of `count` keys side by side.
  static func width(ofKeys count: Int) -> CGFloat {
    CGFloat(count) * side + CGFloat(max(0, count - 1)) * spacing
  }

  /// The first of `key`'s symbols that macOS has, at the cap's text size, or
  /// `nil` for a letter.
  static func symbol(for key: NewTabPageKey) -> NSImage? {
    let configuration = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .medium)
    for name in key.symbols {
      if let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)
      {
        return image
      }
    }
    return nil
  }

  /// Draws `key`'s cap in `rect`.
  static func draw(_ key: NewTabPageKey, in rect: CGRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.addPath(CGPath.continuousRoundedRect(rect, cornerRadius: cornerRadius))
    context.setFillColor(NewTabPageColors.keyCapFill.cgColor)
    context.fillPath()
    if let image = symbol(for: key) {
      let size = image.size
      let frame = CGRect(
        x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
      // The symbol's shape filled with the letters' colour, in a layer of its
      // own so the cap's fill beneath is kept.
      context.beginTransparencyLayer(in: frame, auxiliaryInfo: nil)
      image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      NewTabPageColors.text.setFill()
      frame.fill(using: .sourceIn)
      context.endTransparencyLayer()
      return
    }
    let text = NSAttributedString(
      string: key.text, attributes: [.font: font, .foregroundColor: NewTabPageColors.text])
    let size = text.size()
    text.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
  }
}

/// The new tab page's colours (D4), which follow the window's appearance.
enum NewTabPageColors {
  static var logo: NSColor { .tertiaryLabelColor }
  static var text: NSColor { .secondaryLabelColor }
  static var keyCapFill: NSColor { .quaternaryLabelColor }
}

/// Clair's new tab page, over a new tab page's empty web page (D2): the
/// grey logo and the shortcuts below it, centred. It draws no background: the
/// page beneath is the card's own colour (empty-new-tab-page.patch), and
/// covering a page's view with an opaque fill stops docked DevTools from
/// painting. It takes no events: presses, right-clicks and scrolls reach the
/// page beneath, which keeps the keyboard.
final class NewTabPageView: NSView {
  /// `logo-mono-large.svg` from ClairUI's bundle: the cabbit's most detailed
  /// drawing in one colour, as a template image. Dark Mode shows it (D8).
  static let logoImage = templateImage(named: "logo-mono-large")
  /// `logo-mono-tile.svg`: the same cabbit cut out of the icon's tile, so its
  /// fur is the page's colour and its features the logo's. Light Mode shows
  /// it (D8).
  static let tiledLogoImage = templateImage(named: "logo-mono-tile")

  private static func templateImage(named name: String) -> NSImage? {
    let bundle = Bundle(for: NewTabPageView.self)
    guard let url = bundle.url(forResource: name, withExtension: "svg"),
      let image = NSImage(contentsOf: url)
    else { return nil }
    image.isTemplate = true
    return image
  }

  /// The logo for `appearance`: the cabbit alone in a dark one, in its tile in
  /// a light one.
  static func logoImage(for appearance: NSAppearance) -> NSImage? {
    appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? logoImage : tiledLogoImage
  }

  let shortcuts: [NewTabPageShortcut]
  let logoView = NSImageView()
  private(set) var rowViews: [NewTabPageRowView] = []
  /// What the page's size has room for, from the last layout.
  private(set) var content: NewTabPageLayout.Content = .nothing

  init(shortcuts: [NewTabPageShortcut] = NewTabPageShortcut.all) {
    self.shortcuts = shortcuts
    super.init(frame: .zero)
    logoView.image = Self.logoImage(for: effectiveAppearance)
    logoView.imageScaling = .scaleProportionallyUpOrDown
    logoView.contentTintColor = NewTabPageColors.logo
    logoView.setAccessibilityElement(false)
    addSubview(logoView)
    rowViews = shortcuts.map { NewTabPageRowView(shortcut: $0) }
    rowViews.forEach(addSubview)
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityIdentifier("new-tab-page")
    needsLayout = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    logoView.image = Self.logoImage(for: effectiveAppearance)
  }

  /// Clicks go to the page beneath (D2).
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The list's width: the design's, or the widest row's when a translation
  /// needs more, so a row is never clipped or squeezed.
  var listWidth: CGFloat {
    max(NewTabPageLayout.listWidth, rowViews.map(\.fittingWidth).max() ?? 0)
  }

  override func layout() {
    super.layout()
    let layout = NewTabPageLayout(size: bounds.size, listWidth: listWidth, rowCount: rowViews.count)
    content = layout.content
    logoView.isHidden = layout.content == .nothing
    logoView.frame = layout.logo
    for (index, row) in rowViews.enumerated() {
      row.isHidden = layout.content != .shortcuts
      row.frame = layout.content == .shortcuts ? layout.rows[index] : .zero
    }
  }

  /// The rows that show; never the logo (D7).
  override func accessibilityChildren() -> [Any]? {
    rowViews.filter { !$0.isHidden }
  }
}

/// One shortcut: its label at the leading edge, its key caps at the trailing
/// edge. VoiceOver reads it as one item, the label with the keys as its
/// value (D7).
final class NewTabPageRowView: NSView {
  /// Between the label and the first key cap, at the least.
  static let gap: CGFloat = 16
  static let labelFont = NSFont.systemFont(ofSize: 13)

  let shortcut: NewTabPageShortcut

  init(shortcut: NewTabPageShortcut) {
    self.shortcut = shortcut
    super.init(frame: .zero)
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
    setAccessibilityLabel(shortcut.label)
    setAccessibilityValue(shortcut.keysText)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private var label: NSAttributedString {
    NSAttributedString(
      string: shortcut.label, attributes: [.font: Self.labelFont, .foregroundColor: NewTabPageColors.text])
  }

  /// The width the label and the caps need side by side.
  var fittingWidth: CGFloat {
    label.size().width.rounded(.up) + Self.gap + NewTabKeyCap.width(ofKeys: shortcut.keys.count)
  }

  override func draw(_ dirtyRect: NSRect) {
    let label = self.label
    label.draw(at: CGPoint(x: 0, y: ((bounds.height - label.size().height) / 2).rounded()))
    let side = NewTabKeyCap.side
    var x = bounds.width - NewTabKeyCap.width(ofKeys: shortcut.keys.count)
    for key in shortcut.keys {
      NewTabKeyCap.draw(key, in: CGRect(x: x, y: (bounds.height - side) / 2, width: side, height: side))
      x += side + NewTabKeyCap.spacing
    }
  }
}
