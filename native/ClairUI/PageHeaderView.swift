// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The toolbar above a page (add-page-toolbar D2, D4), a split's pane header
/// (add-split-view D9) or the Peek's toolbar (add-peek D3), in AppKit
/// (migrate-window-to-appkit D11): the sidebar's browser controls, moved.
/// Its blank areas move the window and act as a title bar whatever the
/// window dragging preference, and right-clicking them, or the host, offers
/// Copy URL and Hide Toolbar. `PageCardView` gives it its frame.
final class PageHeaderView: TitleBarAreaView {
  /// How long a pane header's controls take to fade in or out, and its host
  /// to slide, as the pane's focus or the pointer comes and goes.
  static let paneFade: CFTimeInterval = 0.15

  let slot: PageHeaderSlot
  private let model: BrowserWindowModel
  /// What the controls ask the window to do: the controller, which is
  /// made after its headers.
  weak var actions: (any WindowActions)?

  let sidebarToggle = IconButtonView(
    glyph: .symbol("sidebar.left", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)
  let back = HistoryButtonView(
    glyph: .symbol("arrow.left", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)
  let forward = HistoryButtonView(
    glyph: .symbol("arrow.right", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)
  let reload = ReloadButtonView(glyphSize: Metrics.IconButton.toolbarGlyph, size: PageHeaderView.buttonSize)
  let notSecure = NotSecureMark(
    text: String(
      localized: "Site is not secure", bundle: #bundle,
      comment: "Tooltip of the red open-lock icon in the toolbar, shown when the page isn't served securely."),
    placement: .centred)
  let host = PageHeaderHostView()
  let link = IconButtonView(
    glyph: .symbol("link", size: Metrics.IconButton.toolbarLinkGlyph, weight: .medium),
    size: NSSize(width: ToolbarArrangement.linkButtonWidth, height: Metrics.IconButton.toolbarHeight))
  /// A button for each permission indicator the tab has, in order.
  private(set) var indicators: [(TabIndicators, IconButtonView)] = []
  /// A button for each pinned extension, in pinned order.
  private(set) var extensions: [ExtensionButtonView] = []
  let siteControls = IconButtonView(
    glyph: .symbol(
      "slider.horizontal.2.square", size: Metrics.IconButton.toolbarSiteControlsGlyph, weight: .regular),
    size: PageHeaderView.buttonSize)
  /// Where the Site Control Center hangs, over the site-controls button,
  /// while this header's button opened it and its pane is the focused one
  /// (D12). It closes the popover when the header is hidden or leaves its
  /// window.
  private(set) lazy var siteControlsAnchor = PopoverAnchorView(
    edge: .maxY,
    wants: { [weak self] in
      guard let self else { return false }
      return Self.presentsSiteControlCenter(model: self.model, slot: self.slot)
    },
    content: { [weak self] in
      guard let self else { return NSViewController() }
      return SiteControlCenterViewController(model: self.model, actions: self.actions) { [weak model = self.model] in
        model?.isSiteControlCenterOpen = false
      }
    },
    closed: { [weak model = self.model] in model?.isSiteControlCenterOpen = false })
  let split = SplitButtonView()
  let close = IconButtonView(
    glyph: .symbol("xmark", size: Metrics.IconButton.toolbarGlyph, weight: .medium),
    size: PageHeaderView.buttonSize)

  static let buttonSize = NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.toolbarHeight)

  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// What the header shows, once it has read the model.
  private(set) var state: PageHeaderState?
  /// The pinned extensions it shows, compared by identity: their state isn't
  /// `Equatable`.
  private var extensionActions: [any ClairExtensionAction] = []
  /// The controls that show after the last layout, by identity, and those
  /// fading out.
  private var shown = Set<ObjectIdentifier>()
  private var fadingOut = Set<ObjectIdentifier>()

  init(model: BrowserWindowModel, slot: PageHeaderSlot) {
    self.model = model
    self.slot = slot
    super.init(frame: NSRect(x: 0, y: 0, width: 0, height: ToolbarArrangement.height))
    wantsLayer = true
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityEnabled(true)
    onDoubleClick = { [weak self] in self?.actions?.titleBarDoubleClicked() }
    configureControls()
    // In the order VoiceOver reads them, which is also the order they're
    // drawn in: the link over the host's edge.
    for view in [
      sidebarToggle, back, forward, reload, notSecure, host, link, siteControls, siteControlsAnchor, split, close,
    ] as [NSView] {
      addSubview(view)
      // Each control shows once laid out; the anchor, which draws nothing,
      // stays shown, or it would never present.
      view.isHidden = view !== siteControlsAnchor
    }
    updateBackground()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: The controls

  private func configureControls() {
    sidebarToggle.shortcut = ["⌘", "S"]
    sidebarToggle.onClick = { [weak self] in self?.actions?.toggleSidebar() }
    sidebarToggle.setAccessibilityIdentifier("clair.hideSidebar")
    back.help = String(
      localized: "Go back", bundle: #bundle,
      comment: "Tooltip of the toolbar's back button. Goes to the previous page in the tab's history.")
    back.shortcut = ["⌘", "["]
    back.onClick = { [weak self] in self?.onPane { $0.goBack() } }
    back.makeHistoryMenu = { [weak self] in self?.historyMenu(.back) }
    back.setAccessibilityIdentifier("clair.back")
    forward.help = String(
      localized: "Go forward", bundle: #bundle,
      comment: "Tooltip of the toolbar's forward button. Goes to the next page in the tab's history.")
    forward.shortcut = ["⌘", "]"]
    forward.onClick = { [weak self] in self?.onPane { $0.goForward() } }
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
    host.onClick = { [weak self] in self?.onPane { $0.editURL() } }
    host.contextMenu = { [weak self] in self?.toolbarMenu() }
    link.help = String(
      localized: "Copy URL", bundle: #bundle,
      comment: "Toolbar button and toolbar context menu item. Copies the page's address.")
    link.shortcut = ["⇧", "⌘", "C"]
    link.onClick = { [weak self] in self?.copyURL() }
    link.setAccessibilityIdentifier("clair.copyURL")
    siteControls.help = String(
      localized: "Site Control Center", bundle: #bundle,
      comment: """
        Tooltip of the toolbar button that opens the Site Control Center, the page's extensions and site settings.
        """)
    siteControls.onClick = { [weak self] in
      guard let self, case .pane(let index) = self.slot else { return }
      self.onPane { _ in
        // This button presents it, from the turn it's clicked: the header
        // focused a moment ago never shows it (D12).
        self.model.siteControlCenterPlace = .pane(index)
        self.model.isSiteControlCenterOpen = true
      }
    }
    siteControls.setAccessibilityIdentifier("clair.siteControls")
    split.makeMenu = { [weak self] in self?.splitMenu() ?? NSMenu() }
    close.help = String(
      localized: "Close tab", bundle: #bundle,
      comment: "Tooltip of a tab's × button, in the sidebar or a split view. Closes that tab.")
    close.shortcut = ["⌘", "W"]
    close.onClick = { [weak self] in
      guard let self, let paneTabID = self.pane.tabID else { return }
      self.actions?.close(tab: paneTabID)
    }
    close.setAccessibilityIdentifier("clair.closePane")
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
  /// page, the pane's moves in a split (add-split-view D9).
  private func splitMenu() -> NSMenu {
    let pane = self.pane
    let paneTabID = pane.tabID
    let tab: (any ClairTab)? =
      switch slot {
      case .peek: model.peekTab
      case .pane(let index): model.shownSplit == nil ? model.toolbarTab : model.paneTab(index)
      }
    let tabID = paneTabID ?? tab?.tabID ?? ClairTabIDNone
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

  /// Whether the header's site-controls button shows the Site Control
  /// Center: it opened it, and its pane is the focused one.
  static func presentsSiteControlCenter(model: BrowserWindowModel, slot: PageHeaderSlot) -> Bool {
    guard case .pane(let index) = slot, model.isSiteControlCenterOpen,
      model.siteControlCenterPlace == .pane(index)
    else { return false }
    return (model.shownSplit?.focusedIndex ?? 0) == index
  }

  // MARK: The model

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
    needsLayout = true
  }

  /// Reads what the header shows from the model, and changes only what
  /// changed. `ViewObservation` runs it a turn after the model changes, and
  /// `controlFrames()` before it answers.
  private func update() {
    let state = PageHeaderState(model: model, slot: slot)
    let actions = model.pinnedExtensionActions
    // The Site Control Center closes when its pane stops being the focused
    // one; nothing hands it over (D12).
    if case .pane(let index) = slot, model.isSiteControlCenterOpen, model.siteControlCenterPlace == .pane(index),
      !state.isFocusedPane
    {
      model.isSiteControlCenterOpen = false
    }
    let sameActions =
      actions.count == extensionActions.count
      && zip(actions, extensionActions).allSatisfy { $0 === $1 }
    guard state != self.state || !sameActions else { return }
    let old = self.state
    self.state = state
    extensionActions = actions
    show(state)
    showIndicators(state.indicators)
    showExtensions(actions, isWindowKey: state.isWindowKey)
    // A pane header's controls fade, and its host slides, as the pane's
    // focus or the pointer comes and goes, as Arc's do; showing another
    // split, or none, swaps it at once (add-split-view D9).
    if let old, old.content != state.content, old.paneIDs == state.paneIDs, window?.isVisible == true,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      layoutControls(animated: true)
    } else {
      needsLayout = true
    }
  }

  private func show(_ state: PageHeaderState) {
    setAccessibilityIdentifier(state.content.identifier)
    setAccessibilityLabel(state.content.label)
    // Clair keeps the toggle first, with the sidebar shown or hidden, as
    // Dia does (dia-reference/).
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
    // A click while the popover is open only closes it: the transient
    // popover takes the press, and no button may open it again
    // (arc-site-control-center design D2).
    siteControls.ignoresClicks = state.isSiteControlCenterOpen
    for button in [sidebarToggle, back, forward, reload, link, siteControls, split, close] {
      button.isWindowKey = state.isWindowKey
    }
    host.show(text: state.hostText, isPlaceholder: state.isPlaceholder)
  }

  /// Shows a button for each indicator the tab has, keeping those it shows.
  private func showIndicators(_ shown: [TabIndicators]) {
    if shown != indicators.map(\.0) {
      for (_, button) in indicators { button.removeFromSuperview() }
      indicators = shown.map { indicator in
        let symbol = URLFieldView.indicatorSymbols.first { $0.0 == indicator }
        let button = IconButtonView(
          glyph: .symbol(symbol?.1 ?? "", size: Metrics.IconButton.toolbarIndicatorGlyph, weight: .regular),
          size: Self.buttonSize)
        button.foreground = .systemRed
        button.help = symbol?.2 ?? ""
        button.onClick = { [weak self] in self?.onPane { $0.showSiteControls(indicator: indicator) } }
        button.isHidden = true
        addSubview(button, positioned: .below, relativeTo: extensions.first ?? siteControls)
        return (indicator, button)
      }
    }
    for (_, button) in indicators { button.isWindowKey = state?.isWindowKey ?? true }
  }

  /// Shows a button for each pinned extension, keeping each one's: a button
  /// taken out of its window, even for a moment, loses the press it's
  /// tracking.
  private func showExtensions(_ actions: [any ClairExtensionAction], isWindowKey: Bool) {
    var kept: [String: ExtensionButtonView] = [:]
    for button in extensions { kept[button.extensionID] = button }
    var shown: [ExtensionButtonView] = []
    for action in actions {
      let id = action.extensionID
      let button = kept.removeValue(forKey: id) ?? ExtensionButtonView(extensionID: id, style: .toolbar)
      if button.superview == nil { button.isHidden = true }
      button.isWindowKey = isWindowKey
      button.run = { [weak self] in self?.onPane { $0.runExtension(id, pinned: true) } }
      button.contextMenu = { [weak self] in self?.actions?.contextMenu(forExtension: id) }
      button.show(action)
      shown.append(button)
    }
    for button in kept.values { button.removeFromSuperview() }
    if shown.map(ObjectIdentifier.init) != extensions.map(ObjectIdentifier.init) {
      for button in shown where button.superview != nil { button.removeFromSuperview() }
      for button in shown { addSubview(button, positioned: .below, relativeTo: siteControls) }
    }
    extensions = shown
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    layoutControls(animated: false)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsLayout = true
  }

  /// Where each control goes at the header's width, and whether it shows:
  /// the width decides as well as the state, since the arrangement leaves
  /// controls out before they come too close to the host.
  private func placements(for state: PageHeaderState) -> [(view: NSView, frame: CGRect?)] {
    let content = state.content
    let arrangement = ToolbarArrangement(width: bounds.width, content: state.layoutContent)
    func centred(_ view: NSView, _ role: ToolbarRole, shows: Bool = true) -> (NSView, CGRect?) {
      guard shows, let x = arrangement.centre(of: role) else { return (view, nil) }
      let size = view === link ? link.buttonSize : Self.buttonSize
      return (view, frame(centredAt: x, size: size))
    }
    var placed: [(NSView, CGRect?)] = [
      centred(sidebarToggle, .leading(0), shows: content.showsSidebarToggle),
      centred(back, .leading(content.leadingCount - 2)),
      centred(forward, .leading(content.leadingCount - 1)),
      centred(reload, .reload),
      centred(link, .link),
      (
        notSecure,
        arrangement.notSecure.map {
          onPixels(
            CGRect(
              x: $0 - ToolbarArrangement.notSecureWidth / 2, y: (ToolbarArrangement.height - ToolbarArrangement.hostHeight) / 2,
              width: ToolbarArrangement.notSecureWidth, height: ToolbarArrangement.hostHeight))
        }
      ),
      (host, host.frame(in: hostSlot(arrangement), header: self)),
      centred(siteControls, .trailingFixed(content.siteControlsSlot), shows: content.showsSiteControls),
      centred(split, .trailingFixed(content.splitSlot), shows: content.showsSplitButton),
      centred(close, .trailingFixed(content.closeSlot), shows: content.showsClose && state.paneTabID != nil),
    ]
    for (index, (_, button)) in indicators.enumerated() {
      placed.append(centred(button, .indicator(index), shows: content.showsIndicators))
    }
    for (index, view) in extensions.enumerated() {
      placed.append(centred(view, .pinnedExtension(index), shows: content.showsExtensions))
    }
    return placed
  }

  /// The host's room: centred, and as wide as the arrangement allows.
  private func hostSlot(_ arrangement: ToolbarArrangement) -> CGRect {
    CGRect(
      x: arrangement.hostMinX, y: (ToolbarArrangement.height - ToolbarArrangement.hostHeight) / 2,
      width: arrangement.hostWidth, height: ToolbarArrangement.hostHeight)
  }

  /// A control's frame centred at `x` on the header's centre line, on the
  /// window's pixels.
  private func frame(centredAt x: CGFloat, size: NSSize) -> CGRect {
    onPixels(
      CGRect(
        x: x - size.width / 2, y: (ToolbarArrangement.height - size.height) / 2, width: size.width,
        height: size.height))
  }

  /// Places and shows the controls, or fades them in and out and slides
  /// those that stay, in one animation (D11). A control that doesn't show is
  /// hidden, which takes it out of VoiceOver's way.
  private func layoutControls(animated: Bool) {
    guard let state else { return }
    let placed = placements(for: state)
    shown = Set(placed.compactMap { $0.frame == nil ? nil : ObjectIdentifier($0.view) })
    var moved = false
    let apply = {
      for (view, frame) in placed {
        let id = ObjectIdentifier(view)
        if let frame {
          moved = moved || (!view.isHidden && view.frame != frame)
          let comesIn = view.isHidden || view.alphaValue == 0
          self.fadingOut.remove(id)
          if comesIn {
            self.place(view, frame, animated: false)
            view.isHidden = false
            if animated {
              view.alphaValue = 0
              view.animator().alphaValue = 1
            } else {
              view.alphaValue = 1
            }
          } else {
            self.place(view, frame, animated: animated)
          }
        } else if !view.isHidden {
          if animated {
            self.fadingOut.insert(id)
            view.animator().alphaValue = 0
          } else if !self.fadingOut.contains(id) {
            view.isHidden = true
          }
        }
      }
      self.siteControlsAnchor.frame = self.siteControls.frame
    }
    defer {
      // A control that moved while it showed, as the host does when its
      // text changes, takes the press where it is now, not the window
      // server's drag of the title bar (migrate-sidebar-to-appkit D22).
      if moved { host.refreshWindowDragArea() }
    }
    guard animated else {
      apply()
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.paneFade
      context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      apply()
    } completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self else { return }
        // Hidden once out, unless it came back meanwhile.
        for (view, _) in placed where self.fadingOut.contains(ObjectIdentifier(view)) {
          self.fadingOut.remove(ObjectIdentifier(view))
          if !self.shown.contains(ObjectIdentifier(view)) { view.isHidden = true }
        }
      }
    }
  }

  private func place(_ view: NSView, _ frame: CGRect, animated: Bool) {
    if view === host {
      host.place(frame, animated: animated)
    } else if animated {
      view.animator().frame = frame
    } else {
      view.frame = frame
    }
  }

  // MARK: Control frames

  /// The frames of the controls Chromium's bubbles hang from, in the
  /// window's coordinates: the site controls, each indicator and each
  /// extension shown. The window asks the focused pane's header when it
  /// needs an anchor (D11), so the header brings itself up to date first.
  func controlFrames() -> [AnchorControl: CGRect] {
    update()
    superview?.layoutSubtreeIfNeeded()
    layoutSubtreeIfNeeded()
    var frames: [AnchorControl: CGRect] = [:]
    func add(_ view: NSView, as control: AnchorControl) {
      if shown.contains(ObjectIdentifier(view)) { frames[control] = convert(view.frame, to: nil) }
    }
    add(siteControls, as: .siteControls)
    for (indicator, button) in indicators { add(button, as: .indicator(indicator.rawValue)) }
    for button in extensions { add(button, as: .extensionAction(button.extensionID)) }
    return frames
  }

  // MARK: The mouse

  /// A press on the not-secure lock is the header's: it moves the window.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    if let hit, hit === notSecure || hit.isDescendant(of: notSecure), pressBeingHandled(at: point) != nil {
      return self
    }
    return hit
  }

  /// A press on a blank part of the other pane's header focuses the pane,
  /// then moves the window as any (split-view, D3). A Control-click opens
  /// the header's menu.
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

  /// Copy URL and Hide Toolbar, over a blank part, a disabled button or the
  /// host. A right click on an enabled button, which passes it on, and on
  /// the not-secure lock does nothing (migrate-window-to-appkit D7, D11).
  override func menu(for event: NSEvent) -> NSMenu? {
    let point = convert(event.locationInWindow, from: nil)
    if !notSecure.isHidden, notSecure.frame.contains(point) { return nil }
    if let superview, let control = super.hitTest(convert(point, to: superview)) as? NSControl,
      !(control is PageHeaderHostView)
    {
      return nil
    }
    return toolbarMenu()
  }

  /// The toolbar's menu: Copy URL and Hide Toolbar, as in Arc.
  private func toolbarMenu() -> NSMenu {
    let paneTabID = pane.tabID
    let items = Self.menuItems(
      canCopy: state?.isPlaceholder == false, showsToolbar: model.showsToolbar,
      copy: { [weak self] in
        if let paneTabID { self?.actions?.copyURL(of: paneTabID) } else { self?.actions?.copyURL() }
      },
      hide: { [weak self] in self?.actions?.setToolbarShown(false) })
    return MenuBuilder.menu(items)
  }

  /// Copy URL when there's one to copy, and Hide Toolbar only while the
  /// preference is on: a split's pane headers show with it off, and hiding
  /// them would do nothing.
  static func menuItems(
    canCopy: Bool, showsToolbar: Bool, copy: @escaping () -> Void, hide: @escaping () -> Void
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
      items.append(.action(ToolbarPreference.menuTitle(isOn: true), hide))
    }
    return items
  }

  // MARK: Appearance

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateBackground()
  }

  /// Arc's grey, a fixed colour.
  private func updateBackground() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      layer?.backgroundColor = ToolbarFill.background.cgColor
      CATransaction.commit()
    }
  }
}

/// The toolbar's host: the page's host as the URL field shows it, centred,
/// with Arc's rounded background under the pointer (add-page-toolbar D4). A
/// click opens the command bar; a press that moves or lasts doesn't, and
/// doesn't move the window either (migrate-window-to-appkit D11). It's a
/// control, with no cell: in the title bar, only an enabled control keeps
/// the window server from dragging the window on a press
/// (migrate-sidebar-to-appkit D22).
final class PageHeaderHostView: NSControl {
  /// How far a press may move, and how long it may last, and still click:
  /// a press that moves 4 pt or lasts 0.7 s clicks, one that moves 5 pt or
  /// lasts 0.8 s doesn't (migrate-window-to-appkit D11).
  static let clickSlop: CGFloat = 4.5
  static let clickDuration: TimeInterval = 0.75
  static let cornerRadius: CGFloat = 6

  var onClick: () -> Void = {}
  /// The header's menu, for a Control-click.
  var contextMenu: () -> NSMenu? = { nil }

  private let fill = FadingFillView(cornerRadius: PageHeaderHostView.cornerRadius)
  let label = TextLabel(font: .systemFont(ofSize: ToolbarArrangement.hostFontSize, weight: .medium), color: .labelColor)
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }
  private var press: (point: NSPoint, time: TimeInterval)?

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityIdentifier("clair.urlField")
    label.setAccessibilityElement(false)
    addSubview(fill)
    addSubview(label)
    fill.show(ToolbarFill.hostRest, animated: false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  // MARK: Accessibility

  override func isAccessibilityElement() -> Bool { true }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  /// Itself, wherever on it, as `IconButtonView`: a control's default asks
  /// its cell, and this one has none.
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

  func show(text: String, isPlaceholder: Bool) {
    label.stringValue = text
    label.textColor = isPlaceholder ? .secondaryLabelColor : .primary(opacity: 0.75)
    setAccessibilityLabel(text)
  }

  /// The text's width in `available`, to a whole pixel: its own, or what's
  /// left of it cut with "…" where it doesn't fit, or all of `available`
  /// where not even "…" does.
  private func textWidth(available: CGFloat) -> CGFloat {
    let full = label.intrinsicContentSize.width
    guard full > available else { return full }
    let text = label.attributedStringValue
    guard available > 0, text.length > 0 else { return 0 }
    let mark = CTLineCreateWithAttributedString(
      NSAttributedString(string: "…", attributes: text.attributes(at: 0, effectiveRange: nil)))
    guard let cut = CTLineCreateTruncatedLine(CTLineCreateWithAttributedString(text), available, .end, mark) else {
      return available
    }
    let scale = window?.backingScaleFactor ?? 2
    return min(available, (CTLineGetTypographicBounds(cut, nil, nil, nil) * scale).rounded(.up) / scale)
  }

  /// Where it goes in `slot`, the arrangement's room for it, on the
  /// header's pixels: the text and its padding, centred in the room, so the
  /// rounded background hugs the text (migrate-window-to-appkit D11). Also
  /// where its text goes.
  func frame(in slot: CGRect, header: NSView) -> CGRect {
    let padding = ToolbarArrangement.hostPadding
    let width = textWidth(available: slot.width - 2 * padding)
    let laidOut = CGRect(
      x: slot.midX - (width + 2 * padding) / 2, y: slot.minY, width: width + 2 * padding, height: slot.height)
    let height = label.intrinsicContentSize.height
    textFrame = header.onPixels(
      CGRect(x: laidOut.minX + padding, y: laidOut.minY + (laidOut.height - height) / 2, width: width, height: height))
    return header.onPixels(laidOut)
  }

  /// The text's frame in the header, from the last `frame(in:header:)`.
  private var textFrame = CGRect.zero

  /// Takes `frame` in the header, and lays out its fill and text, sliding
  /// with `animated`.
  func place(_ frame: CGRect, animated: Bool) {
    let label = textFrame.offsetBy(dx: -frame.minX, dy: -frame.minY)
    // No room, no text: a text field draws its whole text in no width.
    self.label.isHidden = label.width <= 0
    if animated {
      animator().frame = frame
      fill.animator().frame = CGRect(origin: .zero, size: frame.size)
      self.label.animator().frame = label
    } else {
      self.frame = frame
      fill.frame = CGRect(origin: .zero, size: frame.size)
      self.label.frame = label
    }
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
    fill.show(hover.isHovered ? ToolbarFill.hostHover : ToolbarFill.hostRest, animated: true)
  }

  // MARK: Clicks

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      press = nil
      if let menu = contextMenu() { NSMenu.popUpContextMenu(menu, with: event, for: superview ?? self) }
      return
    }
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
  /// is, and which VoiceOver lists it in (migrate-window-to-appkit D11).
  override func menu(for event: NSEvent) -> NSMenu? { nil }
}
