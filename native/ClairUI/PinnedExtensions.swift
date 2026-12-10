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
  static let iconSize: CGFloat = 18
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
/// Without an icon it shows a puzzle piece in the button's grey.
final class ExtensionGlyphView: NSView, TintedGlyph {
  private let iconSize: CGFloat
  private let boxSize: CGFloat
  private let icon = ImageView()
  private let puzzle = SymbolView()
  private let badge = BadgeView()
  private let showsBadge: Bool

  var tint = NSColor.secondaryLabelColor {
    didSet { puzzle.color = tint }
  }
  /// Whether its button is pressed, which dims it: each piece on its own, not
  /// as one layer, which looks different where the badge overlaps the icon.
  var isPressed = false {
    didSet { if isPressed != oldValue { updateOpacity() } }
  }
  private var isActionEnabled = true

  /// How far the room the glyph is centred in was laid out from the view's
  /// corner, before it was put on whole pixels, and its size: what's inside
  /// it is placed from there, so each piece lands on its own nearest pixel
  /// (migrate-sidebar-to-appkit D19).
  var layoutFrame: CGRect? {
    didSet { if layoutFrame != oldValue { needsLayout = true } }
  }

  init(iconSize: CGFloat, boxSize: CGFloat, showsBadge: Bool = true) {
    self.iconSize = iconSize
    self.boxSize = boxSize
    self.showsBadge = showsBadge
    super.init(frame: .zero)
    wantsLayer = true
    // The body font's size, 13 pt.
    puzzle.show("puzzlepiece", size: 13)
    for view in [icon, puzzle, badge] { addSubview(view) }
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
    needsLayout = true
  }

  private func updateOpacity() {
    let opacity = (isActionEnabled ? 1 : 0.4) * (isPressed ? IconButtonView.pressedOpacity : 1)
    for view in [icon, puzzle, badge] as [NSView] { view.alphaValue = opacity }
  }

  override func layout() {
    super.layout()
    // The box in the middle of the room, and the icon in the middle of the
    // box, each placed from where the one around it was laid out.
    let room = layoutFrame ?? bounds
    let box = CGRect(
      x: room.minX + (room.width - boxSize) / 2, y: room.minY + (room.height - boxSize) / 2, width: boxSize,
      height: boxSize)
    let iconRect = CGRect(
      x: box.minX + (boxSize - iconSize) / 2, y: box.minY + (boxSize - iconSize) / 2, width: iconSize, height: iconSize)
    icon.frame = onPixels(iconRect)
    puzzle.place(in: onPixels(iconRect))
    let size = badge.size
    badge.frame = onPixels(
      CGRect(x: box.maxX - size.width, y: box.maxY - size.height, width: size.width, height: size.height))
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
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

  /// The badge: its text in a capsule, 3 pt each side of it.
  private final class BadgeView: NSView {
    static let font = NSFont.systemFont(ofSize: 8)
    static let padding: CGFloat = 3

    private let label = TextLabel(font: BadgeView.font, color: .black)
    private var background = NSColor.white

    override init(frame: NSRect) {
      super.init(frame: frame)
      wantsLayer = true
      // Continuous, as the window's other capsules.
      layer?.cornerCurve = .continuous
      addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Its size: nothing without text.
    var size: CGSize {
      guard !label.stringValue.isEmpty else { return .zero }
      let text = label.intrinsicContentSize
      return CGSize(width: text.width + 2 * Self.padding, height: text.height)
    }

    func show(text: String, background: NSColor, foreground: NSColor) {
      label.stringValue = text
      label.textColor = foreground
      self.background = background
      isHidden = text.isEmpty
      updateColors()
      needsLayout = true
    }

    override func layout() {
      super.layout()
      label.frame = CGRect(x: Self.padding, y: 0, width: max(0, bounds.width - 2 * Self.padding), height: bounds.height)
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

/// A pinned extension's button (migrate-sidebar-to-appkit D20): in the
/// sidebar, a tile with the URL field's fill, darker under the pointer, which
/// shares the row with the others. In the Site Control Center, any
/// extension's 48 × 32 pt tile, without its badge's text, whose fill darkens
/// with the pointer over the tile's view, badge included
/// (migrate-window-to-appkit D5). A left click does nothing while the action
/// is off for the tab, but its highlight and menu still work. A right click
/// or a Control-click opens the extension's menu. The page header's is
/// `ToolbarExtensionButton`.
final class ExtensionButtonView: IconButtonView {
  enum Style {
    /// The sidebar's tile.
    case tile
    /// The Site Control Center's tile.
    case grid
  }

  /// The tile's corners.
  static let tileCornerRadius: CGFloat = 8

  let extensionID: String
  private let style: Style
  private let glyphView: ExtensionGlyphView
  private let tileFill = FadingFillView(cornerRadius: ExtensionButtonView.tileCornerRadius)
  /// The extension's menu.
  var contextMenu: () -> NSMenu? = { nil }
  /// Runs the action.
  var run: () -> Void = {}
  private var isActionEnabled = true
  private var badgeText = ""
  /// Whether the pointer is over the grid's tile's view, which darkens its
  /// fill.
  private var isFieldHovered = false

  init(extensionID: String, style: Style) {
    self.extensionID = extensionID
    self.style = style
    let size: NSSize
    switch style {
    case .tile:
      glyphView = ExtensionGlyphView(iconSize: PinnedExtensionsGrid.iconSize, boxSize: PinnedExtensionsGrid.tileHeight)
      size = NSSize(width: PinnedExtensionsGrid.tileHeight, height: PinnedExtensionsGrid.tileHeight)
    case .grid:
      // The icon alone, in an 18 pt box in the middle of the tile.
      glyphView = ExtensionGlyphView(
        iconSize: PinnedExtensionsGrid.iconSize, boxSize: PinnedExtensionsGrid.iconSize, showsBadge: false)
      size = NSSize(width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight)
    }
    super.init(glyph: .view(TileContent(fill: tileFill, glyph: glyphView)), size: size)
    // While pressed, the fill and the icon each dim on their own, not as one
    // layer.
    hasHoverBackground = false
    dimsWhenPressed = false
    updateTileFill(animated: false)
    onClick = { [weak self] in
      guard let self, self.isActionEnabled else { return }
      self.run()
    }
    if style == .grid {
      // A puzzle piece in the label's colour, whether or not the window is
      // key, which nothing tells the popover.
      foreground = .labelColor
      setAccessibilityIdentifier("clair.siteControlsExtension")
    } else {
      setAccessibilityIdentifier("clair.extensionAction")
    }
  }

  /// Shows the action as it is for the tab.
  func show(_ action: any ClairExtensionAction) {
    isActionEnabled = action.isEnabled
    badgeText = action.badgeText
    help = action.title
    glyphView.show(action)
  }

  /// Where the tile was laid out before it was put on whole pixels: what's in
  /// it is placed from there, so each piece lands on its own nearest pixel
  /// (migrate-sidebar-to-appkit D19).
  var layoutFrame: CGRect? {
    get { glyphView.layoutFrame }
    set { glyphView.layoutFrame = newValue }
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    if style == .tile { updateTileFill(animated: true) }
  }

  /// Darkens the grid's tile's fill, or lightens it again, for the pointer
  /// over the tile's view.
  func setFieldHovered(_ hovered: Bool, animated: Bool) {
    guard hovered != isFieldHovered else { return }
    isFieldHovered = hovered
    updateTileFill(animated: animated)
  }

  override var isPressed: Bool {
    didSet {
      tileFill.alphaValue = isPressed ? IconButtonView.pressedOpacity : 1
      glyphView.isPressed = isPressed
    }
  }

  private func updateTileFill(animated: Bool) {
    tileFill.show(SidebarFill.fieldColor(hovered: style == .grid ? isFieldHovered : hover.isHovered), animated: animated)
  }

  /// The tile: its fill, under the glyph.
  private final class TileContent: NSView, TintedGlyph {
    private let glyph: ExtensionGlyphView

    var tint: NSColor {
      get { glyph.tint }
      set { glyph.tint = newValue }
    }

    init(fill: FadingFillView, glyph: ExtensionGlyphView) {
      self.glyph = glyph
      super.init(frame: .zero)
      for view in [fill, glyph] {
        view.autoresizingMask = [.width, .height]
        addSubview(view)
      }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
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

  /// The Site Control Center's tile's ring follows its rounded corners.
  override func drawFocusRingMask() {
    guard style == .grid else { return super.drawFocusRingMask() }
    NSBezierPath(roundedRect: bounds, xRadius: Self.tileCornerRadius, yRadius: Self.tileCornerRadius).fill()
  }

  /// Whether the Site Control Center's tile has the keyboard, which VoiceOver
  /// and XCUITest read (migrate-window-to-appkit D5).
  override func isAccessibilityFocused() -> Bool {
    style == .grid ? window?.firstResponder === self : super.isAccessibilityFocused()
  }

  /// The badge's text, which the Site Control Center's tile doesn't show.
  override func accessibilityValue() -> Any? { style == .grid ? nil : badgeText }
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
final class PinnedExtensionsView: NSView {
  /// Runs an action from its tile.
  var run: (String) -> Void = { _ in }
  /// An extension's menu.
  var contextMenu: (String) -> NSMenu? = { _ in nil }
  /// Runs once the tiles have their frames, which the anchors for
  /// Chromium's bubbles read.
  var onLayout: () -> Void = {}
  /// Whether the window is key, which dims a puzzle piece.
  var isWindowKey = true {
    didSet { for tile in tiles { tile.isWindowKey = isWindowKey } }
  }

  private(set) var tiles: [ExtensionButtonView] = []

  override var isFlipped: Bool { true }

  /// The height of the rows for `count` actions in `width`.
  static func height(count: Int, width: CGFloat) -> CGFloat {
    PinnedExtensionsGrid(count: count, width: width).height
  }

  /// Shows the pinned actions, keeping each one's tile.
  func show(_ actions: [any ClairExtensionAction]) {
    var kept: [String: ExtensionButtonView] = [:]
    for tile in tiles { kept[tile.extensionID] = tile }
    var shown: [ExtensionButtonView] = []
    for action in actions {
      let id = action.extensionID
      let tile = kept.removeValue(forKey: id) ?? ExtensionButtonView(extensionID: id, style: .tile)
      tile.isWindowKey = isWindowKey
      tile.run = { [weak self] in self?.run(id) }
      tile.contextMenu = { [weak self] in self?.contextMenu(id) }
      tile.show(action)
      shown.append(tile)
    }
    for tile in kept.values { tile.removeFromSuperview() }
    // In order, which is also VoiceOver's, and only when that changed: a
    // tile taken out of its window, even for a moment, loses the press it's
    // tracking, as when the window becomes key on the press that clicks it.
    if shown.map(ObjectIdentifier.init) != subviews.map(ObjectIdentifier.init) {
      for tile in shown where tile.superview != nil { tile.removeFromSuperview() }
      for tile in shown { addSubview(tile) }
    }
    tiles = shown
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let grid = PinnedExtensionsGrid(count: tiles.count, width: bounds.width)
    for (index, tile) in tiles.enumerated() {
      let column = CGFloat(index % grid.columns)
      let row = CGFloat(index / grid.columns)
      let laidOut = CGRect(
        x: column * (grid.tileWidth + PinnedExtensionsGrid.spacing),
        y: row * (PinnedExtensionsGrid.tileHeight + PinnedExtensionsGrid.spacing), width: grid.tileWidth,
        height: PinnedExtensionsGrid.tileHeight)
      let frame = onPixels(laidOut)
      tile.buttonSize = frame.size
      tile.frame = frame
      tile.layoutFrame = laidOut.offsetBy(dx: -frame.minX, dy: -frame.minY)
    }
    onLayout()
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}
