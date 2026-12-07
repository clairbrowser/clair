// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The Site Control Center's rules (arc-site-control-center design D4, D5).
enum SiteControlCenterLogic {
  nonisolated static let columns = 4
  nonisolated static let tileWidth: CGFloat = 48
  nonisolated static let tileHeight: CGFloat = 32
  nonisolated static let spacing: CGFloat = 8
  /// The grid scrolls beyond this many rows, so the popover fits a small
  /// display.
  nonisolated static let maximumVisibleRows = 8

  /// Pinned extensions first, in their pinned order, then the others A to Z.
  static func ordered(_ actions: [any ClairExtensionAction]) -> [any ClairExtensionAction] {
    let others = actions.filter { !$0.isPinned }.sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    return actions.filter(\.isPinned) + others
  }

  /// Whether Chromium's page info has anything to say about a URL; the same
  /// schemes as `PageInfo::IsFileOrInternalPage`.
  static func showsSiteInfo(url: URL?) -> Bool {
    guard let scheme = url?.scheme?.lowercased() else { return true }
    return !["chrome", "devtools", "view-source", "file"].contains(scheme)
  }

  /// Whether this many tiles need more rows than the grid shows at once.
  nonisolated static func scrolls(tileCount: Int) -> Bool {
    (tileCount + columns - 1) / columns > maximumVisibleRows
  }

  /// The height of the rows the grid shows at once.
  nonisolated static var scrollingGridHeight: CGFloat {
    let rows = CGFloat(maximumVisibleRows)
    return rows * tileHeight + (rows - 1) * spacing
  }
}

/// Where the Site Control Center's links go (design D6).
enum SiteControlCenterLink {
  static let webStore = URL(string: "https://chromewebstore.google.com/")!
  static let extensions = URL(string: "chrome://extensions")!
  static let siteSettings = URL(string: "chrome://settings/content")!
}

/// Where everything in the Site Control Center goes, in its flipped content
/// (migrate-window-to-appkit D5): 236 pt wide with 10 pt all round; the
/// heading; the grid of 48 × 32 pt tiles, four to a row, 8 pt apart, which
/// scrolls past eight rows; a line; and the footer, with the Site Info pill
/// at its leading end and "…" at its trailing end. Every size is Arc's.
///
/// A scroller that takes room, as the system's scrollers do while they always
/// show, widens the column inside the padding by its width, and the column
/// is centred in the 236 pt, as SwiftUI laid it out: past eight rows with a
/// 17 pt scroller, everything starts 1.5 pt from the content's edge, and the
/// line and the footer keep the grid's width.
nonisolated struct SiteControlCenterLayout: Equatable {
  static let width: CGFloat = 236
  static let padding: CGFloat = 10
  /// The heading's room, and the gap below it.
  static let headingHeight: CGFloat = 17
  static let headingGap: CGFloat = 10
  /// The gap each side of the line between the grid and the footer.
  static let dividerGap: CGFloat = 10
  static let footerHeight: CGFloat = 32
  /// A tile's pin badge reaches this far past its trailing and bottom edges.
  static let badgeOverhang: CGFloat = 3
  /// The Site Info pill's room each side of its text.
  static let pillPadding: CGFloat = 12
  static let moreSize: CGFloat = 32

  /// The tiles, the + tile among them.
  let tileCount: Int
  /// The width a vertical scroller takes beside what it scrolls: none for
  /// the overlay scrollers.
  let scrollerWidth: CGFloat

  init(tileCount: Int, scrollerWidth: CGFloat = 0) {
    self.tileCount = tileCount
    self.scrollerWidth = scrollerWidth
  }

  /// The width of the column the heading, the grid and the footer are in:
  /// the grid's, and the scroller's while it shows and takes room.
  var columnWidth: CGFloat { Self.width - 2 * Self.padding + (scrolls ? scrollerWidth : 0) }
  /// Where the column starts: centred in the content, past its padding when
  /// it's wider.
  private var left: CGFloat { (Self.width - columnWidth) / 2 }

  var rows: Int { (tileCount + SiteControlCenterLogic.columns - 1) / SiteControlCenterLogic.columns }
  var scrolls: Bool { SiteControlCenterLogic.scrolls(tileCount: tileCount) }

  /// The height of every row.
  var allRowsHeight: CGFloat {
    rows == 0
      ? 0
      : CGFloat(rows) * SiteControlCenterLogic.tileHeight + CGFloat(rows - 1) * SiteControlCenterLogic.spacing
  }

  /// The height of the rows that show.
  var gridHeight: CGFloat { scrolls ? SiteControlCenterLogic.scrollingGridHeight : allRowsHeight }

  /// The content's size: the popover's.
  var size: CGSize {
    CGSize(
      width: Self.width,
      height: Self.padding + Self.headingHeight + Self.headingGap + gridHeight + 2 * Self.dividerGap + 1
        + Self.footerHeight + Self.padding)
  }

  /// The heading, its text `textSize` centred in its room.
  func headingFrame(textSize: CGSize) -> CGRect {
    CGRect(
      x: left, y: Self.padding + (Self.headingHeight - textSize.height) / 2, width: textSize.width,
      height: textSize.height)
  }

  /// The rows that show.
  var gridFrame: CGRect {
    CGRect(
      x: left, y: Self.padding + Self.headingHeight + Self.headingGap, width: Self.width - 2 * Self.padding,
      height: gridHeight)
  }

  /// The scroll view the tiles are in: the grid with room for the badges
  /// each side, so that they aren't cut off, and for a scroller that takes
  /// room.
  var scrollFrame: CGRect {
    var frame = gridFrame.insetBy(dx: -Self.badgeOverhang, dy: -Self.badgeOverhang)
    if scrolls { frame.size.width += scrollerWidth }
    return frame
  }

  /// What scrolls: every row, with the badges' room each side.
  var documentSize: CGSize {
    CGSize(width: gridFrame.width + 2 * Self.badgeOverhang, height: allRowsHeight + 2 * Self.badgeOverhang)
  }

  /// The `index`th tile, with its badge's overhang, in what scrolls.
  func tileFrame(_ index: Int) -> CGRect {
    let column = CGFloat(index % SiteControlCenterLogic.columns)
    let row = CGFloat(index / SiteControlCenterLogic.columns)
    return CGRect(
      x: Self.badgeOverhang + column * (SiteControlCenterLogic.tileWidth + SiteControlCenterLogic.spacing),
      y: Self.badgeOverhang + row * (SiteControlCenterLogic.tileHeight + SiteControlCenterLogic.spacing),
      width: SiteControlCenterLogic.tileWidth + Self.badgeOverhang,
      height: SiteControlCenterLogic.tileHeight + Self.badgeOverhang)
  }

  var dividerFrame: CGRect {
    CGRect(x: left, y: gridFrame.maxY + Self.dividerGap, width: gridFrame.width, height: 1)
  }

  private var footerY: CGFloat { dividerFrame.maxY + Self.dividerGap }

  /// The Site Info pill, around its text `textWidth` wide.
  func pillFrame(textWidth: CGFloat) -> CGRect {
    CGRect(x: left, y: footerY, width: textWidth + 2 * Self.pillPadding, height: Self.footerHeight)
  }

  var moreFrame: CGRect {
    CGRect(x: left + gridFrame.width - Self.moreSize, y: footerY, width: Self.moreSize, height: Self.moreSize)
  }
}

/// The popover the site-controls button opens (arc-site-control-center): every
/// extension as a tile, and a footer with Chromium's page info and a menu.
/// A new one each time it opens, which also starts the grid at its top.
final class SiteControlCenterViewController: NSViewController {
  private let model: BrowserWindowModel
  private weak var actions: (any SidebarActions)?
  private let dismiss: () -> Void

  /// - Parameter dismiss: clears the model's flag, which closes the popover a
  ///   turn later; called before a tile's, the pill's or a menu item's action.
  init(model: BrowserWindowModel, actions: (any SidebarActions)?, dismiss: @escaping () -> Void) {
    self.model = model
    self.actions = actions
    self.dismiss = dismiss
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let view = SiteControlCenterView(model: model, actions: actions, dismiss: dismiss)
    // Before the popover reads it, which is before the view's first
    // observation: a size set later shows as a jump.
    view.update()
    view.frame = CGRect(origin: .zero, size: view.contentSize)
    preferredContentSize = view.contentSize
    view.onSizeChange = { [weak self] size in
      guard let self, self.preferredContentSize != size else { return }
      self.preferredContentSize = size
    }
    self.view = view
  }

  /// With Full Keyboard Access, the first tile has the keyboard, as in
  /// SwiftUI's popover: the window gives it as it becomes key, or the view
  /// takes it as it appears.
  override func viewWillAppear() {
    super.viewWillAppear()
    (view as? SiteControlCenterView)?.focusFirstControl(initially: true)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    (view as? SiteControlCenterView)?.focusFirstControl(initially: false)
  }
}

/// The Site Control Center's content: the heading, the grid, the line and the
/// footer, placed by `SiteControlCenterLayout`. Tiles are kept by extension,
/// so one under the pointer keeps its hover and its press as the actions
/// change.
final class SiteControlCenterView: NSView {
  static let heading = String(
    localized: "Extensions", bundle: #bundle,
    comment: "Heading of the Site Control Center, the toolbar's popover of extensions and site settings.")
  static let moreOptions = String(
    localized: "More options", bundle: #bundle,
    comment: """
      Tooltip of the … button in the Site Control Center, which opens a menu of extension and site settings.
      """)

  private let model: BrowserWindowModel
  private weak var actions: (any SidebarActions)?
  private let dismiss: () -> Void

  private let headingLabel = TextLabel(
    SiteControlCenterView.heading, font: .systemFont(ofSize: 13.5, weight: .bold), color: .labelColor)
  private let scrollView = NSScrollView()
  let grid = SiteControlCenterGridView()
  private let divider = SeparatorLine()
  let siteInfo = SiteInfoPillView()
  let more = IconMenuButtonView(
    glyph: .view(MoreGlyph()), size: NSSize(width: SiteControlCenterLayout.moreSize, height: SiteControlCenterLayout.moreSize))
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  /// What it was last laid out for.
  private(set) var layoutState = SiteControlCenterLayout(tileCount: 1)
  /// Runs when the content's size changes, for the popover.
  var onSizeChange: (CGSize) -> Void = { _ in }
  var contentSize: CGSize { layoutState.size }

  init(model: BrowserWindowModel, actions: (any SidebarActions)?, dismiss: @escaping () -> Void) {
    self.model = model
    self.actions = actions
    self.dismiss = dismiss
    super.init(frame: .zero)
    scrollView.drawsBackground = false
    scrollView.borderType = .noBorder
    scrollView.hasHorizontalScroller = false
    scrollView.horizontalScrollElasticity = .none
    scrollView.automaticallyAdjustsContentInsets = false
    scrollView.documentView = grid
    grid.run = { [weak self] id in
      self?.dismiss()
      self?.actions?.runExtension(id, pinned: false)
    }
    grid.setPinned = { [weak self] id, pinned in self?.actions?.setExtension(id, pinned: pinned) }
    grid.contextMenu = { [weak self] id in self?.actions?.contextMenu(forExtension: id) }
    grid.addExtension = { [weak self] in self?.open(SiteControlCenterLink.webStore) }
    siteInfo.onClick = { [weak self] in
      self?.dismiss()
      self?.actions?.showSiteControls(indicator: [])
    }
    siteInfo.setAccessibilityIdentifier("clair.siteInfo")
    // Arc's round button, filled like the tiles.
    more.cornerRadius = SiteControlCenterLayout.moreSize / 2
    more.help = Self.moreOptions
    more.setAccessibilityIdentifier("clair.siteControlsMore")
    more.makeMenu = { [weak self] in self?.moreMenu() }
    // In the order VoiceOver reads them.
    for view in [headingLabel, scrollView, divider, siteInfo, more] as [NSView] { addSubview(view) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  // MARK: The model

  /// The room the grid's scroller takes: none while the system's scrollers
  /// show only as they scroll.
  static var scrollerWidth: CGFloat {
    NSScroller.preferredScrollerStyle == .legacy
      ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
  }

  /// Shows the model's extensions and the active tab's Site Info.
  func update() {
    let actions = SiteControlCenterLogic.ordered(model.extensionActions)
    grid.show(actions)
    siteInfo.isHidden = !SiteControlCenterLogic.showsSiteInfo(url: model.activeTab?.url)
    let layout = SiteControlCenterLayout(tileCount: actions.count + 1, scrollerWidth: Self.scrollerWidth)
    if layout != layoutState {
      layoutState = layout
      onSizeChange(layout.size)
    }
    needsLayout = true
  }

  private func open(_ url: URL) {
    dismiss()
    actions?.openInNewTab(url)
  }

  /// Gives the keyboard to the first tile, as SwiftUI did, while Full
  /// Keyboard Access is on.
  func focusFirstControl(initially: Bool) {
    let first: NSView = grid.tiles.first?.button ?? grid.addTile
    first.takeFocusAsPopoverOpens(initially: initially)
  }

  private func moreMenu() -> NSMenu {
    MenuBuilder.menu([
      .action(
        String(
          localized: "Manage Extensions…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the page that lists the installed extensions.")
      ) { [weak self] in self?.open(SiteControlCenterLink.extensions) },
      .action(
        String(
          localized: "Add Extension…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the Chrome Web Store to find extensions.")
      ) { [weak self] in self?.open(SiteControlCenterLink.webStore) },
      .separator,
      .action(
        String(
          localized: "All Site Settings…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the settings for what every website may do.")
      ) { [weak self] in self?.open(SiteControlCenterLink.siteSettings) },
    ])
  }

  // MARK: Layout

  /// Lays out from the top, by the model: while the popover resizes, the
  /// view's height is somewhere between the old and the new.
  override func layout() {
    super.layout()
    let layout = layoutState
    headingLabel.frame = layout.headingFrame(textSize: headingLabel.intrinsicContentSize)
    scrollView.frame = layout.scrollFrame
    scrollView.hasVerticalScroller = layout.scrolls
    scrollView.verticalScrollElasticity = layout.scrolls ? .automatic : .none
    grid.layoutState = layout
    grid.setFrameSize(layout.documentSize)
    divider.frame = layout.dividerFrame
    siteInfo.frame = layout.pillFrame(textWidth: siteInfo.textWidth)
    more.frame = layout.moreFrame
  }
}

/// The grid's tiles, in what scrolls: one for each extension, in order, then
/// the + tile.
final class SiteControlCenterGridView: NSView {
  var run: (String) -> Void = { _ in }
  var setPinned: (String, Bool) -> Void = { _, _ in }
  var contextMenu: (String) -> NSMenu? = { _ in nil }
  var addExtension: () -> Void = {}

  private(set) var tiles: [SiteControlCenterTileView] = []
  let addTile = AddExtensionTileView()
  var layoutState = SiteControlCenterLayout(tileCount: 1) {
    didSet { if layoutState != oldValue { needsLayout = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    addTile.onClick = { [weak self] in self?.addExtension() }
    addSubview(addTile)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows the actions in order, keeping each one's tile.
  func show(_ actions: [any ClairExtensionAction]) {
    var kept: [String: SiteControlCenterTileView] = [:]
    for tile in tiles { kept[tile.extensionID] = tile }
    var shown: [SiteControlCenterTileView] = []
    for action in actions {
      let id = action.extensionID
      let tile = kept.removeValue(forKey: id) ?? SiteControlCenterTileView(extensionID: id)
      tile.button.run = { [weak self] in self?.run(id) }
      tile.button.contextMenu = { [weak self] in self?.contextMenu(id) }
      tile.badge.onClick = { [weak self, weak tile] in
        guard let tile else { return }
        self?.setPinned(id, !tile.isPinned)
      }
      tile.show(action)
      shown.append(tile)
    }
    for tile in kept.values { tile.removeFromSuperview() }
    // In order, which is also VoiceOver's, sorted in place: a tile taken out
    // of its window, even for a moment, loses its press, its hover and the
    // keyboard, as a pin badge pressed with Space does when its tile moves.
    for tile in shown where tile.superview == nil { addSubview(tile, positioned: .below, relativeTo: addTile) }
    let order = shown.map(ObjectIdentifier.init) + [ObjectIdentifier(addTile)]
    if order != subviews.map(ObjectIdentifier.init) {
      var places: [ObjectIdentifier: Int] = [:]
      for (index, id) in order.enumerated() { places[id] = index }
      withUnsafeMutablePointer(to: &places) { places in
        sortSubviews(
          { first, second, context in
            let places = context!.assumingMemoryBound(to: [ObjectIdentifier: Int].self).pointee
            let a = places[ObjectIdentifier(first)] ?? .max, b = places[ObjectIdentifier(second)] ?? .max
            return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
          }, context: places)
      }
    }
    tiles = shown
    needsLayout = true
  }

  override func layout() {
    super.layout()
    for (index, tile) in tiles.enumerated() { tile.frame = layoutState.tileFrame(index) }
    let add = layoutState.tileFrame(tiles.count)
    addTile.frame = CGRect(
      origin: add.origin, size: CGSize(width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight))
  }
}

/// An extension in the Site Control Center: its 48 × 32 pt tile, dimmed while
/// its action is off for the tab, and its pin badge at the bottom-trailing
/// corner, solid when pinned and faint under the pointer otherwise. The
/// pointer over the tile or the badge's overhang darkens the tile and shows
/// the badge, fading over 0.15 s but under Reduce Motion
/// (migrate-window-to-appkit D3).
final class SiteControlCenterTileView: NSView {
  /// Measured in Arc: the badge's corner from the tile's.
  static let badgeOrigin = CGPoint(x: 37, y: 21)

  let extensionID: String
  let button: ExtensionButtonView
  let badge = PinBadgeButton()
  private(set) var isPinned = false
  /// Whether the badge shows, or is fading in.
  private var showsBadge = false
  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }

  init(extensionID: String) {
    self.extensionID = extensionID
    button = ExtensionButtonView(extensionID: extensionID, style: .grid)
    super.init(frame: .zero)
    badge.isHidden = true
    badge.alphaValue = 0
    for view in [button, badge] as [NSView] { addSubview(view) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  var isHovered: Bool { hover.isHovered }

  func show(_ action: any ClairExtensionAction) {
    button.show(action)
    isPinned = action.isPinned
    badge.isPinned = action.isPinned
    updateBadge()
  }

  override func layout() {
    super.layout()
    button.frame = CGRect(x: 0, y: 0, width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight)
    badge.frame = CGRect(origin: Self.badgeOrigin, size: PinBadgeButton.size)
  }

  // MARK: Hover

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  private var animates: Bool { window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private func hoverChanged() {
    button.setFieldHovered(hover.isHovered, animated: animates)
    updateBadge()
  }

  /// Fades the badge in or out, as SwiftUI's transition did. Once it's out,
  /// it's hidden, which takes it out of VoiceOver's way, unless it came back
  /// meanwhile. The fade's end is a timer's, not the animation's: a window
  /// out of sight may never run it to its end (D6).
  private func updateBadge() {
    let shows = isPinned || hover.isHovered
    guard shows != showsBadge else { return }
    showsBadge = shows
    if shows { badge.isHidden = false }
    guard animates else {
      badge.alphaValue = shows ? 1 : 0
      badge.isHidden = !shows
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = IconButtonView.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      badge.animator().alphaValue = shows ? 1 : 0
    }
    guard !shows else { return }
    let timer = Timer(timeInterval: IconButtonView.hoverFade, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, !self.showsBadge else { return }
        self.badge.isHidden = true
      }
    }
    RunLoop.main.add(timer, forMode: .common)
  }
}

/// A tile's pin badge: a 14 pt circle with a leaning pin, the accent's with a
/// white pin while pinned, else faint with a grey one. Its click pins or
/// unpins the extension and leaves the popover open.
final class PinBadgeButton: IconButtonView {
  static let size = NSSize(width: 14, height: 14)
  static let pin = String(
    localized: "Pin", bundle: #bundle,
    comment: """
      Tooltip of the pin badge on an extension in the Site Control Center. Keeps its button in the toolbar.
      """)
  static let unpin = String(
    localized: "Unpin", bundle: #bundle,
    comment: """
      Tooltip of the pin badge on a pinned extension in the Site Control Center. Removes it from the toolbar.
      """)

  private let glyphView = PinBadgeGlyph()

  var isPinned = false {
    didSet {
      glyphView.isPinned = isPinned
      help = isPinned ? Self.unpin : Self.pin
    }
  }

  init() {
    super.init(glyph: .view(glyphView), size: Self.size)
    hasHoverBackground = false
    // The circle and the pin dim each on its own, as SwiftUI's plain button
    // dimmed its label's parts.
    dimsWhenPressed = false
    help = Self.pin
    // SwiftUI named the button after its image.
    setAccessibilityIdentifier("pin.fill")
  }

  override var isPressed: Bool {
    didSet { glyphView.isPressed = isPressed }
  }

  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() { NSBezierPath(ovalIn: bounds).fill() }
}

/// The badge's circle and its pin, turned 45° clockwise, head up and to the
/// right, as Arc's.
private final class PinBadgeGlyph: NSView {
  private static let image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold))

  var isPinned = false {
    didSet { if isPinned != oldValue { needsDisplay = true } }
  }
  var isPressed = false {
    didSet { if isPressed != oldValue { needsDisplay = true } }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// An unpinned badge's greys are the popover's vibrant ones, as SwiftUI's
  /// primary and secondary were; the accent and white aren't.
  override var allowsVibrancy: Bool { !isPinned }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let opacity = isPressed ? IconButtonView.pressedOpacity : 1
    let circle = isPinned ? OverlayStyle.accentColor : NSColor.primary(opacity: 0.12)
    let pin = isPinned ? NSColor.white : NSColor.secondaryLabelColor
    circle.withAlphaComponent(circle.alphaComponent * opacity).setFill()
    NSBezierPath(ovalIn: bounds).fill()
    guard let image = Self.image else { return }
    let scale = window?.backingScaleFactor ?? 2
    // Centred as SwiftUI centres a symbol, then turned about its middle, a
    // quarter point right of and below it: what drew SwiftUI's pin most
    // nearly, rendered beside it at 2× (largest difference 82 of 255, on
    // edges, against 131 and more for any other quarter point).
    let frame = SymbolView.frame(of: image, in: bounds, scale: scale).offsetBy(dx: 0.25, dy: -0.25)
    context.saveGState()
    context.translateBy(x: frame.midX, y: frame.midY)
    context.rotate(by: -.pi / 4)
    let rect = CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height)
    SymbolView.draw(image, color: pin.withAlphaComponent(pin.alphaComponent * opacity), in: rect, scale: scale, context: context)
    context.restoreGState()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// The tile that ends the grid, which opens the Chrome Web Store: the tiles'
/// fill, darker under the pointer, with a grey +.
final class AddExtensionTileView: IconButtonView {
  static let title = String(
    localized: "Add Extension", bundle: #bundle,
    comment: """
      Tooltip of the + tile at the end of the Site Control Center's extensions. Opens the Chrome Web Store to \
      find extensions.
      """)

  private let content = FieldContent(cornerRadius: ExtensionButtonView.tileCornerRadius)

  init() {
    super.init(
      glyph: .view(content),
      size: NSSize(width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight))
    content.symbol.show("plus", size: 14, weight: .medium)
    hasHoverBackground = false
    // The fill and the + dim each on their own while pressed.
    dimsWhenPressed = false
    help = Self.title
    setAccessibilityIdentifier("clair.addExtension")
    content.showFill(hovered: false, animated: false)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    content.showFill(hovered: isHovered, animated: window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }

  override var isPressed: Bool {
    didSet { content.isPressed = isPressed }
  }

  override func isAccessibilityFocused() -> Bool { window?.firstResponder === self }

  override var focusRingMaskBounds: NSRect { bounds }

  override func drawFocusRingMask() {
    NSBezierPath(
      roundedRect: bounds, xRadius: ExtensionButtonView.tileCornerRadius, yRadius: ExtensionButtonView.tileCornerRadius
    ).fill()
  }
}

/// The footer's pill, which opens Chromium's page info: its text on the
/// tiles' fill, darker under the pointer.
final class SiteInfoPillView: IconButtonView {
  static let title = String(
    localized: "Site Info", bundle: #bundle,
    comment: "Button in the Site Control Center. Shows the page's connection, cookies and permissions.")

  private let content = FieldContent(cornerRadius: ExtensionButtonView.tileCornerRadius)
  private let label = TextLabel(
    SiteInfoPillView.title, font: .systemFont(ofSize: 13, weight: .medium), color: .primary(opacity: 0.85))

  init() {
    super.init(glyph: .view(content), size: NSSize(width: 0, height: SiteControlCenterLayout.footerHeight))
    label.setAccessibilityElement(false)
    content.addSubview(label)
    content.symbol.isHidden = true
    hasHoverBackground = false
    dimsWhenPressed = false
    // It has no tooltip.
    showsTooltip = false
    accessibilityText = Self.title
    content.showFill(hovered: false, animated: false)
    buttonSize = NSSize(width: textWidth + 2 * SiteControlCenterLayout.pillPadding, height: SiteControlCenterLayout.footerHeight)
  }

  /// Its text's width.
  var textWidth: CGFloat { label.intrinsicContentSize.width }

  override func layout() {
    super.layout()
    let size = label.intrinsicContentSize
    label.frame = CGRect(
      x: SiteControlCenterLayout.pillPadding, y: (bounds.height - size.height) / 2, width: size.width,
      height: size.height)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    content.showFill(hovered: isHovered, animated: window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }

  override var isPressed: Bool {
    didSet {
      content.isPressed = isPressed
      label.alphaValue = isPressed ? IconButtonView.pressedOpacity : 1
    }
  }

  override var focusRingMaskBounds: NSRect { bounds }

  override func drawFocusRingMask() {
    NSBezierPath(
      roundedRect: bounds, xRadius: ExtensionButtonView.tileCornerRadius, yRadius: ExtensionButtonView.tileCornerRadius
    ).fill()
  }
}

/// A tile's fill, the URL field's, with a symbol on it in its button's grey.
private final class FieldContent: NSView, TintedGlyph {
  private let fill: FadingFillView
  let symbol = VibrantSymbolView()

  var tint = NSColor.secondaryLabelColor {
    didSet { symbol.color = tint }
  }
  var isPressed = false {
    didSet {
      let opacity = isPressed ? IconButtonView.pressedOpacity : 1
      fill.alphaValue = opacity
      symbol.alphaValue = opacity
    }
  }

  init(cornerRadius: CGFloat) {
    fill = FadingFillView(cornerRadius: cornerRadius)
    super.init(frame: .zero)
    fill.autoresizingMask = [.width, .height]
    addSubview(fill)
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func showFill(hovered: Bool, animated: Bool) {
    fill.show(SidebarFill.fieldColor(hovered: hovered), animated: animated)
  }

  override func layout() {
    super.layout()
    fill.frame = bounds
    symbol.place(in: bounds)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}

/// "…"'s glyph: the ellipsis on a circle of the tiles' fill, inside the
/// button, so that it dims with it while the menu is open. Its fill doesn't
/// darken: the button's own hover background shows over it.
private final class MoreGlyph: NSView, TintedGlyph {
  private let fill = FadingFillView(cornerRadius: SiteControlCenterLayout.moreSize / 2)
  private let symbol = VibrantSymbolView()

  var tint = NSColor.secondaryLabelColor {
    didSet { symbol.color = tint }
  }

  init() {
    super.init(frame: .zero)
    symbol.show("ellipsis", size: Metrics.IconButton.glyphSize, weight: .medium)
    fill.show(SidebarFill.fieldColor(hovered: false), animated: false)
    addSubview(fill)
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    fill.frame = bounds
    symbol.place(in: bounds)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}

extension NSView {
  /// Takes the keyboard in a popover that opens, as SwiftUI gave it to the
  /// first control, while Full Keyboard Access is on and nothing else has
  /// it; Tab goes on from it in the order the controls show. `initially`,
  /// before the popover shows, it's the window's first responder for when
  /// it's first made key, which draws its ring as SwiftUI's showed; else, as
  /// the popover appears, it takes the keyboard if the window didn't give it,
  /// and its ring is drawn again as the window becomes key.
  func takeFocusAsPopoverOpens(initially: Bool) {
    guard let window, acceptsFirstResponder else { return }
    window.autorecalculatesKeyViewLoop = true
    // Where it shows, before its ring is worked out: a ring drawn for a frame
    // the popover's layout then moves stays where it was drawn.
    window.contentView?.layoutSubtreeIfNeeded()
    if initially {
      window.initialFirstResponder = self
      return
    }
    if window.firstResponder !== self {
      guard window.firstResponder === window || window.firstResponder == nil, window.makeFirstResponder(self) else {
        return
      }
    }
    // The ring, drawn again now, after the popover's layout, and once the
    // window is key: one asked for earlier may not show.
    noteFocusRingMaskChanged()
    RunLoop.main.perform(inModes: [.common]) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.window?.firstResponder === self else { return }
        self.noteFocusRingMaskChanged()
      }
    }
    guard !window.isKeyWindow else { return }
    let observer = FocusRingRedraw(self)
    observer.token = NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
    ) { _ in
      MainActor.assumeIsolated { observer.redraw() }
    }
  }
}

/// Draws a control's ring again once, then stops listening.
@MainActor
private final class FocusRingRedraw {
  private weak var view: NSView?
  var token: NSObjectProtocol?

  init(_ view: NSView) {
    self.view = view
  }

  func redraw() {
    if let view, view.window?.firstResponder === view { view.noteFocusRingMaskChanged() }
    if let token { NotificationCenter.default.removeObserver(token) }
    token = nil
  }
}

/// A 1 pt line in the separator's colour, as SwiftUI's `Divider`.
final class SeparatorLine: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    updateColor()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColor()
  }

  private func updateColor() {
    effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = NSColor.separatorColor.cgColor }
  }
}

/// An SF Symbol in one colour, drawn with the vibrancy of the popover it's
/// in, as SwiftUI drew a symbol in a semantic grey there: over a page that
/// shows through the popover, it darkens what's behind it rather than
/// covering it. A colour of its own, such as the warning's orange, isn't
/// vibrant.
final class VibrantSymbolView: NSView, TintedGlyph {
  var image: NSImage? {
    didSet { needsDisplay = true }
  }
  var color = NSColor.secondaryLabelColor {
    didSet { needsDisplay = true }
  }
  var tint: NSColor {
    get { color }
    set { color = newValue }
  }
  /// Whether it's drawn with vibrancy.
  var isVibrant = true {
    didSet { if isVibrant != oldValue { needsDisplay = true } }
  }

  override var allowsVibrancy: Bool { isVibrant }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the symbol `name` at a font's size and weight.
  func show(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) {
    image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
  }

  /// Centres the symbol on whole pixels, as `SymbolView.place(in:)` does.
  func place(in bounds: CGRect) {
    guard let image else { return }
    frame = SymbolView.frame(of: image, in: bounds, scale: window?.backingScaleFactor ?? 2)
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
    SymbolView.draw(image, color: color, in: bounds, scale: window?.backingScaleFactor ?? 2, context: context)
  }
}
