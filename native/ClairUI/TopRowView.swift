// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The sidebar's top row, as in Arc (migrate-sidebar-to-appkit D20): room for
/// the window controls, hide-sidebar, then back, forward and reload or stop
/// at the trailing edge, centred on the window controls (design D3b). A
/// narrow sidebar gets the compact row: back, forward and a menu with reload
/// and Hide Sidebar. While the toolbar holds the buttons, the row keeps only
/// the window controls' room (add-page-toolbar D5), and a split's pane
/// headers take back, forward and reload, as in Arc. Its empty space is the
/// window's title bar.
final class TopRowView: TitleBarAreaView {
  /// The trailing margin, and the gap between back, forward and reload.
  static let trailing: CGFloat = 6
  static let gap: CGFloat = 2
  /// The row's height while the toolbar holds its buttons. Arc's favorites
  /// start 44 pt from the window's top with the toolbar on (toolbar-on.jpg),
  /// 4.5 pt higher than below the full row.
  static let strippedHeight: CGFloat = 27.5
  /// The full row's height, and the compact row's with the room under it.
  static let fullHeight: CGFloat = 32
  static let compactHeight: CGFloat = 28
  static let compactBottom: CGFloat = 2

  /// Where hide-sidebar starts: after the window controls, or up to 3 pt
  /// closer when the sidebar is only just wide enough, as in Arc.
  static func hideSidebarX(width: CGFloat, controls: WindowControlsMetrics) -> CGFloat {
    min(controls.topRowLeading, width - trailing - 3 * (32 + gap) - 32)
  }

  /// Which row shows.
  enum Kind: Equatable {
    /// The toolbar holds the buttons.
    case stripped
    case compact
    case full
  }

  /// The row that shows, and its height, for the window's state.
  @MainActor
  static func kind(of model: BrowserWindowModel) -> Kind {
    guard model.sidebarShowsControls else { return .stripped }
    return controls(of: model).hasCompactTopRow(width: model.sidebar.width) ? .compact : .full
  }

  @MainActor
  static func height(of model: BrowserWindowModel) -> CGFloat {
    let controls = controls(of: model)
    switch kind(of: model) {
    case .stripped: return max(0, controls.centreY - 16) + strippedHeight
    case .compact: return max(0, controls.centreY - 14) + compactHeight + compactBottom
    case .full: return max(0, controls.centreY - 16) + fullHeight
    }
  }

  @MainActor
  private static func controls(of model: BrowserWindowModel) -> WindowControlsMetrics {
    model.isWindowFullscreen ? .fullScreen : model.windowControls
  }

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?

  private let hideSidebar = IconButtonView(
    glyph: .symbol("sidebar.left", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let back = HistoryButtonView(
    glyph: .symbol("arrow.left", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let forward = HistoryButtonView(
    glyph: .symbol("arrow.right", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let reload = ReloadButtonView(
    glyphSize: Metrics.IconButton.glyphSize,
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  private let more = IconMenuButtonView(
    glyph: .symbol("ellipsis", size: Metrics.IconButton.glyphSize, weight: .medium),
    size: NSSize(width: Metrics.IconButton.small, height: Metrics.IconButton.small))
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  /// What the row last showed.
  private var kind = Kind.full
  private var controls = WindowControlsMetrics.macOS27
  private var showsNavigation = true

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    onDoubleClick = { [weak actions] in actions?.titleBarDoubleClicked() }
    hideSidebar.shortcut = ["⌘", "S"]
    hideSidebar.onClick = { [weak actions] in actions?.toggleSidebar() }
    hideSidebar.setAccessibilityIdentifier("clair.hideSidebar")
    back.help = String(localized: "Go back", bundle: #bundle, comment: "Tooltip of the sidebar's back button.")
    back.shortcut = ["⌘", "["]
    back.onClick = { [weak actions] in actions?.goBack() }
    back.makeHistoryMenu = { [weak actions] in actions?.historyMenu(.back) }
    back.setAccessibilityIdentifier("clair.back")
    forward.help = String(
      localized: "Go forward", bundle: #bundle, comment: "Tooltip of the sidebar's forward button.")
    forward.shortcut = ["⌘", "]"]
    forward.onClick = { [weak actions] in actions?.goForward() }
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
    // The row is an island until its phase (adopt-idiomatic-appkit-window
    // D7): it sets its buttons' frames, so those on `IconButton`, which is
    // made to be placed by constraints, keep their autoresizing masks.
    for button in [back, forward, reload] { button.translatesAutoresizingMaskIntoConstraints = true }
    // In the order VoiceOver reads them.
    for view in [hideSidebar, back, forward, reload, more] { addSubview(view) }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  /// Reads what it shows from the model.
  private func update() {
    kind = Self.kind(of: model)
    controls = Self.controls(of: model)
    showsNavigation = model.sidebarShowsNavigation
    let isWindowKey = model.isWindowKey
    // The button's own state, which holds stop under the pointer (design D2);
    // the tab rows' spinners read the tab's `isLoading`.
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
    for button in [hideSidebar, more] { button.isWindowKey = isWindowKey }
    for button in [back, forward, reload] as [IconButton] { button.isWindowKey = isWindowKey }
    let size = kind == .compact ? Metrics.IconButton.small : Metrics.IconButton.regular
    for button in [back, forward] { button.buttonSize = NSSize(width: size, height: size) }
    hideSidebar.isHidden = kind != .full
    back.isHidden = kind == .stripped || !showsNavigation
    forward.isHidden = back.isHidden
    reload.isHidden = kind != .full || !showsNavigation
    more.isHidden = kind != .compact
    needsLayout = true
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

  // MARK: Layout

  override func layout() {
    super.layout()
    let width = bounds.width
    switch kind {
    case .stripped:
      break
    case .compact:
      let size = Metrics.IconButton.small
      let y = max(0, controls.centreY - 14)
      var x = width - Self.trailing - size
      more.frame = onPixels(CGRect(x: x, y: y, width: size, height: size))
      for button in [forward, back] {
        x -= size
        button.frame = onPixels(CGRect(x: x, y: y, width: size, height: size))
      }
    case .full:
      let size = Metrics.IconButton.regular
      let y = max(0, controls.centreY - 16)
      hideSidebar.frame = onPixels(
        CGRect(
          x: Self.hideSidebarX(width: model.sidebar.width, controls: controls), y: y, width: size, height: size))
      var x = width - Self.trailing - size
      for button in [reload, forward, back] as [NSView] {
        button.frame = onPixels(CGRect(x: x, y: y, width: size, height: size))
        x -= size + Self.gap
      }
    }
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }
}
