// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The sidebar's top row, as in Arc: room for the window controls,
/// hide-sidebar, then back, forward and reload or stop at the trailing edge,
/// centred on the window controls. A row too narrow for those after the
/// window controls gets the compact row: back, forward and a menu with reload
/// and Hide Sidebar. While the toolbar holds the buttons, the row keeps only
/// the window controls' room, and a split's pane headers take back, forward
/// and reload, as in Arc. Beside a developer mode page it holds its buttons
/// with the toolbar on too, at the height it has without them, so nothing
/// below moves between tabs (`developer-mode`). Its empty space is the window's title bar.
///
/// It's laid out by constraints around `windowControlsGuide`, which the
/// window controls' frames set: the room from the row's leading edge to the
/// zoom button's trailing edge, centred on the controls (`browser-window`,
/// "Top row follows the window controls"). It reads the model in
/// `updateConstraints()` and `layout()`, which AppKit runs again when what
/// they read changes, and chooses the compact row by what fits in its own
/// width.
final class TopRowView: TitleBarAreaView {
  /// The trailing margin, and the gap between back, forward and reload.
  static let trailing: CGFloat = 6
  static let gap: CGFloat = 2
  /// The row's least height while the toolbar holds its buttons. Arc's
  /// favorites start 44 pt from the window's top with the toolbar on
  /// (toolbar-on.jpg), 4.5 pt higher than below the full row.
  static let strippedHeight: CGFloat = 27.5
  /// The full row's least height, and the compact row's with the room
  /// under it.
  static let fullHeight: CGFloat = 32
  static let compactHeight: CGFloat = 28
  static let compactBottom: CGFloat = 2
  /// How much closer than `WindowControlsMetrics.topRowGap` hide-sidebar may
  /// come to the zoom button before the row turns compact, as in Arc.
  static let tightening: CGFloat = 3

  /// Where hide-sidebar starts in a row `width` wide: after the window
  /// controls, or up to 3 pt closer when the row is only just wide enough,
  /// as in Arc. Settings' location bar picker draws the row from it.
  static func hideSidebarX(width: CGFloat, controls: WindowControlsMetrics) -> CGFloat {
    min(controls.topRowLeading, width - trailing - 3 * (Metrics.IconButton.regular + gap) - Metrics.IconButton.regular)
  }

  /// Which row shows.
  enum Kind: Equatable {
    /// The toolbar holds the buttons.
    case stripped
    case compact
    case full
  }

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?

  /// The window controls' room: from the row's leading edge to the zoom
  /// button's trailing edge, and centred on them, as the controls' frames
  /// last read say.
  let windowControlsGuide = NSLayoutGuide()
  private var guideTrailing: NSLayoutConstraint!
  private var guideCentre: NSLayoutConstraint!
  private var leastHeight: NSLayoutConstraint!
  private var bottomBelowCentre: NSLayoutConstraint!

  private let hideSidebar = IconButton(
    glyph: .symbol("sidebar.left", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let back = HistoryButtonView(
    .back, glyphSize: Metrics.IconButton.glyphSize,
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let forward = HistoryButtonView(
    .forward, glyphSize: Metrics.IconButton.glyphSize,
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let reload = ReloadButtonView(
    glyphSize: Metrics.IconButton.reloadGlyphSize, stopSize: Metrics.IconButton.glyphSize,
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let more = IconButton(
    glyph: .symbol("ellipsis", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.small, height: Metrics.IconButton.small))
  /// Back, forward and reload, or the compact row's back, forward and menu,
  /// at the trailing edge.
  private let buttons = NSStackView()

  /// The row that shows now.
  private(set) var kind = Kind.full
  private var showsNavigation = true

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    onDoubleClick = { [weak actions] in actions?.titleBarDoubleClicked() }
    hideSidebar.shortcut = ["⌘", "S"]
    hideSidebar.shrinksWhole = true
    hideSidebar.onClick = { [weak actions] in actions?.toggleSidebar() }
    hideSidebar.setAccessibilityIdentifier("clair.hideSidebar")
    back.help = String(localized: "Go back", bundle: #bundle, comment: "Tooltip of the sidebar's back button.")
    back.shortcut = ["⌘", "["]
    back.onClick = { [weak actions] in actions?.goBack() }
    back.onNewTabClick = { [weak actions] in actions?.openNearestPage(.back, $0) }
    back.makeHistoryMenu = { [weak actions] in actions?.historyMenu(.back) }
    back.setAccessibilityIdentifier("clair.back")
    forward.help = String(
      localized: "Go forward", bundle: #bundle, comment: "Tooltip of the sidebar's forward button.")
    forward.shortcut = ["⌘", "]"]
    forward.onClick = { [weak actions] in actions?.goForward() }
    forward.onNewTabClick = { [weak actions] in actions?.openNearestPage(.forward, $0) }
    forward.makeHistoryMenu = { [weak actions] in actions?.historyMenu(.forward) }
    forward.setAccessibilityIdentifier("clair.forward")
    reload.onClick = { [weak actions] in actions?.reloadOrStop() }
    reload.onHover = { [weak actions] in actions?.reloadButtonHovered($0) }
    reload.setAccessibilityIdentifier("clair.reload")
    more.help = String(
      localized: "More options", bundle: #bundle,
      comment: "Tooltip of the … button at the top of a narrow sidebar, which opens a menu with Hide Sidebar.")
    more.makeMenu = { [weak self] in self?.moreMenu() }
    more.setAccessibilityIdentifier("clair.topRowMenu")
    buttons.orientation = .horizontal
    buttons.alignment = .centerY
    buttons.spacing = Self.gap
    buttons.detachesHiddenViews = true
    // In the order VoiceOver reads them.
    addSubview(constrained: hideSidebar)
    for view in [back, forward, reload, more] { buttons.addArrangedSubview(view) }
    addSubview(constrained: buttons)
    addLayoutGuide(windowControlsGuide)
    makeConstraints()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  private func makeConstraints() {
    let guide = windowControlsGuide
    let controls = WindowControlsMetrics.macOS27
    guideTrailing = guide.trailingAnchor.constraint(equalTo: leadingAnchor, constant: controls.trailingX)
    guideCentre = guide.centerYAnchor.constraint(equalTo: topAnchor, constant: controls.centreY)
    leastHeight = heightAnchor.constraint(greaterThanOrEqualToConstant: Self.fullHeight)
    bottomBelowCentre = bottomAnchor.constraint(
      greaterThanOrEqualTo: guide.centerYAnchor, constant: Self.fullHeight / 2)
    // As short as those allow.
    let short = heightAnchor.constraint(equalToConstant: 0)
    short.priority = .defaultLow
    // On the window controls' centre line, unless they're so high that a
    // button would reach above the row.
    func centred(_ view: NSView) -> [NSLayoutConstraint] {
      let centre = view.centerYAnchor.constraint(equalTo: guide.centerYAnchor)
      centre.priority = .init(999)
      return [centre, view.topAnchor.constraint(greaterThanOrEqualTo: topAnchor)]
    }
    // Hide-sidebar starts the gap after the zoom button, or up to 3 pt
    // closer, as the buttons at the trailing edge leave room; the row turns
    // compact before it would come closer, so none of this need hold then.
    // All below the sidebar's chosen width, which they mustn't widen while
    // the row hasn't turned compact yet.
    let afterControls = hideSidebar.leadingAnchor.constraint(
      equalTo: guide.trailingAnchor, constant: WindowControlsMetrics.topRowGap)
    afterControls.priority = .sidebarWidth - 30
    let clearOfControls = hideSidebar.leadingAnchor.constraint(
      greaterThanOrEqualTo: guide.trailingAnchor, constant: WindowControlsMetrics.topRowGap - Self.tightening)
    clearOfControls.priority = .sidebarWidth - 20
    let clearOfButtons = hideSidebar.trailingAnchor.constraint(
      lessThanOrEqualTo: buttons.leadingAnchor, constant: -Self.gap)
    clearOfButtons.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate(
      [
        guide.leadingAnchor.constraint(equalTo: leadingAnchor), guideTrailing, guideCentre,
        guide.heightAnchor.constraint(equalToConstant: 0), leastHeight, bottomBelowCentre, short,
        buttons.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.trailing), afterControls,
        clearOfControls, clearOfButtons,
      ] + centred(hideSidebar) + centred(buttons))
  }

  // MARK: The model

  /// The window controls' metrics the row follows: none in full screen,
  /// where Arc keeps the row where it is.
  private var controls: WindowControlsMetrics {
    model.isWindowFullscreen ? .fullScreen : model.windowControls
  }

  /// Which row fits `width`, for the window's state: the full row while
  /// hide-sidebar, back, forward and reload fit after the window controls,
  /// as their own sizes and the guide say.
  func kind(width: CGFloat) -> Kind {
    guard model.sidebarShowsButtons else { return .stripped }
    // Back and forward are smaller in the compact row: the full row's are
    // regular.
    let regular = Metrics.IconButton.regular
    let full =
      hideSidebar.intrinsicContentSize.width + Self.gap + 2 * (regular + Self.gap) + reload.intrinsicContentSize.width
    let start = width - Self.trailing - full
    return start >= controls.trailingX + WindowControlsMetrics.topRowGap - Self.tightening ? .full : .compact
  }

  /// Shows the row that fits, with the buttons' states, from the model.
  override func updateConstraints() {
    let kind = kind(width: bounds.width)
    self.kind = kind
    let controls = controls
    guideTrailing.constant = controls.trailingX
    guideCentre.constant = controls.centreY
    // With the toolbar on, buttons reach past the row, into the gap above the
    // favorites.
    let heightKind = model.sidebarShowsURLField ? kind : .stripped
    switch heightKind {
    case .stripped:
      leastHeight.constant = Self.strippedHeight
      bottomBelowCentre.constant = Self.strippedHeight - Self.fullHeight / 2
    case .compact:
      leastHeight.constant = Self.compactHeight + Self.compactBottom
      bottomBelowCentre.constant = Self.compactHeight / 2 + Self.compactBottom
    case .full:
      leastHeight.constant = Self.fullHeight
      bottomBelowCentre.constant = Self.fullHeight / 2
    }
    showsNavigation = model.sidebarShowsNavigation
    let size = kind == .compact ? Metrics.IconButton.small : Metrics.IconButton.regular
    for button in [back, forward] { button.buttonSize = NSSize(width: size, height: size) }
    let spacing = kind == .compact ? 0 : Self.gap
    if buttons.spacing != spacing { buttons.spacing = spacing }
    hideSidebar.isHidden = kind != .full
    back.isHidden = kind == .stripped || !showsNavigation
    forward.isHidden = back.isHidden
    reload.isHidden = kind != .full || !showsNavigation
    more.isHidden = kind != .compact
    super.updateConstraints()
  }

  /// The button at `point`, in `view`'s coordinates, that reaches past the
  /// row's end there: AppKit asks no view about a point outside its frame.
  func buttonPastEnd(at point: NSPoint, in view: NSView) -> NSView? {
    let inRow = convert(point, from: view)
    guard inRow.y >= bounds.maxY else { return nil }
    return ([hideSidebar, back, forward, reload, more] as [NSView]).first {
      !$0.isHiddenOrHasHiddenAncestor && $0.bounds.contains($0.convert(point, from: view))
    }
  }

  override func layout() {
    // A width that wants the other row changes the constraints, in another
    // pass: what the row holds doesn't change its width.
    if kind(width: bounds.width) != kind { needsUpdateConstraints = true }
    let isWindowKey = model.isWindowKey
    // The button's own state, which holds stop under the pointer; the tab
    // rows' spinners read the tab's `isLoading`.
    let reloadStop = model.reloadStop.mode
    let isLoading = reloadStop.visible == .stop
    // Arc's wording: a revealed sidebar's button docks it.
    hideSidebar.help =
      model.sidebar.isHidden && model.sidebar.isRevealed
      ? String(
        localized: "Lock sidebar", bundle: #bundle,
        comment: "Tooltip of the sidebar button atop a hidden sidebar shown under the pointer. Keeps it shown.")
      : String(
        localized: "Hide sidebar", bundle: #bundle,
        comment: "Tooltip of the sidebar button at the top of the sidebar. Hides the sidebar.")
    back.isEnabled = model.canGoBack
    forward.isEnabled = model.canGoForward
    reload.isEnabled = model.canReload && reloadStop.isEnabled
    reload.isLoading = isLoading
    reload.help =
      isLoading
      ? String(
        localized: "Stop loading this page", bundle: #bundle,
        comment: "Tooltip of the sidebar's stop button, which replaces reload while the page loads.")
      : String(localized: "Reload this page", bundle: #bundle, comment: "Tooltip of the sidebar's reload button.")
    reload.shortcut = isLoading ? ["esc"] : ["⌘", "R"]
    for button in [hideSidebar, back, forward, reload, more] as [IconButton] { button.isWindowKey = isWindowKey }
    super.layout()
  }

  /// The compact row's menu: reload or stop, which a split's pane headers
  /// hold instead, and Hide Sidebar.
  private func moreMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    if showsNavigation {
      let reloadStop = model.reloadStop.mode
      let item: NSMenuItem
      if reloadStop.visible == .stop {
        item = MenuBuilder.item(
          String(
            localized: "Stop", bundle: #bundle,
            comment: "Item in the … menu at the top of a narrow sidebar. Stops loading the page.")
        ) { [weak actions] in actions?.reloadOrStop() }
        item.keyEquivalent = "\u{1b}"
        item.keyEquivalentModifierMask = []
      } else {
        item = MenuBuilder.item(
          String(
            localized: "Reload", bundle: #bundle,
            comment: "Item in the … menu at the top of a narrow sidebar. Reloads the page.")
        ) { [weak actions] in actions?.reloadOrStop() }
        item.keyEquivalent = "r"
        item.keyEquivalentModifierMask = .command
      }
      item.isEnabled = model.canReload && reloadStop.isEnabled
      menu.addItem(item)
    }
    let hide = MenuBuilder.item(
      String(
        localized: "Hide Sidebar", bundle: #bundle,
        comment: "Item in the … menu at the top of a narrow sidebar. Hides the sidebar.")
    ) { [weak actions] in actions?.toggleSidebar() }
    hide.keyEquivalent = "s"
    hide.keyEquivalentModifierMask = .command
    menu.addItem(hide)
    return menu
  }

}
