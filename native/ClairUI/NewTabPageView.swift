// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// A key in a new tab page key cap: an SF Symbol for a modifier and the
/// click, the mark itself for a letter. `text` is what VoiceOver reads.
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
  static let shift = NewTabPageKey("⇧", symbols: ["shift"])
  static let option = NewTabPageKey("⌥", symbols: ["option"])

  /// `pointer.arrow.rays` is new in macOS 26; macOS 15 draws
  /// `cursorarrow.rays`.
  static var click: NewTabPageKey {
    NewTabPageKey(
      String(
        localized: "Click", bundle: #bundle,
        comment:
          "A mouse click, which VoiceOver reads on the new tab page after a modifier key: Option-click or Shift-click a link."
      ),
      symbols: ["pointer.arrow.rays", "cursorarrow.rays"])
  }

  static func letter(_ letter: String) -> NewTabPageKey { NewTabPageKey(letter) }
}

/// One row of the new tab page's list: what the shortcut does and its keys,
/// each drawn as its own key cap.
struct NewTabPageShortcut: Equatable {
  let label: String
  let keys: [NewTabPageKey]

  /// What VoiceOver reads as the row's value: its keys, joined by spaces.
  var keysText: String { keys.map(\.text).joined(separator: " ") }

  /// The four rows, top to bottom. The modifiers' glyphs and the letters are
  /// the keys' own marks; the words are Clair's.
  static var all: [NewTabPageShortcut] {
    [
      NewTabPageShortcut(label: MainMenuTitles.focusLocationTitle, keys: [.command, .letter("L")]),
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
      NewTabPageShortcut(
        label: String(
          localized: "Open Link in Peek", bundle: #bundle,
          comment: "New tab page: what Shift-clicking a link does, which opens it in a Peek, a preview over the page."),
        keys: [.shift, .click]),
    ]
  }
}

/// When a card shows the new tab page's logo and shortcuts: while the window
/// shows no tab, and over a tab's own page, not a still, while that tab is on
/// its new tab page and hasn't crashed.
enum NewTabPageVisibility {
  static func shows(tab: (any ClairTab)?, showsNoTab: Bool = false, showsStill: Bool) -> Bool {
    guard !showsStill else { return false }
    guard let tab else { return showsNoTab }
    return tab.isNewTabPage && !tab.isCrashed
  }

  /// Whether the view hides the page beneath. Incognito and guest windows'
  /// new tab pages are Chromium's, which explain those modes; a regular
  /// window's is empty (empty-new-tab-page.patch), and a window with no tab
  /// has none.
  static func coversPage(profileKind: ProfileKind) -> Bool { profileKind != .regular }
}

/// What fits in a page of a given size: the whole block, the logo alone, or
/// nothing. The view centres what fits by constraints.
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

  /// The logo and `rowCount` rows `listWidth` wide, centred together.
  static func blockSize(listWidth: CGFloat = listWidth, rowCount: Int) -> CGSize {
    let list = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * rowSpacing
    return CGSize(width: max(listWidth, logoSide), height: logoSide + logoToList + list)
  }

  init(size: CGSize, listWidth: CGFloat = Self.listWidth, rowCount: Int) {
    let block = Self.blockSize(listWidth: listWidth.rounded(.up), rowCount: rowCount)
    let room = CGSize(width: size.width - 2 * Self.margin, height: size.height - 2 * Self.margin)
    if room.width >= block.width, room.height >= block.height {
      content = .shortcuts
    } else if room.width >= Self.logoSide, room.height >= Self.logoSide {
      content = .logo
    } else {
      content = .nothing
    }
  }
}

/// A key cap on the new tab page: a filled rounded square with the key's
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

/// The new tab page's colours, which follow the window's appearance.
enum NewTabPageColors {
  /// The key caps' fill, so the logo and the caps are one grey.
  static var logo: NSColor { keyCapFill }
  static var text: NSColor { .secondaryLabelColor }
  static var keyCapFill: NSColor { .quaternaryLabelColor }
}

/// Clair's new tab page, over a new tab page's empty web page or, in a window
/// with no tab, over the card alone: the grey logo and the shortcuts below it,
/// centred. It draws no background in a regular window: the page beneath is the
/// card's own colour (empty-new-tab-page.patch), and covering a page's view
/// with an opaque fill stops docked DevTools from painting. In incognito and
/// guest windows it `coversPage` with that colour, as the page beneath is
/// Chromium's own. It takes no events: presses, right-clicks and scrolls reach
/// the page beneath, which keeps the keyboard.
///
/// Laid out by constraints: a column of the logo and a grid view of the
/// shortcuts, each row's label at the leading edge and its key caps at the
/// trailing edge, centred in the page. What fits is decided in `layout()`
/// from the page's size, before the column is laid out (`NewTabPageLayout`).
final class NewTabPageView: NSView {
  /// `logo-mono-large.svg` from ClairUI's bundle: the cabbit's most detailed
  /// drawing in one colour, as a template image. Dark Mode shows it.
  static let logoImage = templateImage(named: "logo-mono-large")
  /// `logo-mono-tile.svg`: the same cabbit cut out of the icon's tile, so its
  /// fur is the page's colour and its features the logo's. Light Mode shows
  /// it.
  static let tiledLogoImage = templateImage(named: "logo-mono-tile")
  /// Between a row's label and its first key cap, at the least.
  static let gap: CGFloat = 16
  static let labelFont = NSFont.systemFont(ofSize: 13)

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
  /// Whether it hides the page beneath with the card's colour.
  let coversPage: Bool
  let logoView = NSImageView()
  /// The shortcuts: a label and its key caps on each row.
  let grid: NSGridView
  /// Each row's label and key caps, top to bottom.
  let labels: [NSTextField]
  let keyCaps: [NewTabKeyCapsView]
  /// What VoiceOver reads for each row: the label, with its keys as its
  /// value.
  let rowElements: [NSAccessibilityElement]
  private let column = NSStackView()
  /// What the page's size has room for, from the last layout.
  private(set) var content: NewTabPageLayout.Content = .shortcuts

  init(shortcuts: [NewTabPageShortcut] = NewTabPageShortcut.all, coversPage: Bool = false) {
    self.shortcuts = shortcuts
    self.coversPage = coversPage
    labels = shortcuts.map {
      NSTextField.label($0.label, font: Self.labelFont, color: NewTabPageColors.text, isElement: false)
    }
    keyCaps = shortcuts.map { NewTabKeyCapsView(keys: $0.keys) }
    grid = NSGridView(views: zip(labels, keyCaps).map { [$0, $1] })
    rowElements = shortcuts.map { shortcut in
      let element = NSAccessibilityElement()
      element.setAccessibilityRole(.staticText)
      element.setAccessibilityLabel(shortcut.label)
      element.setAccessibilityValue(shortcut.keysText)
      return element
    }
    super.init(frame: .zero)
    logoView.image = Self.logoImage(for: effectiveAppearance)
    logoView.imageScaling = .scaleProportionallyUpOrDown
    logoView.contentTintColor = NewTabPageColors.logo
    logoView.setAccessibilityElement(false)
    logoView.translatesAutoresizingMaskIntoConstraints = false
    grid.rowSpacing = NewTabPageLayout.rowSpacing
    grid.columnSpacing = Self.gap
    grid.setAccessibilityElement(false)
    // The labels at the leading edge, the caps lined up from the trailing
    // one, and the list at least the design's width, wider when a label
    // needs it, so a row is never clipped or squeezed.
    let capsWidth = keyCaps.map(\.intrinsicContentSize.width).max() ?? 0
    let labelWidth = labels.map { $0.intrinsicContentSize.width.rounded(.up) }.max() ?? 0
    grid.column(at: 0).xPlacement = .leading
    grid.column(at: 0).width = max(NewTabPageLayout.listWidth - Self.gap - capsWidth, labelWidth)
    grid.column(at: 1).xPlacement = .trailing
    grid.column(at: 1).width = capsWidth
    for index in 0..<grid.numberOfRows {
      grid.row(at: index).height = NewTabPageLayout.rowHeight
      grid.row(at: index).yPlacement = .center
    }
    column.orientation = .vertical
    column.alignment = .centerX
    column.spacing = NewTabPageLayout.logoToList
    column.detachesHiddenViews = true
    column.setAccessibilityElement(false)
    column.addArrangedSubview(logoView)
    column.addArrangedSubview(grid)
    addSubview(constrained: column)
    let side = NewTabPageLayout.logoSide
    NSLayoutConstraint.activate([
      logoView.widthAnchor.constraint(equalToConstant: side),
      logoView.heightAnchor.constraint(equalToConstant: side),
      column.centerXAnchor.constraint(equalTo: centerXAnchor),
      column.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    for element in rowElements { element.setAccessibilityParent(self) }
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityIdentifier("new-tab-page")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }
  override var isOpaque: Bool { coversPage }

  override func draw(_ dirtyRect: NSRect) {
    guard coversPage else { return }
    NSColor.textBackgroundColor.setFill()
    dirtyRect.fill()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
    logoView.image = Self.logoImage(for: effectiveAppearance)
  }

  /// Clicks go to the page beneath.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// The list's width: the design's, or the widest row's when a translation
  /// needs more.
  var listWidth: CGFloat {
    (0..<grid.numberOfColumns).map { grid.column(at: $0).width }.reduce(0, +)
      + CGFloat(max(0, grid.numberOfColumns - 1)) * grid.columnSpacing
  }

  /// Shows what the page's size has room for, before the column is laid
  /// out.
  override func layout() {
    content = NewTabPageLayout(size: bounds.size, listWidth: listWidth, rowCount: shortcuts.count).content
    logoView.isHidden = content == .nothing
    grid.isHidden = content != .shortcuts
    super.layout()
  }

  /// Where row `index` is, in the view: its label and its caps, across the
  /// list's width, from the grid's frames as they are now.
  func rowFrame(_ index: Int) -> CGRect {
    let list = convert(grid.bounds, from: grid)
    let row = convert(labels[index].frame.union(keyCaps[index].frame), from: grid)
    return row.union(CGRect(x: list.minX, y: row.minY, width: list.width, height: row.height))
  }

  /// The rows that show, each where it is now; never the logo. A row's place
  /// is read as VoiceOver asks, outside any layout pass: in the view's own
  /// `layout()`, the grid hasn't placed its rows yet.
  override func accessibilityChildren() -> [Any]? {
    guard content == .shortcuts else { return [] }
    for (index, element) in rowElements.enumerated() {
      element.setAccessibilityFrameInParentSpace(rowFrame(index))
    }
    return rowElements
  }
}

/// A row's key caps, side by side, each the same size, so the caps line up
/// in columns from the list's trailing edge. VoiceOver reads them with
/// the row.
final class NewTabKeyCapsView: NSView {
  let keys: [NewTabPageKey]

  init(keys: [NewTabPageKey]) {
    self.keys = keys
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override var isFlipped: Bool { true }

  override var intrinsicContentSize: NSSize {
    NSSize(width: NewTabKeyCap.width(ofKeys: keys.count), height: NewTabKeyCap.side)
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func draw(_ dirtyRect: NSRect) {
    let side = NewTabKeyCap.side
    var x = bounds.width - NewTabKeyCap.width(ofKeys: keys.count)
    for key in keys {
      NewTabKeyCap.draw(key, in: CGRect(x: x, y: (bounds.height - side) / 2, width: side, height: side))
      x += side + NewTabKeyCap.spacing
    }
  }
}
