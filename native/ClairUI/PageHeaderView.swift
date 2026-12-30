// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The toolbar above a page, a split's pane header or the Peek's toolbar, in
/// AppKit: the sidebar's browser controls, moved. Its blank areas move the
/// window and act as a title bar whatever the window dragging preference, and
/// right-clicking them, or the host, offers Copy URL, Show Full URL and Hide
/// Toolbar. Its card pins it across its top; it's as tall as its controls and
/// their insets.
///
/// Three parts in a row: the leading group, the host centred on the card, and
/// the trailing group. Each group is one stack view, which leaves out the
/// controls it has no room for, by their visibility priorities, and takes
/// them back as room comes. As the header narrows:
///
/// 1. the controls `page-toolbar` leaves out go first: the pinned
///    extensions, from the first, and reload with the link icon, which are
///    one arranged view. A group holding any resists clipping at
///    `Priority.optional`, below the host's resistance to being cut;
/// 2. then the host's text is cut with an ellipsis, by the side that has
///    nothing of step 1 left, and once the host has no room it hides. While
///    it's cut, the side cutting it, the one with no room to spare, holds
///    out what step 1 leaves out; the other side keeps its own. They come
///    back one at a time as their group has room for each, with a point to
///    spare beside a cut host;
/// 3. then the rest go, from the host outwards, the outermost last: a group
///    holding only those resists clipping at `Priority.core`, above the
///    host. While one is out, the host is held at no width, so they come
///    back before it does.
///
/// Over a developer mode page it's the developer bar (`developer-mode`):
/// taller, striped, with the URL after the leading group rather than in the
/// middle, so what the controls and the URL don't use is the trailing
/// group's. Step 1 then leaves out the pinned extensions, copy link and the
/// DevTools buttons; the navigation, if it's there, goes in step 3. With no
/// room for the URL, the two groups share the bar as the toolbar's do, half
/// each, so that what goes and comes back in step 3 does it as there.
///
/// It reads the model in `updateConstraints()`, through `PageHeaderState`,
/// which changes only when something it shows does, and sets there what
/// its groups hold.
final class PageHeaderView: TitleBarAreaView {
  /// How long a pane header's controls take to fade in or out, and its host
  /// to slide, as the pane's focus or the pointer comes and goes.
  static var paneFade: CFTimeInterval = 0.15

  /// What gives way as the header narrows, all of it below the panes'
  /// holding priority (`defaultLow`), so a pane keeps its ratio whatever its
  /// header holds, and below `.pageContent`, so a header never widens the
  /// page area or pushes the sidebar. Auto Layout weighs a constraint it
  /// can't hold by its priority times how far it misses, and the host's
  /// width counts twice against one side's room, so the steps are far
  /// apart: a group overflowing by a point weighs more than the host cut
  /// by two.
  enum Priority {
    /// How hard what follows the host in a full URL resists being cut: less
    /// than anything beside it. Cutting it by two points gives each side one,
    /// so twice this is still below `optional`.
    static let urlTail = NSLayoutConstraint.Priority(15)
    /// How hard a group keeps to its controls' width: hardly. A group fills
    /// the room beside the host, and what it doesn't use is no one's.
    static let groupHugging = NSLayoutConstraint.Priority(20)
    /// The developer bar's leading group's, above the trailing one's: the URL
    /// follows its controls.
    static let developerLeadingHugging = NSLayoutConstraint.Priority(40)
    /// Reload with the link icon stretches across its group's slack.
    static let reloadAndLinkHugging = NSLayoutConstraint.Priority(10)
    /// A group's clipping resistance while it holds a control `page-toolbar`
    /// leaves out: those go before the host is cut.
    static let optional = NSLayoutConstraint.Priority(50)
    /// The host's background's padding around its text, which goes first
    /// as the host narrows.
    static let hostPadding = NSLayoutConstraint.Priority(60)
    /// The host's resistance to being cut.
    static let host = NSLayoutConstraint.Priority(100)
    /// A group's clipping resistance once it holds none: its other controls
    /// go only once the host is cut to nothing.
    static let core = NSLayoutConstraint.Priority(240)
  }

  /// The order controls leave a group in, lowest first. The ones
  /// `page-toolbar` leaves out are below `core`; the others go from the host
  /// outwards.
  private enum Visibility {
    /// Reload with the link icon, and the pinned extensions from the first,
    /// the farthest from the site controls: however many are pinned, all
    /// below `core`.
    static let reloadAndLink: Float = 100
    static func pinnedExtension(_ index: Int, of count: Int) -> Float {
      100 + 79 * Float(index) / Float(max(count, 1))
    }
    /// The developer bar's, after the extensions.
    static let developerLink: Float = 180
    static let devTools: Float = 190
    static let core: Float = 200
    /// The leading group, from the host outwards: the lock beside the host
    /// once reload has gone, the link icon without reload, forward, back
    /// and the sidebar toggle.
    static let hostNotSecure: Float = 300
    static let siteInfo: Float = 305
    static let link: Float = 310
    /// The developer bar's reload, in the link icon's place.
    static let developerReload: Float = 310
    static let forward: Float = 320
    static let back: Float = 330
    static let sidebarToggle: Float = 340
    /// The trailing group, from the host outwards: the indicators, the site
    /// controls, the split button and ×.
    static func indicator(_ index: Int) -> Float { 300 + Float(index) }
    static let siteControls: Float = 400
    static let split: Float = 410
    static let close: Float = 420
  }

  let slot: PageHeaderSlot
  private let model: BrowserWindowModel
  /// What the controls ask the window to do: the controller, which is
  /// made after its headers.
  weak var actions: (any WindowActions)?
  /// Whether the system asks for less motion: no fade then.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  let sidebarToggle = IconButton(
    glyph: .symbol("sidebar.left", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)
  let back = HistoryButtonView(
    .back, glyphSize: Metrics.IconButton.toolbarGlyph,
    size: PageHeaderView.buttonSize)
  let forward = HistoryButtonView(
    .forward, glyphSize: Metrics.IconButton.toolbarGlyph,
    size: PageHeaderView.buttonSize)
  let reload = ReloadButtonView(glyphSize: Metrics.IconButton.toolbarGlyph, size: PageHeaderView.buttonSize)
  /// The lock between the link icon and the host, while the page isn't secure.
  let notSecure = NotSecureMark(text: PageHeaderView.notSecureText, placement: .centred)
  /// The same lock beside the host, while reload and the link icon are
  /// left out: the lock stays (`page-toolbar`, "Host in the toolbar").
  let hostNotSecure = NotSecureMark(text: PageHeaderView.notSecureText, placement: .centred)
  let host = PageHeaderHostView()
  let link = CopyURLButton(
    glyphSize: Metrics.IconButton.toolbarLinkGlyph,
    size: NSSize(width: Metrics.PageHeader.linkWidth, height: Metrics.IconButton.toolbarHeight))
  /// A button for each permission indicator a tab can have, in the order
  /// they show; the tab's own show.
  let indicators: [(TabIndicators, IconButton)]
  /// A button for each pinned extension, in pinned order.
  private(set) var extensions: [ToolbarExtensionButton] = []
  let siteControls = IconButton(
    glyph: .symbol(
      "slider.horizontal.2.square", size: Metrics.IconButton.toolbarSiteControlsGlyph, weight: .regular),
    size: PageHeaderView.buttonSize)
  /// Where the site-controls popover hangs, over the site-controls button,
  /// while it's this header's button's and its pane is the focused one, or
  /// its Peek shows. It closes the popover when the button is left out or
  /// the header is hidden or leaves its window.
  private(set) lazy var siteControlsAnchor = PopoverAnchorView.siteControls(
    model: model, actions: { [weak self] in self?.actions },
    wants: { [weak self] in
      guard let self else { return false }
      return Self.presentsSiteControls(model: self.model, slot: self.slot)
    })
  let split = SplitButtonView()
  /// The developer bar's controls: "i" before the URL, and copy link and the
  /// DevTools buttons after it.
  let siteInfo = IconButton(
    glyph: .symbol("info", size: Metrics.IconButton.toolbarGlyph, weight: .bold), size: PageHeaderView.buttonSize)
  let developerLink = CopyURLButton(glyphSize: Metrics.IconButton.toolbarGlyph, size: PageHeaderView.buttonSize)
  let console = PageHeaderView.devToolsButton("apple.terminal")
  let network = PageHeaderView.devToolsButton("globe")
  let inspect = PageHeaderView.devToolsButton("scope")
  let close = IconButton(
    glyph: .symbol("xmark", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)

  static let buttonSize = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight)
  private static let notSecureText = String(
    localized: "Site is not secure", bundle: #bundle,
    comment: "Tooltip of the red open-lock icon in the toolbar, shown when the page isn't served securely.")

  /// The leading group: the sidebar toggle, back, forward, and reload with
  /// the link icon, which stretches to the host; or the lock beside the host.
  private let leadingGroup = HeaderStackView()
  /// Reload at its leading end, the link icon and the lock at its trailing
  /// end, beside the host: one arranged view, so the two leave together.
  private let reloadAndLink = HeaderStackView()
  /// The trailing group: the indicators, the pinned extensions, the site
  /// controls, the split button and ×.
  private let trailingGroup = HeaderStackView()
  /// The developer bar's copy link and its DevTools buttons, each with the
  /// line after it: a group that's left out takes its line along.
  private let developerLinkSlot = HeaderStackView()
  private let devToolsSlot = HeaderStackView()
  /// The developer bar's stripes, behind everything.
  private let stripes = DeveloperBarStripesView()
  /// The site-controls button with its popover's anchor over it, which go
  /// together.
  private let siteControlsSlot = HeaderSlotView()
  /// The host at no width, while a group has left out one of its controls
  /// that `page-toolbar` keeps: those come back before the host does.
  private var hostCollapsed: NSLayoutConstraint!
  /// The host in the header's middle, but in the developer bar.
  private var hostCentred: NSLayoutConstraint!
  /// The host's insets from the header's top and bottom.
  private var hostInsets: [NSLayoutConstraint] = []
  /// Whether the header is laid out as the developer bar, and whether its URL
  /// follows the leading group, as it does while it has room.
  private var isDeveloperLayout = false
  private var hostIsLeading = false
  /// Whether the header last had the developer bar's controls, for the Site
  /// Control Center to close as they come or go.
  private var hadDeveloperBar: Bool?

  /// The developer bar's URL as a field, while it's edited: over the host,
  /// which then takes all the room between the two groups.
  var addressField: DeveloperAddressField? {
    didSet {
      guard addressField !== oldValue else { return }
      oldValue?.removeFromSuperview()
      guard let addressField else { return }
      addSubview(constrained: addressField, positioned: .above, relativeTo: host)
      let padding = Metrics.PageHeader.hostPadding
      // Below what gives way in the header, so the field moves nothing.
      let edges = [
        addressField.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: padding),
        addressField.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -padding),
      ]
      for edge in edges { edge.priority = .init(Priority.reloadAndLinkHugging.rawValue - 1) }
      NSLayoutConstraint.activate(
        edges + [
          addressField.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
          addressField.centerYAnchor.constraint(equalTo: host.centerYAnchor),
        ])
    }
  }

  /// What the header shows, as it last read the model.
  private(set) var state: PageHeaderState?
  /// The pinned extensions it shows, compared by identity: their state isn't
  /// `Equatable`.
  private var extensionActions: [any ClairExtensionAction] = []
  /// The content whose controls show. It's the state's but while a pane
  /// header's controls change with the pane's focus or the pointer, which
  /// they do with a fade, from `contentEffect`.
  private var shownContent: PageHeaderContent?
  /// The controls fading out, which keep their place until they're out,
  /// and how readily their group left each out before.
  private var fadingOut = Set<ObjectIdentifier>()
  private var fadingPriorities: [ObjectIdentifier: Float] = [:]
  /// Which fade is the latest: an earlier one's end leaves its controls be.
  private var fadeGeneration = 0
  /// Each control's visibility priority, as last set.
  private var visibility: [ObjectIdentifier: Float] = [:]
  /// What the groups held and left out as they last laid out, and which
  /// control `page-toolbar` leaves out each has room to take back: until a
  /// group lays out, what it holds doesn't follow the priorities last set.
  private var laidOut = LaidOut()
  /// Whether the host showed its whole text as it last laid out.
  private var hostWasWhole = false
  /// The width a full URL took past the end of its host as it last laid out.
  private var hostSlack: CGFloat = 0
  /// The controls the header shows, by arranged view, with how readily
  /// their group leaves each out, as last set.
  private var wanted: [ObjectIdentifier: Float] = [:]

  /// What the groups held and left out as they last laid out.
  private struct LaidOut: Equatable {
    /// The controls they hold.
    var held = Set<ObjectIdentifier>()
    /// Those they left out for want of room.
    var leftOut = Set<ObjectIdentifier>()
    /// The next control `page-toolbar` leaves out that each group has room
    /// for.
    var fits = Set<ObjectIdentifier>()
    /// The groups with no room to spare: beside a cut host, the side that
    /// cuts it.
    var tight = Set<ObjectIdentifier>()
  }
  /// The controls' frames in the header, as last laid out.
  private var laidOutFrames: [CGRect] = []
  /// Follows the pane's focus and the pointer, for the fade, and closes the
  /// Site Control Center when its pane stops being the focused one.
  private var contentEffect: ModelEffect?
  /// Follows the colour of the page, for the background and its fade.
  private var backgroundEffect: ModelEffect?
  /// The background shown, and the tab it's of.
  private(set) var background = ToolbarBackground.grey
  private var backgroundTab: TabID?
  /// How long the background takes to fade to its page's new colour.
  static let backgroundFade: CFTimeInterval = 0.18
  static let backgroundFadeKey = "background"
  /// The line below the header, over the page, which is its card's and drawn
  /// as the header is, for a light background or a dark one.
  weak var line: NSView? {
    didSet { line?.appearance = appearance }
  }

  init(model: BrowserWindowModel, slot: PageHeaderSlot) {
    self.model = model
    self.slot = slot
    indicators = URLFieldView.indicatorSymbols.map { indicator, symbol, help in
      let button = IconButton(
        glyph: .symbol(symbol, size: Metrics.IconButton.toolbarIndicatorGlyph, weight: .regular),
        size: PageHeaderView.buttonSize)
      button.foreground = .systemRed
      button.help = help
      return (indicator, button)
    }
    super.init(frame: .zero)
    wantsLayer = true
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityEnabled(true)
    onDoubleClick = { [weak self] in self?.actions?.titleBarDoubleClicked() }
    configureControls()
    buildGroups()
    updateBackground()
    contentEffect = ModelEffect { [weak self] in self?.followContent() }
    backgroundEffect = ModelEffect { [weak self] in self?.followBackground() }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: The controls

  private func configureControls() {
    for button in [sidebarToggle, siteControls] { button.shrinksWhole = true }
    sidebarToggle.shortcut = ["⌘", "S"]
    sidebarToggle.onClick = { [weak self] in self?.actions?.toggleSidebar() }
    sidebarToggle.setAccessibilityIdentifier("clair.hideSidebar")
    back.help = String(
      localized: "Go back", bundle: #bundle,
      comment: "Tooltip of the toolbar's back button. Goes to the previous page in the tab's history.")
    back.shortcut = ["⌘", "["]
    back.onClick = { [weak self] in self?.onPane { $0.goBack() } }
    back.onNewTabClick = { [weak self] disposition in self?.onPane { $0.openNearestPage(.back, disposition) } }
    back.makeHistoryMenu = { [weak self] in self?.historyMenu(.back) }
    back.setAccessibilityIdentifier("clair.back")
    forward.help = String(
      localized: "Go forward", bundle: #bundle,
      comment: "Tooltip of the toolbar's forward button. Goes to the next page in the tab's history.")
    forward.shortcut = ["⌘", "]"]
    forward.onClick = { [weak self] in self?.onPane { $0.goForward() } }
    forward.onNewTabClick = { [weak self] disposition in self?.onPane { $0.openNearestPage(.forward, disposition) } }
    forward.makeHistoryMenu = { [weak self] in self?.historyMenu(.forward) }
    forward.setAccessibilityIdentifier("clair.forward")
    reload.onClick = { [weak self] in
      guard let self, let actions = self.actions else { return }
      let pane = self.pane
      if pane.isOther, let paneTabID = pane.tabID {
        actions.reloadOrStop(pane: paneTabID)
      } else {
        actions.reloadOrStop()
      }
    }
    // The focused pane's Reload/Stop timing; an unfocused pane's follows its
    // page.
    reload.onHover = { [weak self] hovering in
      guard let self else { return }
      if !hovering || !self.pane.isOther { self.actions?.reloadButtonHovered(hovering) }
    }
    reload.setAccessibilityIdentifier("clair.reload")
    // The command bar, or in the developer bar a field in the URL's place.
    host.onClick = { [weak self] in
      guard let self else { return }
      let isDeveloper = self.state?.content.isDeveloper == true
      self.onPane { if isDeveloper { $0.editAddress(in: self.slot) } else { $0.editURL() } }
    }
    host.contextMenu = { [weak self] in self?.toolbarMenu() }
    link.help = String(
      localized: "Copy URL", bundle: #bundle,
      comment: "Toolbar button and toolbar context menu item. Copies the page's address.")
    link.shortcut = ["⇧", "⌘", "C"]
    link.onCopy = { [weak self] in self?.copyURL() }
    link.setAccessibilityIdentifier("clair.copyURL")
    siteControls.help = String(
      localized: "Site Control Center", bundle: #bundle,
      comment: """
        Tooltip of the toolbar button that opens the Site Control Center, the page's extensions and site settings.
        """)
    siteControls.onClick = { [weak self] in
      guard let self else { return }
      self.onPane { _ in
        // This button presents it, from the turn it's clicked: the header
        // focused a moment ago never shows it.
        self.model.siteControlsClicked(at: Self.siteControlsPlace(for: self.slot))
      }
    }
    siteControls.setAccessibilityIdentifier("clair.siteControls")
    split.makeMenu = { [weak self] in self?.splitMenu() }
    for (indicator, button) in indicators {
      button.onClick = { [weak self] in self?.onPane { $0.showSiteControls(indicator: indicator) } }
    }
    close.help = String(
      localized: "Close tab", bundle: #bundle,
      comment: "Tooltip of a tab's × button, in the sidebar or a split view. Closes that tab.")
    close.shortcut = ["⌘", "W"]
    close.onClick = { [weak self] in
      guard let self, let paneTabID = self.pane.tabID else { return }
      self.actions?.close(tab: paneTabID)
    }
    close.setAccessibilityIdentifier("clair.closePane")
    configureDeveloperControls()
  }

  private static func devToolsButton(_ symbol: String) -> IconButton {
    IconButton(glyph: .symbol(symbol, size: Metrics.IconButton.toolbarGlyph, weight: .medium), size: buttonSize)
  }

  private func configureDeveloperControls() {
    siteInfo.help = SiteInfoPillView.siteInfo
    siteInfo.onClick = { [weak self] in self?.onPane { $0.showSiteInfo() } }
    siteInfo.setAccessibilityIdentifier("clair.developerSiteInfo")
    developerLink.help = link.help
    developerLink.shortcut = link.shortcut
    developerLink.onCopy = { [weak self] in self?.copyURL() }
    developerLink.setAccessibilityIdentifier("clair.copyURL")
    console.help = String(
      localized: "Console", bundle: #bundle,
      comment: "Tooltip of the developer bar's button that opens the developer tools on their Console panel.")
    console.shortcut = ["⌥", "⌘", "J"]
    console.onClick = { [weak self] in self?.onPane { $0.toggleDevTools(.console) } }
    console.setAccessibilityIdentifier("clair.devToolsConsole")
    network.help = String(
      localized: "Network", bundle: #bundle,
      comment: "Tooltip of the developer bar's button that opens the developer tools on their Network panel.")
    network.onClick = { [weak self] in self?.onPane { $0.toggleDevTools(.network) } }
    network.setAccessibilityIdentifier("clair.devToolsNetwork")
    inspect.help = String(
      localized: "Inspect Element", bundle: #bundle,
      comment: """
        Tooltip of the developer bar's button that opens the developer tools to pick an element of the page and look \
        at its code.
        """)
    inspect.shortcut = ["⌥", "⌘", "C"]
    inspect.onClick = { [weak self] in self?.onPane { $0.toggleDevTools(.inspect) } }
    inspect.setAccessibilityIdentifier("clair.devToolsInspect")
  }

  /// The pane's tab while split, and whether the pane isn't the focused
  /// one, as the model has them now: what the header shows may be a turn
  /// behind, and a click acts on the pane as it is.
  private var pane: (tabID: TabID?, isOther: Bool) {
    guard case .pane(let index) = slot, let split = model.shownSplit else { return (nil, false) }
    return (split.paneIDs[index], split.focusedIndex != index)
  }

  /// Runs `action` on the pane's tab: the pane is focused first, and the
  /// bubble it opens attaches to the header, not the sidebar.
  private func onPane(_ action: (any WindowActions) -> Void) {
    guard let actions else { return }
    let pane = self.pane
    if pane.isOther, let paneTabID = pane.tabID { actions.focusPane(paneTabID) }
    model.usedSidebarControls = false
    action(actions)
  }

  /// The pane's history menu, which focuses it first so the menu and what
  /// it navigates are the pane's.
  private func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder? {
    onPane { _ in }
    return actions?.historyMenu(direction)
  }

  /// Copies the URL of the pane's tab, or the active tab's.
  private func copyURL() {
    if let paneTabID = pane.tabID { actions?.copyURL(of: paneTabID) } else { actions?.copyURL() }
  }

  /// The split button's menu, made as it opens: Split with Tab on a single
  /// page, the pane's moves in a split.
  private func splitMenu() -> NSMenu {
    let pane = self.pane
    let paneTabID = pane.tabID
    let tabID = paneTabID ?? model.tab(inHeader: slot)?.tabID ?? ClairTabIDNone
    let entries =
      paneTabID != nil
      ? SplitLogic.paneMenu(isLeading: slot == .pane(0))
      : SplitLogic.singlePageMenu(shown: tabID, today: model.tabs)
    let favicons = Dictionary(model.allTabs.map { ($0.tabID, $0) }, uniquingKeysWith: { first, _ in first })
    let isOtherPane = pane.isOther
    return SplitButtonView.menu(entries, icon: { favicons[$0]?.favicon }) { [weak self] entry in
      guard let actions = self?.actions else { return }
      if isOtherPane { actions.focusPane(tabID) }
      switch entry {
      case .tab(let other, _): actions.split(tab: tabID, with: other, side: .trailing)
      case .newTab: actions.splitWithNewTab(tabID)
      case .moveLeft, .moveRight: actions.swapSplit(of: tabID)
      case .separateTabs: actions.separateSplit(of: tabID)
      case .closeThisTab: actions.close(tab: tabID)
      case .heading, .separator: break
      }
    }
  }

  /// Whether the header's site-controls button shows the popover: it's this
  /// button's, and its pane is the focused one, or its Peek shows.
  static func presentsSiteControls(model: BrowserWindowModel, slot: PageHeaderSlot) -> Bool {
    guard model.siteControlsPopover != nil, model.siteControlsPopoverPlace == siteControlsPlace(for: slot) else {
      return false
    }
    return holdsSiteControls(model: model, slot: slot)
  }

  static func siteControlsPlace(for slot: PageHeaderSlot) -> SiteControlsPopoverPlace {
    switch slot {
    case .pane(let index): .pane(index)
    case .peek: .peek
    }
  }

  /// Whether the header in `slot` is the one whose button may show it: the
  /// focused pane's, or the Peek's while it shows.
  private static func holdsSiteControls(model: BrowserWindowModel, slot: PageHeaderSlot) -> Bool {
    switch slot {
    case .pane(let index): (model.shownSplit?.focusedIndex ?? 0) == index
    case .peek: model.shownPeek != nil
    }
  }

  // MARK: The groups

  /// Builds the three parts and their constraints, once.
  private func buildGroups() {
    let margin = Metrics.PageHeader.margin
    let inset = Metrics.PageHeader.verticalInset
    for group in [leadingGroup, trailingGroup] {
      group.spacing = Metrics.PageHeader.spacing
      group.setHuggingPriority(Priority.groupHugging, for: .horizontal)
      group.onLayout = { [weak self] in self?.groupsDidLayout() }
    }
    // The margins are the header's, not the groups' insets, which an empty
    // group keeps as its least width: in a header narrower than both, they
    // give way.
    leadingGroup.edgeInsets = NSEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
    trailingGroup.edgeInsets = NSEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
    // Reload with the link icon stretches to the host: its own hugging is
    // below its group's, which pulls its last view to the group's end.
    reloadAndLink.spacing = Metrics.PageHeader.notSecureGap
    reloadAndLink.setHuggingPriority(Priority.reloadAndLinkHugging, for: .horizontal)
    reloadAndLink.onLayout = { [weak self] in self?.controlsDidLayout() }
    reloadAndLink.setViews([reload], in: .leading)
    reloadAndLink.setViews([link, notSecure], in: .trailing)
    reloadAndLink.setCustomSpacing(Metrics.PageHeader.spacing, after: reload)
    siteControlsSlot.addSubview(constrained: siteControls)
    siteControlsSlot.addSubview(constrained: siteControlsAnchor)
    for (slot, buttons) in [(developerLinkSlot, [developerLink]), (devToolsSlot, [console, network, inspect])] {
      slot.spacing = Metrics.PageHeader.spacing
      slot.setViews(buttons + [DeveloperBarLineView()], in: .leading)
      slot.onLayout = { [weak self] in self?.controlsDidLayout() }
    }
    stripes.isHidden = true
    addSubview(constrained: stripes)
    leadingGroup.setViews([sidebarToggle, back, forward, reloadAndLink, siteInfo], in: .leading)
    leadingGroup.setViews([hostNotSecure], in: .trailing)
    trailingGroup.setViews(
      [developerLinkSlot, devToolsSlot] + indicators.map(\.1) + [siteControlsSlot, split, close], in: .trailing)
    for view in [leadingGroup, host, trailingGroup] as [NSView] { addSubview(constrained: view) }
    hostCollapsed = host.widthAnchor.constraint(equalToConstant: 0)
    hostCentred = host.centerXAnchor.constraint(equalTo: centerXAnchor)
    hostInsets = [
      host.topAnchor.constraint(equalTo: topAnchor, constant: inset),
      bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: inset),
    ]
    let leadingMargin = leadingGroup.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin)
    let trailingMargin = trailingAnchor.constraint(equalTo: trailingGroup.trailingAnchor, constant: margin)
    for constraint in [leadingMargin, trailingMargin] {
      constraint.priority = .init(NSLayoutConstraint.Priority.required.rawValue - 1)
    }
    NSLayoutConstraint.activate(PageCardView.pin(stripes, to: self) + hostInsets)
    NSLayoutConstraint.activate(
      PageCardView.pin(siteControls, to: siteControlsSlot) + PageCardView.pin(siteControlsAnchor, to: siteControls) + [
        leadingMargin, trailingMargin,
        leadingGroup.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
        trailingGroup.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
        leadingGroup.trailingAnchor.constraint(equalTo: host.leadingAnchor),
        trailingGroup.leadingAnchor.constraint(equalTo: host.trailingAnchor),
        hostCentred,
        // A group or the host at no width rather than less: in a header
        // narrower than its margins, everything has gone.
        host.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
        leadingGroup.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
        trailingGroup.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
      ]
        + [leadingGroup, trailingGroup].flatMap { group in
          [group.topAnchor.constraint(equalTo: topAnchor), group.bottomAnchor.constraint(equalTo: bottomAnchor)]
        })
    // Nothing shows before the model is read.
    for (view, group) in arranged { setVisibility(0, of: view, in: group) }
    for view in fadeable { view.alphaValue = 0 }
  }

  /// Each group's arranged views, the extensions' included.
  private var arranged: [(NSView, NSStackView)] {
    leadingGroup.arrangedSubviews.map { ($0, leadingGroup) } + trailingGroup.arrangedSubviews.map { ($0, trailingGroup) }
  }

  /// Lays the header out as the developer bar, or as the toolbar.
  private func setDeveloperLayout(_ isDeveloper: Bool) {
    guard isDeveloper != isDeveloperLayout else { return }
    isDeveloperLayout = isDeveloper
    let inset = isDeveloper ? Metrics.DeveloperBar.verticalInset : Metrics.PageHeader.verticalInset
    for group in [leadingGroup, trailingGroup] {
      group.edgeInsets = NSEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
    }
    for constraint in hostInsets { constraint.constant = inset }
  }

  /// Puts the host after the leading group, or in the header's middle.
  private func setHostLeading(_ isLeading: Bool) {
    guard isLeading != hostIsLeading else { return }
    hostIsLeading = isLeading
    hostCentred.isActive = !isLeading
    leadingGroup.setHuggingPriority(
      isLeading ? Priority.developerLeadingHugging : Priority.groupHugging, for: .horizontal)
    // Reload alone, with nothing to stretch to.
    reloadAndLink.setHuggingPriority(
      isLeading ? Priority.developerLeadingHugging : Priority.reloadAndLinkHugging, for: .horizontal)
  }

  /// The controls a pane header's fade shows and hides.
  private var fadeable: [NSView] {
    [reload] + indicators.map(\.1) + extensions + [siteControlsSlot, split]
  }

  /// The controls `content` shows for `state`, by their arranged view, with
  /// their visibility priority; reload is in `reloadAndLink`'s.
  private func arrangement(_ content: PageHeaderContent, _ state: PageHeaderState) -> [ObjectIdentifier: Float] {
    var priorities: [ObjectIdentifier: Float] = [:]
    func add(_ view: NSView, _ priority: Float, if shows: Bool = true) {
      if shows { priorities[ObjectIdentifier(view)] = priority }
    }
    add(sidebarToggle, Visibility.sidebarToggle, if: content.showsSidebarToggle)
    add(back, Visibility.back, if: content.showsBackAndForward)
    add(forward, Visibility.forward, if: content.showsBackAndForward)
    add(reload, Visibility.reloadAndLink, if: content.showsReload)
    if content.isDeveloper {
      add(reloadAndLink, Visibility.developerReload, if: content.showsReload)
      add(siteInfo, Visibility.siteInfo)
      add(developerLinkSlot, Visibility.developerLink)
      add(devToolsSlot, Visibility.devTools)
    } else if content.showsReload {
      add(reloadAndLink, Visibility.reloadAndLink)
    } else {
      add(reloadAndLink, Visibility.link, if: !state.isPlaceholder)
    }
    for (index, (_, button)) in indicators.filter({ state.indicators.contains($0.0) }).enumerated() {
      add(button, Visibility.indicator(index), if: content.showsIndicators)
    }
    for (index, button) in extensions.enumerated() {
      add(button, Visibility.pinnedExtension(index, of: extensions.count), if: content.showsExtensions)
    }
    add(siteControlsSlot, Visibility.siteControls, if: content.showsSiteControls)
    add(split, Visibility.split, if: content.showsSplitButton)
    add(close, Visibility.close, if: content.showsClose && state.paneTabID != nil)
    return priorities
  }

  /// Sets what each group holds and how readily it leaves it out, from the
  /// content shown and what the groups have left out so far. Run as the
  /// model's state is read, and again whenever a group leaves a control out
  /// or takes one back, which it does as it lays out.
  private func applyArrangement() {
    guard let state, let content = shownContent else { return }
    let wanted = arrangement(content, state)
    self.wanted = wanted
    let laidOut = self.laidOut
    func base(_ view: NSView) -> Float? {
      let id = ObjectIdentifier(view)
      // Fading out: kept where it was until it's out.
      return wanted[id] ?? (fadingOut.contains(id) ? fadingPriorities[id] : nil)
    }
    func isLeftOut(_ view: NSView, _ priority: Float?) -> Bool {
      (priority ?? 0) >= Visibility.core && laidOut.leftOut.contains(ObjectIdentifier(view))
    }
    // A group that left out a control `page-toolbar` keeps has the host at
    // no width, so the control comes back before the host does.
    var collapsed = arranged.contains { view, _ in view !== hostNotSecure && isLeftOut(view, base(view)) }
    // Those `page-toolbar` leaves out are out on the side that cuts the
    // host, the one with no room to spare, and come back one at a time as
    // their group has room for each: a group takes a control back where its
    // clipping resistance lets it, and for the controls `page-toolbar` keeps
    // that's at the host's cost. The other side keeps its own.
    func mayHold(_ view: NSView, in group: NSStackView) -> Bool {
      let id = ObjectIdentifier(view)
      let cutsHost = !hostWasWhole && laidOut.tight.contains(ObjectIdentifier(group))
      return !collapsed && !cutsHost && (laidOut.held.contains(id) || laidOut.fits.contains(id))
    }
    // The lock beside the host while reload and the link icon are out, and
    // not once they're coming back, which they do in its place.
    let pair = wanted[ObjectIdentifier(reloadAndLink)]
    let pairShows =
      pair.map {
        $0 < Visibility.core
          ? mayHold(reloadAndLink, in: leadingGroup) : laidOut.held.contains(ObjectIdentifier(reloadAndLink))
      }
      ?? false
    let hostLock: Float? = !pairShows && state.showsNotSecure ? Visibility.hostNotSecure : nil
    if isLeftOut(hostNotSecure, hostLock) { collapsed = true }
    for (view, group) in arranged {
      var priority = (view === hostNotSecure ? hostLock : base(view)) ?? 0
      if priority > 0, priority < Visibility.core, !mayHold(view, in: group) { priority = 0 }
      setVisibility(priority, of: view, in: group)
    }
    reload.isHidden = base(reload) == nil
    notSecure.isHidden = !state.showsNotSecure
    link.isHidden = state.isPlaceholder || content.isDeveloper
    for group in [leadingGroup, trailingGroup] {
      // While it holds one: one it's taking back is held to its room.
      let holdsOptional = group.arrangedSubviews.contains { view in
        let priority = visibility[ObjectIdentifier(view)] ?? 0
        return priority > 0 && priority < Visibility.core && laidOut.held.contains(ObjectIdentifier(view))
      }
      let clipping = holdsOptional ? Priority.optional : Priority.core
      if group.clippingResistancePriority(for: .horizontal) != clipping {
        group.setClippingResistancePriority(clipping, for: .horizontal)
      }
    }
    if hostCollapsed.isActive != collapsed { hostCollapsed.isActive = collapsed }
    setHostLeading(isDeveloperLayout && !collapsed && !host.isHidden)
    for view in fadeable {
      // A button that's off stays dimmed.
      let shown = (view as? IconButton)?.restingOpacity ?? 1
      let alpha: CGFloat = wanted[ObjectIdentifier(view)] != nil ? shown : 0
      if view.alphaValue != alpha { view.alphaValue = alpha }
    }
  }

  private func setVisibility(_ priority: Float, of view: NSView, in group: NSStackView) {
    let id = ObjectIdentifier(view)
    guard visibility[id] != priority else { return }
    visibility[id] = priority
    group.setVisibilityPriority(.init(priority), for: view)
  }

  /// Called as each group lays its controls out, which is when it leaves
  /// out those it has no room for and takes back those it has: the
  /// arrangement follows in the next constraints pass.
  private func groupsDidLayout() {
    var laidOut = LaidOut()
    for group in [leadingGroup, trailingGroup] {
      let detached = Set(group.detachedViews.map(ObjectIdentifier.init))
      var held: [NSView] = []
      for view in group.arrangedSubviews {
        let id = ObjectIdentifier(view)
        if !detached.contains(id) {
          held.append(view)
          laidOut.held.insert(id)
        } else if (visibility[id] ?? 0) > 0 {
          laidOut.leftOut.insert(id)
        }
      }
      // The room it doesn't use, and the next control `page-toolbar` leaves
      // out to come back to it: the one it would leave out last.
      let spacing = group.spacing
      // By the least widths: reload with the link icon stretches over what
      // its group doesn't use.
      let used = held.reduce(0) { $0 + $1.fittingSize.width } + spacing * CGFloat(max(0, held.count - 1))
      // What follows the host in a full URL gives its room up, to both sides
      // alike, or in the developer bar to the trailing one.
      let slack = hostIsLeading ? (group === trailingGroup ? hostSlack : 0) : hostSlack / 2
      var room = group.bounds.width - used + slack
      // Within a point: a pixel or two on the screen.
      if room < 1 { laidOut.tight.insert(ObjectIdentifier(group)) }
      let next = group.arrangedSubviews
        .filter { view in
          let id = ObjectIdentifier(view)
          let priority = wanted[id] ?? 0
          return priority > 0 && priority < Visibility.core && !laidOut.held.contains(id)
        }
        .max { (wanted[ObjectIdentifier($0)] ?? 0) < (wanted[ObjectIdentifier($1)] ?? 0) }
      if let next {
        // Its least width, to decide whether it comes back, not to size it.
        // Reload with the link icon takes the place of the lock beside the
        // host.
        if next === reloadAndLink, laidOut.held.contains(ObjectIdentifier(hostNotSecure)) {
          room += hostNotSecure.frame.width + spacing
        }
        // Beside a cut host, with a point to spare, so it doesn't leave the
        // group with none and leave again.
        let spare: CGFloat = hostWasWhole ? 0 : 1
        if room >= next.fittingSize.width + (held.isEmpty ? 0 : spacing) + spare {
          laidOut.fits.insert(ObjectIdentifier(next))
        }
      }
    }
    if laidOut != self.laidOut {
      self.laidOut = laidOut
      needsUpdateConstraints = true
    }
    controlsDidLayout()
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    needsUpdateConstraints = true
  }

  /// Reads what the header shows from the model, which AppKit runs again
  /// when what it read changes, and sets what its groups hold: here
  /// rather than in `layout()`, since a group whose views change during a
  /// layout pass can be left holding views it hasn't placed. Also runs as
  /// the groups leave a control out or take one back.
  override func updateConstraints() {
    let state = PageHeaderState(model: model, slot: slot)
    let actions = model.pinnedExtensionActions
    // A pane header's controls follow the pane's focus and the pointer with
    // a fade, which `contentEffect` starts a turn later; any other change
    // shows at once.
    if shownContent != state.content, !(shownContent.map { isFocusChange(from: $0, to: state) } ?? false) {
      let takesOver = state.content.isDeveloper || shownContent?.isDeveloper == true
      shownContent = state.content
      fadingOut = []
      fadingPriorities = [:]
      if takesOver { holdEverything(state, actions) }
    }
    show(state, actions)
    super.updateConstraints()
  }

  /// Starts from every control in place, as the developer bar takes over from
  /// the toolbar or gives it back: those with no room are left out as the
  /// groups lay out, in one pass, where they'd come one at a time.
  private func holdEverything(_ state: PageHeaderState, _ actions: [any ClairExtensionAction]) {
    showExtensions(actions, isWindowKey: state.isWindowKey)
    extensionActions = actions
    laidOut = LaidOut(held: Set(arrangement(state.content, state).keys))
    hostWasWhole = true
  }

  override func layout() {
    super.layout()
    // No room for its text, no host: a text field draws its whole text in
    // no width.
    let hidesHost = host.frame.width < 2 * Metrics.PageHeader.hostPadding + 1
    if host.isHidden != hidesHost {
      host.isHidden = hidesHost
      if isDeveloperLayout { needsUpdateConstraints = true }
    }
    // Whole to within a point, a pixel or two on the screen.
    let isWhole = !hidesHost && host.frame.width >= host.wholeWidth - 1
    if isWhole != hostWasWhole {
      hostWasWhole = isWhole
      needsUpdateConstraints = true
    }
    // A full URL takes up a change of width by itself: the groups beside it
    // keep theirs and don't lay out, but the room they could have changes.
    let slack = max(0, host.frame.width - host.wholeWidth)
    if slack != hostSlack {
      hostSlack = slack
      groupsDidLayout()
    }
    controlsDidLayout()
  }

  /// Whether going from `content` to `state`'s is a pane header's controls
  /// changing with its pane's focus or the pointer, in the same split.
  private func isFocusChange(from content: PageHeaderContent, to state: PageHeaderState) -> Bool {
    content.isExpansion(of: state.content) && self.state?.paneIDs == state.paneIDs
  }

  /// Shows `state` and the pinned extensions, changing only what changed.
  private func show(_ state: PageHeaderState, _ actions: [any ClairExtensionAction]) {
    let sameActions =
      actions.count == extensionActions.count && zip(actions, extensionActions).allSatisfy { $0 === $1 }
    if state != self.state {
      setAccessibilityIdentifier(state.content.identifier)
      setAccessibilityLabel(state.content.label)
      // Clair keeps the toggle first, with the sidebar shown or hidden, as
      // Dia does (docs/reference/dia.md).
      sidebarToggle.help =
        state.isSidebarHidden
        ? String(
          localized: "Show sidebar", bundle: #bundle,
          comment: "Tooltip of the toolbar button that shows the hidden sidebar.")
        : String(
          localized: "Hide sidebar", bundle: #bundle,
          comment: "Tooltip of the toolbar button that hides the sidebar.")
      back.isEnabled = state.canGoBack
      forward.isEnabled = state.canGoForward
      reload.isEnabled = state.canReload
      reload.isLoading = state.isLoading
      reload.help =
        state.isLoading
        ? String(
          localized: "Stop loading this page", bundle: #bundle,
          comment: "Tooltip of the toolbar's Stop button, shown while the page loads.")
        : String(localized: "Reload this page", bundle: #bundle, comment: "Tooltip of the toolbar's Reload button.")
      reload.shortcut = state.isLoading ? ["esc"] : ["⌘", "R"]
      siteControls.isEnabled = state.hasTab
      // With no tab, there's none to split.
      split.isEnabled = state.hasTab
      // A click while the Site Control Center is open only closes it: the
      // transient popover takes the press, and no button may open it again.
      siteControls.ignoresClicks = state.isSiteControlCenterOpen
      siteControls.isOpen = Self.presentsSiteControls(model: model, slot: slot)
      for button in [
        sidebarToggle, back, forward, reload, link, siteInfo, developerLink, console, network, inspect, siteControls,
        split, close,
      ] as [IconButton] {
        button.isWindowKey = state.isWindowKey
      }
      for (_, button) in indicators { button.isWindowKey = state.isWindowKey }
      host.show(
        state.address, isPlaceholder: state.isPlaceholder, fullURL: state.fullURL,
        isDeveloper: state.content.isDeveloper)
      host.isEditing = state.isEditingAddress
      setDeveloperLayout(state.content.isDeveloper)
    }
    if !sameActions || state.isWindowKey != self.state?.isWindowKey {
      showExtensions(actions, isWindowKey: state.isWindowKey)
      extensionActions = actions
    }
    self.state = state
    applyArrangement()
  }

  /// Shows a button for each pinned extension, keeping each one's: a button
  /// taken out of its window, even for a moment, loses the press it's
  /// tracking.
  private func showExtensions(_ actions: [any ClairExtensionAction], isWindowKey: Bool) {
    var kept: [String: ToolbarExtensionButton] = [:]
    for button in extensions { kept[button.extensionID] = button }
    var shown: [ToolbarExtensionButton] = []
    for action in actions {
      let id = action.extensionID
      let button = kept.removeValue(forKey: id) ?? ToolbarExtensionButton(extensionID: id)
      button.isWindowKey = isWindowKey
      button.run = { [weak self] in self?.onPane { $0.runExtension(id, pinned: true) } }
      button.contextMenu = { [weak self] in
        guard let self, let menu = self.actions?.contextMenu(forExtension: id) else { return nil }
        menu.followWindow(of: self)
        return menu
      }
      button.show(action)
      shown.append(button)
    }
    let order = shown.map(ObjectIdentifier.init)
    if order != extensions.map(ObjectIdentifier.init) {
      for button in extensions {
        trailingGroup.removeView(button)
        visibility[ObjectIdentifier(button)] = nil
      }
      for button in shown {
        // After the indicators, before the site controls; left out until the
        // arrangement places it.
        let first = trailingGroup.views(in: .trailing).firstIndex(of: siteControlsSlot) ?? 0
        trailingGroup.insertView(button, at: first, in: .trailing)
        if !extensions.contains(button) { button.alphaValue = 0 }
        setVisibility(0, of: button, in: trailingGroup)
      }
    }
    extensions = shown
  }

  /// The pane's focus and the pointer, as `PageHeaderContent` reads them: a
  /// change fades the pane header's controls in and out. Also closes the
  /// site-controls popover when its pane stops being the focused one, or its
  /// Peek goes; nothing hands it over. The Site Control Center goes too as the
  /// developer bar takes the header's place, or gives it back, though the
  /// button is the same view: the message about protected media is its page's,
  /// and may come as the tab arrives there.
  private func followContent() {
    let content = PageHeaderState.content(model: model, slot: slot)
    let paneIDs = model.shownSplit?.paneIDs
    if model.siteControlsPopover != nil, model.siteControlsPopoverPlace == Self.siteControlsPlace(for: slot),
      !Self.holdsSiteControls(model: model, slot: slot)
    {
      model.siteControlsPopover = nil
    }
    if let hadDeveloperBar, hadDeveloperBar != content.isDeveloper, model.siteControlsPopover == .controlCenter,
      model.siteControlsPopoverPlace == Self.siteControlsPlace(for: slot)
    {
      model.siteControlsPopover = nil
    }
    hadDeveloperBar = content.isDeveloper
    ModelEffect.untracked { [weak self] in self?.fade(to: content, paneIDs: paneIDs) }
  }

  /// Fades the controls of the content shown out and those of `content` in,
  /// sliding those that stay, or shows `content` at once where nothing
  /// animates: a window out of sight, or Reduce Motion.
  private func fade(to content: PageHeaderContent, paneIDs: [TabID]?) {
    guard let shown = shownContent, shown.isExpansion(of: content), let state, state.paneIDs == paneIDs else {
      return
    }
    var next = state
    next.content = content
    let going = Set(arrangement(shown, state).keys).subtracting(arrangement(content, next).keys)
    let animates = window?.isVisible == true && !reducesMotion()
    guard animates else {
      shownContent = content
      fadingOut = []
      fadingPriorities = [:]
      needsUpdateConstraints = true
      return
    }
    fadeGeneration += 1
    let generation = fadeGeneration
    let coming = arrangement(content, next)
    // Those their group left out.
    let detached = Set((leadingGroup.detachedViews + trailingGroup.detachedViews).map(ObjectIdentifier.init))
    let returning = fadeable.filter { detached.contains(ObjectIdentifier($0)) }
    fadingPriorities.merge(arrangement(shown, state)) { _, new in new }
    WindowMotion.run({ context in
      context.duration = Self.paneFade
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      context.allowsImplicitAnimation = true
      self.fadingOut = self.fadingOut.union(going).subtracting(coming.keys)
      self.shownContent = content
      self.needsUpdateConstraints = true
      self.layoutSubtreeIfNeeded()
      // Those their group takes back only fade in where they belong: from
      // where it left them, they'd slide there.
      for view in returning { Self.stopMoving(view) }
    }) { [weak self] in
      guard let self, generation == self.fadeGeneration else { return }
      // Left out once out, unless another change came meanwhile.
      self.fadingOut = []
      self.fadingPriorities = [:]
      self.needsUpdateConstraints = true
    }
  }

  /// Stops `view` and what it holds moving or growing to their frames,
  /// which leaves their fade.
  private static func stopMoving(_ view: NSView) {
    for key in ["position", "bounds"] { view.layer?.removeAnimation(forKey: key) }
    for subview in view.subviews { stopMoving(subview) }
  }

  /// Whether `control` shows: in the window, not left out, which hides it,
  /// and not fading out, itself or what holds it in the header.
  func isShown(_ control: NSView) -> Bool {
    guard control.window != nil, !control.isHiddenOrHasHiddenAncestor else { return false }
    var view: NSView? = control
    while let current = view, current !== self {
      if current.alphaValue == 0 { return false }
      view = current.superview
    }
    return true
  }

  /// Called as each group lays its controls out. A control that moved while
  /// it showed, as the host does when its text changes, takes the press
  /// where it is now, not the window server's drag of the title bar, once
  /// AppKit works out again where the title bar's controls are.
  private func controlsDidLayout() {
    let controls: [NSView] =
      [
        sidebarToggle, back, forward, reload, siteInfo, notSecure, link, hostNotSecure, host, developerLink, console,
        network, inspect,
      ] + indicators.map(\.1) + extensions + [siteControls, split, close]
    let frames = controls.map { isShown($0) ? $0.convert($0.bounds, to: self) : .zero }
    guard frames != laidOutFrames else { return }
    laidOutFrames = frames
    host.refreshWindowDragArea()
  }

  // MARK: Control frames

  /// The frames of the controls Chromium's bubbles hang from, in the
  /// window's coordinates: the site controls, the developer bar's site info
  /// button, each indicator and each extension shown. The window asks the
  /// focused pane's header, or the Peek's, when it needs an anchor, so the
  /// header lays itself out first, which reads the model as it is.
  func controlFrames() -> [AnchorControl: CGRect] {
    if let window { window.layoutIfNeeded() } else { layoutSubtreeIfNeeded() }
    var frames: [AnchorControl: CGRect] = [:]
    func add(_ view: NSView, as control: AnchorControl) {
      if isShown(view) { frames[control] = view.convert(view.bounds, to: nil) }
    }
    add(siteControls, as: .siteControls)
    add(siteInfo, as: .siteInfo)
    for (indicator, button) in indicators { add(button, as: .indicator(indicator.rawValue)) }
    for button in extensions { add(button, as: .extensionAction(button.extensionID)) }
    return frames
  }

  // MARK: The mouse

  /// A press on a not-secure lock is the header's: it moves the window.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    if let hit, [notSecure, hostNotSecure].contains(where: { hit === $0 || hit.isDescendant(of: $0) }),
      pressBeingHandled(at: point) != nil
    {
      return self
    }
    return hit
  }

  /// A press on a blank part of the other pane's header focuses the pane,
  /// then moves the window as any (split-view). A Control-click opens the
  /// header's menu.
  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
      return
    }
    let pane = self.pane
    if pane.isOther, let paneTabID = pane.tabID { actions?.focusPane(paneTabID) }
    super.mouseDown(with: event)
  }

  /// A middle click does nothing, rather than reach what's behind.
  override func otherMouseDown(with event: NSEvent) {}
  override func otherMouseUp(with event: NSEvent) {}

  /// The toolbar's menu, over a blank part, a disabled button or the host. A right click on an enabled button, which passes it on, and on
  /// the not-secure lock does nothing.
  override func menu(for event: NSEvent) -> NSMenu? {
    let point = convert(event.locationInWindow, from: nil)
    for mark in [notSecure, hostNotSecure] where isShown(mark) && mark.convert(mark.bounds, to: self).contains(point) {
      return nil
    }
    if let superview, let control = super.hitTest(convert(point, to: superview)) as? NSControl,
      !(control is PageHeaderHostView)
    {
      return nil
    }
    return toolbarMenu()
  }

  /// The toolbar's menu: Copy URL, Show Full URL and Hide Toolbar, as in Arc;
  /// or the developer bar's, whose URL and place those last two don't change:
  /// Copy URL and Turn Off Developer Mode for This Site.
  private func toolbarMenu() -> NSMenu {
    let paneTabID = pane.tabID
    let isDeveloper = state?.content.isDeveloper == true
    var items = Self.menuItems(
      canCopy: state?.isPlaceholder == false, showsToolbar: model.showsToolbar && !isDeveloper,
      showsFullURL: model.showsFullURL,
      copy: { [weak self] in
        if let paneTabID { self?.actions?.copyURL(of: paneTabID) } else { self?.actions?.copyURL() }
      },
      setFullURL: { [weak self] in self?.actions?.setFullURLShown($0) },
      hide: { [weak self] in self?.actions?.setToolbarShown(false) })
    if isDeveloper {
      let url = model.tab(inHeader: slot)?.url
      items.append(
        .action(DeveloperModeMenuTarget.title(isOn: true)) { [weak self] in
          self?.model.developerMode.setOn(false, for: url)
        })
    }
    let menu = MenuBuilder.menu(items)
    menu.followWindow(of: self)
    return menu
  }

  /// Copy URL when there's one to copy, and Show Full URL and Hide Toolbar
  /// only while the toolbar preference is on: a split's pane headers show with
  /// it off, and neither would do anything to them.
  static func menuItems(
    canCopy: Bool, showsToolbar: Bool, showsFullURL: Bool, copy: @escaping () -> Void,
    setFullURL: @escaping (Bool) -> Void, hide: @escaping () -> Void
  ) -> [MenuBuilder.Entry] {
    var items: [MenuBuilder.Entry] = []
    if canCopy {
      items.append(
        .action(
          String(
            localized: "Copy URL", bundle: #bundle,
            comment: "Toolbar button and toolbar context menu item. Copies the page's address."),
          copy))
    }
    if showsToolbar {
      if !items.isEmpty { items.append(.separator) }
      items.append(.action(ToolbarPreference.fullURLMenuTitle(isOn: showsFullURL), { setFullURL(!showsFullURL) }))
      items.append(.action(ToolbarPreference.menuTitle(isOn: true), hide))
    }
    return items
  }

  // MARK: Accessibility

  /// Its controls in the order VoiceOver reads them, which is the order
  /// they were in before the groups: the host before its link icon, and the
  /// Site Control Center's anchor, which lists the popover while it shows,
  /// after its button. A group hides what it leaves out.
  override func accessibilityChildren() -> [Any]? {
    let controls: [NSView] =
      [
        sidebarToggle, back, forward, reload, siteInfo, notSecure, hostNotSecure, addressField ?? host, link,
        developerLink, console, network, inspect,
      ] + indicators.map(\.1) + extensions + [siteControls, siteControlsAnchor, split, close]
    let shown = controls.filter { $0.window != nil && !$0.isHiddenOrHasHiddenAncestor }
    // A field's element is its cell.
    return shown.compactMap { $0 === addressField ? addressField?.cell : $0.isAccessibilityElement() ? $0 : nil }
  }

  // MARK: Appearance

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBackground()
  }

  /// The page's colour, as the model has it.
  private func followBackground() {
    let tab = model.tab(inHeader: slot)
    // A Peek has its toolbar over a developer mode page too.
    let background = slot == .peek ? model.toolbarBackground(of: tab) : model.headerBackground(of: tab)
    let tabID = tab?.tabID
    ModelEffect.untracked { [weak self] in self?.show(background, of: tabID) }
  }

  /// Shows `background`, with the header's controls light or dark to suit it,
  /// which every colour in the header follows through its appearance. It fades
  /// from the one before when both are the same tab's, or changes at once, as
  /// it does with the developer bar, whose stripes come and go with it.
  private func show(_ background: ToolbarBackground, of tabID: TabID?) {
    let isSameTab =
      tabID != nil && tabID == backgroundTab && background != .developer && self.background != .developer
    backgroundTab = tabID
    // Another tab's ends a fade even in the same colour.
    if !isSameTab { layer?.removeAnimation(forKey: Self.backgroundFadeKey) }
    guard background != self.background else { return }
    let old = layer?.presentation()?.backgroundColor ?? layer?.backgroundColor
    self.background = background
    appearance = background.appearance
    line?.appearance = appearance
    stripes.isHidden = background != .developer
    updateBackground()
    guard isSameTab, window?.isVisible == true, !reducesMotion() else {
      layer?.removeAnimation(forKey: Self.backgroundFadeKey)
      return
    }
    let fade = CABasicAnimation(keyPath: "backgroundColor")
    fade.fromValue = old
    fade.toValue = layer?.backgroundColor
    fade.duration = Self.backgroundFade
    fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    layer?.add(fade, forKey: Self.backgroundFadeKey)
  }

  private func updateBackground() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer?.backgroundColor = background.color.cgColor
      CATransaction.commit()
    }
  }
}

/// One of a page header's groups: a row of controls that leaves out those it
/// has no room for. A press on its blank part is the header's, which moves
/// the window, focuses its pane and offers its menu.
final class HeaderStackView: NSStackView {
  /// Called after it lays its controls out.
  var onLayout: () -> Void = {}

  init() {
    super.init(frame: .zero)
    orientation = .horizontal
    alignment = .centerY
    detachesHiddenViews = true
    translatesAutoresizingMaskIntoConstraints = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var mouseDownCanMoveWindow: Bool { false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }

  override func layout() {
    super.layout()
    onLayout()
  }
}

/// A control with what goes with it, as one arranged view of a header's
/// group: the site-controls button with its popover's anchor.
final class HeaderSlotView: NSView {
  override var mouseDownCanMoveWindow: Bool { false }

  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }
}

/// The toolbar's host: the page's host as the URL field shows it, centred, with
/// Arc's rounded background under the pointer, and the whole URL in a tooltip
/// that goes along with it. A click opens the command bar; a press that moves
/// or lasts doesn't, and doesn't move the window either. It's a control, with
/// no cell: in the title bar, only an enabled control keeps the window server
/// from dragging the window on a press.
///
/// It's as wide as its text and the background's padding, and its text is
/// cut short with an ellipsis before the controls beside it leave
/// (`PageHeaderView.Priority.host`). With the full URL, what follows the host
/// is cut before any control leaves (`PageHeaderView.Priority.urlTail`).
final class PageHeaderHostView: NSControl {
  /// How far a press may move, and how long it may last, and still click:
  /// a press that moves 4 pt or lasts 0.7 s clicks, one that moves 5 pt or
  /// lasts 0.8 s doesn't.
  static let clickSlop: CGFloat = 4.5
  static let clickDuration: TimeInterval = 0.75
  static let cornerRadius: CGFloat = 6

  var onClick: () -> Void = {}
  /// The header's menu, for a Control-click.
  var contextMenu: () -> NSMenu? = { nil }

  private let fill = FadingFillView(cornerRadius: PageHeaderHostView.cornerRadius)
  /// Keeps a full URL's text up to the end of its host, while something follows.
  private lazy var keepsHost: NSLayoutConstraint = {
    let constraint = label.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
    constraint.priority = PageHeaderView.Priority.host
    return constraint
  }()
  let label = NSTextField.label(font: Metrics.PageHeader.hostFont, isElement: false)
  /// Never wider than its text and padding, which the groups' hugging would
  /// otherwise widen it to, unless its URL is edited.
  private lazy var fitsText = widthAnchor.constraint(
    lessThanOrEqualTo: label.widthAnchor, constant: 2 * Metrics.PageHeader.hostPadding)
  /// The background's padding around the text.
  private var paddings: [NSLayoutConstraint] = []
  /// Whether a field over it edits its URL: it's then the field's background,
  /// as wide as its room.
  var isEditing = false {
    didSet {
      guard isEditing != oldValue else { return }
      for constraint in paddings + [fitsText] { constraint.isActive = !isEditing }
      label.alphaValue = isEditing ? 0 : 1
      hoverChanged()
    }
  }
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  private var press: (point: NSPoint, time: TimeInterval)?

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    translatesAutoresizingMaskIntoConstraints = false
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityIdentifier("clair.urlField")
    addSubview(constrained: fill)
    addSubview(constrained: label)
    fill.show(ToolbarFill.hostRest, animated: false)
    hover.onMove = { [weak self] in self.map(TooltipCenter.shared.follow) }
    // Cut short before the controls beside it leave, and never wider than
    // its text.
    label.setContentCompressionResistancePriority(PageHeaderView.Priority.host, for: .horizontal)
    label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    let padding = Metrics.PageHeader.hostPadding
    // The padding gives way before the text, and never above what else in
    // the header gives way: a host at no width would rather keep it than
    // let a group keep its controls.
    let leading = label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding)
    let trailing = trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: padding)
    paddings = [leading, trailing]
    for constraint in paddings { constraint.priority = PageHeaderView.Priority.hostPadding }
    NSLayoutConstraint.activate(
      PageCardView.pin(fill, to: self) + [
        leading, trailing,
        fitsText,
        label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
        label.centerXAnchor.constraint(equalTo: centerXAnchor),
        label.centerYAnchor.constraint(equalTo: centerYAnchor),
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
        heightAnchor.constraint(equalToConstant: Metrics.IconButton.toolbarHeight),
      ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  /// Itself, wherever on it, as `IconButton`: a control's default asks its
  /// cell, and this one has none.
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// Its own frame: a control's default is a point larger each side.
  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    onClick()
    return true
  }
  /// A click in a window that isn't key only brings it forward; the next
  /// one opens the command bar.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

  /// The page's whole URL, as the tooltip says it, or nil for none.
  private var fullURL: String?

  /// Shows `address`; the developer bar's is monospaced and in one colour.
  func show(_ address: URLDisplay.Address, isPlaceholder: Bool, fullURL: String?, isDeveloper: Bool = false) {
    let style = Style(
      font: isDeveloper ? Metrics.DeveloperBar.urlFont : Metrics.PageHeader.hostFont, dimsAroundHost: !isDeveloper)
    if fullURL != self.fullURL {
      self.fullURL = fullURL
      updateTooltip()
    }
    let color: NSColor = isPlaceholder ? .secondaryLabelColor : .primary(opacity: 0.75)
    if address.lead.isEmpty, address.tail.isEmpty {
      label.font = style.font
      label.stringValue = address.text
      label.textColor = color
    } else {
      label.attributedStringValue = Self.attributed(address, color: color, style: style)
    }
    setAccessibilityLabel(address.text)
    let whole = label.intrinsicContentSize.width
    if address.tail.isEmpty {
      textWidth = whole
    } else {
      // Up to the end of the host, with the ellipsis that follows it.
      let cut = Self.attributed(.init(lead: address.lead, host: address.host, tail: "…"), color: color, style: style)
      let inset = whole - label.attributedStringValue.size().width
      textWidth = min(whole, (cut.size().width + inset).rounded(.up))
    }
    keepsHost.constant = textWidth
    keepsHost.isActive = !address.tail.isEmpty
    label.setContentCompressionResistancePriority(
      address.tail.isEmpty ? PageHeaderView.Priority.host : PageHeaderView.Priority.urlTail, for: .horizontal)
  }

  /// How a URL's text looks: with what's around its host dimmed, or not.
  private struct Style {
    let font: NSFont
    let dimsAroundHost: Bool
  }

  /// The URL in `style`. The paragraph style says how it's cut: an attributed
  /// string doesn't take the label's.
  private static func attributed(_ address: URLDisplay.Address, color: NSColor, style: Style) -> NSAttributedString {
    let around = style.dimsAroundHost ? NSColor.secondaryLabelColor : color
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    let text = NSMutableAttributedString()
    for (part, color) in [
      (address.lead, around), (address.host, color), (address.tail, around),
    ] {
      text.append(
        NSAttributedString(
          string: part,
          attributes: [.font: style.font, .foregroundColor: color, .paragraphStyle: paragraph]))
    }
    return text
  }

  /// Its text's width as far as controls make way for it: all of it, or a
  /// full URL's up to the end of its host.
  private var textWidth: CGFloat = 0
  /// The same with the background's padding.
  var wholeWidth: CGFloat { textWidth + 2 * Metrics.PageHeader.hostPadding }

  override func hitTest(_ point: NSPoint) -> NSView? {
    super.hitTest(point) != nil ? self : nil
  }

  override func layout() {
    super.layout()
    // No room, no text: a text field draws its whole text in no width.
    let hidesText = label.frame.width < 1
    if label.isHidden != hidesText { label.isHidden = hidesText }
  }

  /// Makes AppKit work out again which parts of the title bar move the
  /// window, which it does only when a view in the window is hidden or
  /// shown: the host blocks the window server's drag where it was then, not
  /// where it moved to. Hiding and showing the fill, in the same turn, draws
  /// nothing.
  func refreshWindowDragArea() {
    guard window != nil else { return }
    fill.isHidden = true
    fill.isHidden = false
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

  private func hoverChanged() {
    fill.show(hover.isHovered || isEditing ? ToolbarFill.hostHover : ToolbarFill.hostRest, animated: true)
    updateTooltip()
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered && !isEditing, self, tooltip: fullURL.map { Tooltip(text: $0, isAddress: true) })
  }

  // MARK: Clicks

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      press = nil
      if let menu = contextMenu() { NSMenu.popUpContextMenu(menu, with: event, for: superview ?? self) }
      return
    }
    guard !isEditing else { return }
    press = (event.locationInWindow, event.timestamp)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let press else { return }
    if hypot(event.locationInWindow.x - press.point.x, event.locationInWindow.y - press.point.y) > Self.clickSlop {
      self.press = nil
    }
  }

  override func mouseUp(with event: NSEvent) {
    guard let press else { return }
    self.press = nil
    let inside = bounds.contains(convert(event.locationInWindow, from: nil))
    if inside, event.timestamp - press.time < Self.clickDuration { onClick() }
  }

  /// None of its own: a right click goes on to the header, whose menu it
  /// is, and which VoiceOver lists it in.
  override func menu(for event: NSEvent) -> NSMenu? { nil }
}
