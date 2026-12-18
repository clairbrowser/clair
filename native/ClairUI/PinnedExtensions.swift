// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// How pinned extensions wrap, as in Arc (arc-site-control-center design D1):
/// as few rows as the width allows, then as few columns as those rows allow.
nonisolated struct PinnedExtensionsGrid: Equatable {
  static let spacing: CGFloat = 8
  static let tileHeight: CGFloat = 28
  /// A 16 pt icon in its 28 pt tile.
  static let iconSize: CGFloat = 16
  static let minimumTileWidth: CGFloat = 29
  static let maximumColumns: CGFloat = 5

  let columns: Int
  let rows: Int
  let tileWidth: CGFloat

  init(count: Int, width: CGFloat) {
    guard count > 0 else {
      columns = 0
      rows = 0
      tileWidth = 0
      return
    }
    let room = ((width + Self.spacing) / (Self.minimumTileWidth + Self.spacing)).rounded(.down)
    let maxColumns = Int(max(1, min(Self.maximumColumns, room)))
    rows = (count + maxColumns - 1) / maxColumns
    columns = (count + rows - 1) / rows
    tileWidth = (width - Self.spacing * CGFloat(columns - 1)) / CGFloat(columns)
  }

  /// The height of all the rows.
  var height: CGFloat {
    rows == 0 ? 0 : CGFloat(rows) * Self.tileHeight + CGFloat(rows - 1) * Self.spacing
  }
}

/// An extension badge's colours (arc-site-control-center design D10). Chromium
/// reports nil for colours the extension didn't set.
enum ExtensionBadgeColors {
  /// Clair's badge, where Chromium has its own default: black on white, or
  /// white on near-black in Dark Mode, so it stands out from the tile.
  static let defaultBackground = NSColor(name: "ClairBadgeBackground") { appearance in
    appearance.isDark ? NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1) : .white
  }
  static let defaultText = NSColor(name: "ClairBadgeText") { appearance in
    appearance.isDark ? .white : .black
  }

  static func background(_ reported: NSColor?) -> NSColor {
    reported ?? defaultBackground
  }

  /// The extension's text colour; else Clair's default on Clair's background,
  /// or black or white, whichever contrasts more, on a colour the extension
  /// chose.
  static func text(_ reported: NSColor?, background: NSColor?) -> NSColor {
    if let reported { return reported }
    guard let background else { return defaultText }
    let luminance = relativeLuminance(background)
    // WCAG contrast ratios against white (luminance 1) and black (0).
    return (1.05 / (luminance + 0.05)) >= ((luminance + 0.05) / 0.05) ? .white : .black
  }

  /// WCAG relative luminance, from 0 for black to 1 for white.
  static func relativeLuminance(_ color: NSColor) -> CGFloat {
    guard let rgb = color.usingColorSpace(.sRGB) else { return 0 }
    func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent)
      + 0.0722 * linear(rgb.blueComponent)
  }
}


/// An extension action's icon in a square box, its badge at the box's
/// bottom-trailing corner, and dimmed while its action is off for the tab
/// (migrate-sidebar-to-appkit D20). The sidebar's tile, the toolbar's button
/// and the Site Control Center's tile draw it, the last without the badge.
/// Without an icon it shows a puzzle piece in the button's grey. Its pieces
/// are placed by constraints around the box, in the middle of the glyph
/// (adopt-idiomatic-appkit-window D6).
final class ExtensionGlyphView: NSView, TintedGlyph {
  private let icon = ImageView()
  private let puzzle = NSImageView.symbol("puzzlepiece", size: 13)
  private let badge = BadgeView()
  private let showsBadge: Bool

  var tint = NSColor.secondaryLabelColor {
    didSet { puzzle.contentTintColor = tint }
  }
  /// Whether its button is pressed, which dims it: each piece on its own, not
  /// as one layer, which looks different where the badge overlaps the icon.
  var isPressed = false {
    didSet { if isPressed != oldValue { updateOpacity() } }
  }
  private var isActionEnabled = true

  init(iconSize: CGFloat, boxSize: CGFloat, showsBadge: Bool = true) {
    self.showsBadge = showsBadge
    super.init(frame: .zero)
    wantsLayer = true
    puzzle.contentTintColor = tint
    let box = NSLayoutGuide()
    addLayoutGuide(box)
    for view in [icon, puzzle, badge] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      box.centerXAnchor.constraint(equalTo: centerXAnchor), box.centerYAnchor.constraint(equalTo: centerYAnchor),
      box.widthAnchor.constraint(equalToConstant: boxSize), box.heightAnchor.constraint(equalToConstant: boxSize),
      icon.centerXAnchor.constraint(equalTo: centerXAnchor), icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: iconSize), icon.heightAnchor.constraint(equalToConstant: iconSize),
      puzzle.centerXAnchor.constraint(equalTo: centerXAnchor), puzzle.centerYAnchor.constraint(equalTo: centerYAnchor),
      badge.trailingAnchor.constraint(equalTo: box.trailingAnchor),
      badge.bottomAnchor.constraint(equalTo: box.bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func show(_ action: any ClairExtensionAction) {
    icon.image = action.icon
    icon.isHidden = action.icon == nil
    puzzle.isHidden = action.icon != nil
    badge.show(
      text: showsBadge ? action.badgeText : "",
      background: ExtensionBadgeColors.background(action.badgeBackgroundColor),
      foreground: ExtensionBadgeColors.text(action.badgeTextColor, background: action.badgeBackgroundColor))
    isActionEnabled = action.isEnabled
    updateOpacity()
  }

  private func updateOpacity() {
    let opacity = (isActionEnabled ? 1 : 0.4) * (isPressed ? IconButton.pressedOpacity : 1)
    for view in [icon, puzzle, badge] as [NSView] { view.alphaValue = opacity }
  }

  /// An image drawn at the size it's given, scaled smoothly.
  private final class ImageView: NSView {
    var image: NSImage? {
      didSet { if image !== oldValue { needsDisplay = true } }
    }

    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The layer scales the image, which keeps its edges as the sidebar's
    /// other icons have them, where drawing it in `draw(_:)` smooths them
    /// differently (migrate-sidebar-to-appkit D20).
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
      guard let layer else { return }
      layer.contentsGravity = .resize
      layer.magnificationFilter = .linear
      layer.minificationFilter = .linear
      layer.contents = image
    }
  }

  /// The badge: its text in a capsule, 3 pt each side of it, and nothing
  /// without text.
  private final class BadgeView: NSView {
    static let font = NSFont.systemFont(ofSize: 8)
    static let padding: CGFloat = 3

    private let label = NSTextField.label(font: BadgeView.font, color: .black, isElement: false)
    private var background = NSColor.white

    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      // Continuous, as the window's other capsules.
      layer?.cornerCurve = .continuous
      // The badge's text is whole: it's a few characters at most.
      label.setContentCompressionResistancePriority(.control, for: .horizontal)
      addSubview(constrained: label)
      NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
        label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
        label.topAnchor.constraint(equalTo: topAnchor), label.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(text: String, background: NSColor, foreground: NSColor) {
      label.stringValue = text
      label.textColor = foreground
      self.background = background
      isHidden = text.isEmpty
      updateColors()
    }

    override func layout() {
      super.layout()
      layer?.cornerRadius = bounds.height / 2
    }

    override func viewDidChangeEffectiveAppearance() {
      super.viewDidChangeEffectiveAppearance()
      updateColors()
    }

    private func updateColors() {
      effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = background.cgColor }
    }
  }
}

/// Any extension's tile in the Site Control Center (migrate-sidebar-to-appkit
/// D20): 48 × 32 pt, without its badge's text, whose fill darkens with the
/// pointer over the tile's view, badge included (migrate-window-to-appkit
/// D5). A left click does nothing while the action is off for the tab, but
/// its highlight and menu still work. A right click or a Control-click opens
/// the extension's menu. The sidebar's is `PinnedExtensionTile`, the page
/// header's `ToolbarExtensionButton`; all three are on `IconButton`
/// (adopt-idiomatic-appkit-window D8).
final class ExtensionButtonView: IconButton {
  /// The tile's corners.
  static let tileCornerRadius: CGFloat = 8
  /// The icon's size, larger than a pinned tile's.
  static let iconSize: CGFloat = 18

  let extensionID: String
  private let glyphView: ExtensionGlyphView
  private let tileFill = FadingFillView(cornerRadius: ExtensionButtonView.tileCornerRadius)
  /// The extension's menu.
  var contextMenu: () -> NSMenu? = { nil }
  /// Runs the action.
  var run: () -> Void = {}
  private var isActionEnabled = true
  /// Whether the pointer is over the grid's tile's view, which darkens its
  /// fill.
  private var isFieldHovered = false

  init(extensionID: String) {
    self.extensionID = extensionID
    // The icon alone, in an 18 pt box in the middle of the tile.
    glyphView = ExtensionGlyphView(iconSize: Self.iconSize, boxSize: Self.iconSize, showsBadge: false)
    super.init(
      glyph: .view(ExtensionTileContent(fill: tileFill, glyph: glyphView)),
      size: NSSize(width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight))
    // While pressed, the fill and the icon each dim on their own, not as one
    // layer.
    hasHoverBackground = false
    dimsWhenPressed = false
    cornerRadius = Self.tileCornerRadius
    updateTileFill(animated: false)
    onClick = { [weak self] in
      guard let self, self.isActionEnabled else { return }
      self.run()
    }
    // A puzzle piece in the label's colour, whether or not the window is
    // key, which nothing tells the popover.
    foreground = .labelColor
    setAccessibilityIdentifier("clair.siteControlsExtension")
  }

  /// Shows the action as it is for the tab.
  func show(_ action: any ClairExtensionAction) {
    isActionEnabled = action.isEnabled
    help = action.title
    glyphView.show(action)
  }

  /// Darkens the grid's tile's fill, or lightens it again, for the pointer
  /// over the tile's view.
  func setFieldHovered(_ hovered: Bool, animated: Bool) {
    guard hovered != isFieldHovered else { return }
    isFieldHovered = hovered
    updateTileFill(animated: animated)
  }

  override func pressChanged() {
    tileFill.alphaValue = isPressed ? IconButton.pressedOpacity : 1
    glyphView.isPressed = isPressed
  }

  private func updateTileFill(animated: Bool) {
    tileFill.show(SidebarFill.fieldColor(hovered: isFieldHovered), animated: animated)
  }

  // MARK: The menu

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = contextMenu() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    } else {
      super.mouseDown(with: event)
    }
  }

  /// A middle click does nothing, rather than reach what's behind.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  // MARK: Accessibility

  /// The tile's ring follows its rounded corners.
  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds, xRadius: Self.tileCornerRadius, yRadius: Self.tileCornerRadius).fill()
  }

  /// Whether the tile has the keyboard, which VoiceOver and XCUITest read.
  override func isAccessibilityFocused() -> Bool { window?.firstResponder === self }

  /// No value: the tile doesn't show the badge's text.
  override func accessibilityValue() -> Any? { nil }
}

/// A tile's fill, under its glyph, each filling the tile.
private final class ExtensionTileContent: NSView, TintedGlyph {
  private let glyph: ExtensionGlyphView

  var tint: NSColor {
    get { glyph.tint }
    set { glyph.tint = newValue }
  }

  init(fill: FadingFillView, glyph: ExtensionGlyphView) {
    self.glyph = glyph
    super.init(frame: .zero)
    for view in [fill, glyph] {
      addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
        view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A pinned extension's tile in the sidebar (migrate-sidebar-to-appkit D20):
/// the URL field's fill, darker under the pointer, under the extension's
/// icon and badge, sharing its row with the others; on `IconButton`
/// (adopt-idiomatic-appkit-window D8), as wide as its grid's column. A left
/// click does nothing while the action is off for the tab, but its highlight
/// and menu still work. A right click or a Control-click opens the
/// extension's menu.
final class PinnedExtensionTile: IconButton {
  let extensionID: String
  private let glyphView = ExtensionGlyphView(
    iconSize: PinnedExtensionsGrid.iconSize, boxSize: PinnedExtensionsGrid.tileHeight)
  private let tileFill = FadingFillView(cornerRadius: ExtensionButtonView.tileCornerRadius)
  /// The extension's menu.
  var contextMenu: () -> NSMenu? = { nil }
  /// Runs the action.
  var run: () -> Void = {}
  private var isActionEnabled = true
  private var badgeText = ""

  init(extensionID: String) {
    self.extensionID = extensionID
    super.init(
      glyph: .view(ExtensionTileContent(fill: tileFill, glyph: glyphView)),
      size: NSSize(width: PinnedExtensionsGrid.tileHeight, height: PinnedExtensionsGrid.tileHeight))
    // The tile is as wide as its column: the grid makes the columns as wide
    // as each other. A column count from a wider sidebar, until the next
    // layout counts again, squeezes the tiles rather than widen the sidebar
    // (adopt-idiomatic-appkit-window D3).
    setContentHuggingPriority(.init(1), for: .horizontal)
    setContentCompressionResistancePriority(.sidebarWidth - 10, for: .horizontal)
    // While pressed, the fill and the icon each dim on their own, not as one
    // layer.
    hasHoverBackground = false
    dimsWhenPressed = false
    cornerRadius = ExtensionButtonView.tileCornerRadius
    updateTileFill(animated: false)
    onClick = { [weak self] in
      guard let self, self.isActionEnabled else { return }
      self.run()
    }
    setAccessibilityIdentifier("clair.extensionAction")
  }

  /// Shows the action as it is for the tab.
  func show(_ action: any ClairExtensionAction) {
    isActionEnabled = action.isEnabled
    badgeText = action.badgeText
    help = action.title
    glyphView.show(action)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    updateTileFill(animated: true)
  }

  override func pressChanged() {
    tileFill.alphaValue = isPressed ? IconButton.pressedOpacity : 1
    glyphView.isPressed = isPressed
  }

  private func updateTileFill(animated: Bool) {
    tileFill.show(SidebarFill.fieldColor(hovered: hover.isHovered), animated: animated)
  }

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = contextMenu() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    } else {
      super.mouseDown(with: event)
    }
  }

  /// A middle click does nothing, rather than reach what's behind.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  /// The badge's text.
  override func accessibilityValue() -> Any? { badgeText }
}

/// A pinned extension's button in a page header (add-page-toolbar D4): an
/// icon button with Arc's 16 pt icon and the action's badge, on `IconButton`
/// (adopt-idiomatic-appkit-window D8). A left click does nothing while the
/// action is off for the tab, but its highlight and menu still work. A right
/// click or a Control-click opens the extension's menu.
final class ToolbarExtensionButton: IconButton {
  let extensionID: String
  private let glyphView = ExtensionGlyphView(
    iconSize: Metrics.IconButton.toolbarExtensionGlyph, boxSize: Metrics.IconButton.toolbarHeight)
  /// The extension's menu.
  var contextMenu: () -> NSMenu? = { nil }
  /// Runs the action.
  var run: () -> Void = {}
  private var isActionEnabled = true
  private var badgeText = ""

  init(extensionID: String) {
    self.extensionID = extensionID
    super.init(
      glyph: .view(glyphView), size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight))
    onClick = { [weak self] in
      guard let self, self.isActionEnabled else { return }
      self.run()
    }
    setAccessibilityIdentifier("clair.extensionAction")
  }

  /// Shows the action as it is for the tab.
  func show(_ action: any ClairExtensionAction) {
    isActionEnabled = action.isEnabled
    badgeText = action.badgeText
    help = action.title
    glyphView.show(action)
  }

  override func menu(for event: NSEvent) -> NSMenu? { contextMenu() }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = contextMenu() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    } else {
      super.mouseDown(with: event)
    }
  }

  /// A middle click does nothing, rather than reach what's behind.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  /// The badge's text.
  override func accessibilityValue() -> Any? { badgeText }
}

/// The sidebar's pinned extensions, shown while any is pinned
/// (migrate-sidebar-to-appkit D20): as few rows of tiles as the width allows,
/// then as few columns as those rows allow, a shorter last row staying at the
/// leading edge with tiles of the same width (arc-site-control-center design
/// D1).
///
/// A grid view (adopt-idiomatic-appkit-window D6, rule 1): it doesn't wrap,
/// so `layout()` takes the column count from `PinnedExtensionsGrid` for its
/// width, before its views are laid out, and builds the rows again only when
/// the count or the tiles change, which settles in one more pass.
final class PinnedExtensionsView: NSView {
  /// Runs an action from its tile.
  var run: (String) -> Void = { _ in }
  /// An extension's menu.
  var contextMenu: (String) -> NSMenu? = { _ in nil }
  /// Whether the window is key, which dims a puzzle piece.
  var isWindowKey = true {
    didSet { for tile in tiles { tile.isWindowKey = isWindowKey } }
  }

  private(set) var tiles: [PinnedExtensionTile] = []
  private let grid = NSGridView()
  /// The column count and the tiles the grid's rows were built for.
  private var built: (columns: Int, tiles: [ObjectIdentifier])?
  /// How many times the rows were built, for tests.
  private(set) var builds = 0
  /// What makes each tile as wide as the first, for the rows built.
  private var equalWidths: [NSLayoutConstraint] = []

  override init(frame: NSRect) {
    super.init(frame: frame)
    grid.rowSpacing = PinnedExtensionsGrid.spacing
    grid.columnSpacing = PinnedExtensionsGrid.spacing
    grid.xPlacement = .fill
    grid.yPlacement = .fill
    addSubview(constrained: grid)
    NSLayoutConstraint.activate([
      grid.leadingAnchor.constraint(equalTo: leadingAnchor), grid.trailingAnchor.constraint(equalTo: trailingAnchor),
      grid.topAnchor.constraint(equalTo: topAnchor), grid.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The height of the rows for `count` actions in `width`.
  static func height(count: Int, width: CGFloat) -> CGFloat {
    PinnedExtensionsGrid(count: count, width: width).height
  }

  /// Between the tiles is the sidebar's empty room, which moves the window.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self || hit === grid ? nil : hit
  }

  /// Shows the pinned actions, keeping each one's tile.
  func show(_ actions: [any ClairExtensionAction]) {
    var kept: [String: PinnedExtensionTile] = [:]
    for tile in tiles { kept[tile.extensionID] = tile }
    var shown: [PinnedExtensionTile] = []
    for action in actions {
      let id = action.extensionID
      let tile = kept.removeValue(forKey: id) ?? PinnedExtensionTile(extensionID: id)
      tile.isWindowKey = isWindowKey
      tile.run = { [weak self] in self?.run(id) }
      tile.contextMenu = { [weak self] in self?.contextMenu(id) }
      tile.show(action)
      shown.append(tile)
    }
    // The grid keeps the views of the rows it removes, so a tile no longer
    // shown would stay under the others.
    for tile in kept.values { tile.removeFromSuperview() }
    tiles = shown
    // Rebuilt in the next layout only if the tiles changed: a tile taken out
    // of its window, even for a moment, loses the press it's tracking, as
    // when the window becomes key on the press that clicks it.
    if built?.tiles != shown.map(ObjectIdentifier.init) { needsLayout = true }
  }

  override func layout() {
    let columns = PinnedExtensionsGrid(count: tiles.count, width: bounds.width).columns
    let ids = tiles.map(ObjectIdentifier.init)
    if built?.columns != columns || built?.tiles != ids {
      build(columns: columns)
      built = (columns, ids)
    }
    super.layout()
  }

  /// Puts the tiles in rows of `columns`, in order, which is also VoiceOver's,
  /// each as wide as the first.
  private func build(columns: Int) {
    builds += 1
    NSLayoutConstraint.deactivate(equalWidths)
    while grid.numberOfRows > 0 { grid.removeRow(at: 0) }
    while grid.numberOfColumns > 0 { grid.removeColumn(at: 0) }
    for tile in tiles where tile.superview != nil && tile.superview !== grid { tile.removeFromSuperview() }
    guard columns > 0 else { return }
    for start in stride(from: 0, to: tiles.count, by: columns) {
      let row = Array(tiles[start..<min(start + columns, tiles.count)])
      grid.addRow(with: row + Array(repeating: NSGridCell.emptyContentView, count: columns - row.count))
    }
    if let first = tiles.first {
      equalWidths = tiles.dropFirst().map { $0.widthAnchor.constraint(equalTo: first.widthAnchor) }
      NSLayoutConstraint.activate(equalWidths)
    }
  }
}
