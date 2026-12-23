// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import os

/// One native browser window (`ClairWindow`, design D3 and D4). Chromium
/// creates the `NSWindow` and the browser, and keeps the window's delegate;
/// this window controller styles the window, fills it with its content view
/// controller (adopt-idiomatic-appkit-window D2), and keeps
/// `BrowserWindowModel` up to date with what Chromium reports.
final class BrowserWindowController: NSWindowController, ClairWindow, WindowActions, OverlayActions, PeekActions,
  SpacesModelListener, SidebarToggling
{
  static let toastDuration: Duration = .seconds(3)

  /// Every window's controller, for app-wide menus such as Extensions.
  private static let all = NSHashTable<BrowserWindowController>.weakObjects()

  /// Called once each with the next window's controller, once it's set up.
  private static var nextOpenWaiters: [(BrowserWindowController) -> Void] = []

  /// Calls `block` with the next window to open, as the import dialog waits
  /// for a window when none is open (add-browser-import).
  static func whenNextOpens(_ block: @escaping (BrowserWindowController) -> Void) {
    nextOpenWaiters.append(block)
  }

  /// The main window's controller, or else a visible window's.
  static var main: BrowserWindowController? {
    let open = all.allObjects.filter { $0.browser != nil }
    return open.first { $0.browserWindow === NSApp.mainWindow } ?? open.first { $0.browserWindow.isVisible }
  }

  /// The key window's controller, if a browser window is key.
  static var key: BrowserWindowController? {
    all.allObjects.first { $0.browser != nil && $0.browserWindow === NSApp.keyWindow }
  }

  /// The browser, until Chromium closes the window.
  private(set) var browser: (any ClairBrowser)?
  /// The engine's window, which the controller's `window` is too.
  let browserWindow: NSWindow
  let model: BrowserWindowModel
  /// The window's content (adopt-idiomatic-appkit-window D2).
  let rootViewController: BrowserRootViewController
  /// The sidebar (migrate-sidebar-to-appkit D22).
  let sidebar: SidebarViewController
  /// The page's cards, and what shows over the page and the window.
  var pageArea: PageAreaView { rootViewController.pageArea }
  var overlays: WindowOverlaysView { rootViewController.overlays }
  /// The toolbar above the page, and the Peek's (add-page-toolbar D2, D3);
  /// the first is the leading pane's header while split, the second the
  /// trailing pane's (add-split-view D9).
  let toolbar: PageHeaderView
  let secondToolbar: PageHeaderView
  let peekToolbar: PageHeaderView
  private let preferences: SidebarPreferences
  /// The sidebar's controls, in its root view's coordinates, as it lays
  /// them out now (migrate-window-to-appkit D11).
  var controlFrames: [AnchorControl: CGRect] { sidebar.sidebarView.controlFrames() }
  private var extensionPopup: ExtensionPopupWindow?
  /// The window's dialogs (add-clair-dialogs D1), for every dialog on it.
  private(set) lazy var dialogs = ClairDialogPresenter(window: browserWindow)
  private lazy var extensionPrompts = ExtensionPromptSheets(dialogs: dialogs) { [weak self] promptID, accepted in
    self?.browser?.answerExtensionPrompt(promptID, accepted: accepted)
  }
  nonisolated(unsafe) private var observers: [any NSObjectProtocol] = []
  /// Dragging the window from the top of the page (drag-window-from-page-top).
  private let dragPreference: WindowDragPreference
  /// Whether Shift+click opens a Peek (add-peek design D10).
  private let peekPreference: PeekPreference
  /// Whether the browser controls show in the toolbar (add-page-toolbar D8).
  let toolbarPreference: ToolbarPreference
  let spaceShortcutPreference: SpaceShortcutPreference
  /// The collapse of pinned sections and the favorites box
  /// (add-pinned-tabs-and-favorites D11).
  let pinsPreferences: PinsPreferences
  /// The folder New Folder just added, whose name field shows once it's
  /// listed (add-tab-folders D6).
  var pendingNewFolder: FolderID?
  /// Watches the rest of a press once the window server has its window drag.
  private var safetyNetMonitor: Any?
  private var safetyNet = WindowDragSafetyNet()
  /// When the link status capsule shows and hides.
  private var statusState = StatusCapsuleState()
  // Split view (add-split-view design D8, D13a, D13b).
  /// Watches Option and Shift for the link status.
  nonisolated(unsafe) var flagsMonitor: Any?
  /// While a tab the page showed is dragged over it, the tab shown before,
  /// which the page shows in its place and a drop splits with.
  var pageDragStandIn: (dragged: TabID, shown: TabID)?
  /// The window's recent tabs, and a shown tab no list has yet
  /// (add-tab-switcher-and-tabs-menu D1).
  var recents = RecentTabs()
  var pendingRecent: TabID = ClairTabIDNone
  /// Ctrl+Tab's switcher (D2).
  private(set) lazy var tabSwitcher = TabSwitcher(host: self)
  /// The glyphs that fly to the downloads button as downloads start
  /// (add-download-animation D3).
  private(set) lazy var downloadFlights = DownloadFlightController(
    overlays: overlays, landing: { [weak self] in self?.downloadFlightLanding },
    catchLanding: { [weak self] in self?.sidebar.sidebarView.catchDownloadLanding() })
  /// Add Split View and New Tab open the command bar on the new pane once
  /// it's active.
  var opensCommandBarOnNewPane = false
  /// When a closed folder's popover shows and goes (add-folder-hover-list
  /// D2), and its panel (D1).
  let folderPopover: FolderPopoverController
  /// A page of a split that wasn't open, chosen in a folder's popover, which
  /// takes the keyboard once the split is open.
  var pendingSplitPage: PinID?
  private(set) lazy var folderPopoverPresenter: FolderPopoverPresenter = {
    let presenter = FolderPopoverPresenter(model: model, controller: folderPopover, actions: self)
    presenter.onKeyChange = { [weak self] in self?.windowKeyChanged() }
    return presenter
  }()
  /// The footer's plus menu (match-arc-plus-menu D6).
  private(set) lazy var plusMenuPresenter: PlusMenuPresenter = {
    let presenter = PlusMenuPresenter(model: model, actions: self)
    presenter.onKeyChange = { [weak self] in self?.windowKeyChanged() }
    return presenter
  }()
  private var statusTimer: Task<Void, Never>?
  /// Shows and hides the overlays as the model changes (D9).
  private var overlaysEffect: ModelEffect?
  /// Ends the selection of rows as the active tab or the Space changes
  /// (add-sidebar-multi-select D3).
  private var selectionEffect: ModelEffect?
  var selectionPlace: SelectionPlace?
  /// How the find view opens, once updateOverlays makes it (D14).
  private struct FindOpening {
    /// Whether the field takes the keyboard.
    var takesKeyboard = true
    /// Whether it searches the text it opens with as it appears, which steps
    /// to the next match (migrate-window-to-appkit D13): not a text Chromium
    /// gave it after it opened.
    var searches = true
  }
  private var findOpening = FindOpening()

  /// `spaces` is the app's model of Spaces, and `updateBanner` its update
  /// banner, the running native layer's when nil.
  init(
    browser: any ClairBrowser, spaces: SpacesModel? = nil, updateBanner: UpdateBannerState? = nil,
    preferences: SidebarPreferences = SidebarPreferences(),
    dragPreference: WindowDragPreference = WindowDragPreference(),
    peekPreference: PeekPreference = PeekPreference(), pinsPreferences: PinsPreferences = PinsPreferences(),
    toolbarPreference: ToolbarPreference = ToolbarPreference(),
    spaceShortcutPreference: SpaceShortcutPreference = SpaceShortcutPreference()
  ) {
    self.browser = browser
    self.browserWindow = browser.window
    self.preferences = preferences
    self.dragPreference = dragPreference
    self.peekPreference = peekPreference
    self.pinsPreferences = pinsPreferences
    self.toolbarPreference = toolbarPreference
    self.spaceShortcutPreference = spaceShortcutPreference
    let spaces = spaces ?? NativeLayer.current?.spaces ?? .detached
    let updateBanner = updateBanner ?? NativeLayer.current?.updates?.bannerState ?? .detached
    let model = BrowserWindowModel(
      profileKind: browser.profileKind, sidebar: preferences.initialState, browserID: browser.browserID,
      shownSpaceID: browser.shownSpaceID, spaces: spaces, updateBanner: updateBanner,
      showsToolbar: toolbarPreference.isOn)
    model.spaceShortcutModifier = spaceShortcutPreference.modifier
    self.model = model
    folderPopover = FolderPopoverController(model: model)
    sidebar = SidebarViewController(model: model)
    toolbar = PageHeaderView(model: model, slot: .pane(0))
    secondToolbar = PageHeaderView(model: model, slot: .pane(1))
    peekToolbar = PageHeaderView(model: model, slot: .peek)
    rootViewController = BrowserRootViewController(model: model, sidebar: sidebar, preferences: preferences)
    // The engine keeps the window's delegate: a window controller doesn't
    // take it.
    super.init(window: browser.window)
    shouldCascadeWindows = false
    Self.all.add(self)
    if !Self.nextOpenWaiters.isEmpty {
      let waiters = Self.nextOpenWaiters
      Self.nextOpenWaiters = []
      // Once Chromium has finished setting the window up.
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        for waiter in waiters { waiter(self) }
      }
    }
    sidebar.start(actions: self)
    folderPopover.presenter = folderPopoverPresenter
    folderPopover.isBlocked = { [weak self] in
      guard let self else { return true }
      // A press, as a drag over the row; a menu; another window, a dialog's
      // sheet or the tab switcher (D6).
      return NSEvent.pressedMouseButtons != 0 || self.folderPopoverPresenter.isMenuOpen || self.model.isPlusMenuOpen
        || !self.browserWindow.isKeyForHover || self.browserWindow.attachedSheet != nil
        || self.dialogs.showing != nil || self.tabSwitcher.state.isOpen
    }
    for header in [toolbar, secondToolbar, peekToolbar] { header.actions = self }
    pageArea.card.toolbar = toolbar
    pageArea.secondCard.toolbar = secondToolbar
    pageArea.card.peekToolbar = peekToolbar
    setUpSplitView()
    overlays.onScrimClick = { [weak self] in self?.model.commandBar?.cancel() }
    overlays.onSidebarPressUnderCommandBar = { [weak self] event in self?.sidebarPressClosesCommandBar(event) }
    rootViewController.onCopyURL = { [weak self] in self?.copyURL() }
    rootViewController.canCopyURL = { [weak self] in
      guard let tab = self?.model.activeTab else { return false }
      return TabListLogic.link(of: tab) != nil && !tab.isNewTabPage
    }
    // The popup in the card's corner stays; it's empty while nothing shows.
    // The share picker hangs from all of it, its margin included.
    overlays.noticeView.share = { [weak self] url in
      guard let view = self?.overlays.noticeView else { return }
      NSSharingServicePicker(items: [url]).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
    // The Peek's buttons, and a click beside it, close or expand it
    // (add-peek design D4).
    pageArea.card.peekControls = PeekControlsView(confirm: model.peekConfirm, model: model, actions: self)
    for card in [pageArea.card, pageArea.secondCard] {
      card.peekClickCatcher.onClick = { [weak self] in self?.closePeek() }
      card.onConfirmDirectionChange = { [weak model] towardPeek in
        model?.peekConfirm.growsTowardPeek = towardPeek
      }
    }
    WindowStyle.apply(to: browserWindow, profileKind: browser.profileKind)
    // A window takes its content view controller's view's size; the engine
    // has already put it where it was (browser-window, "Window size and
    // placement restored"). The view takes the window's size first, so the
    // window never shrinks on the way: the engine would record that size and,
    // in a window that fills the screen, not the one it goes back to, and
    // later windows would open at it.
    let frame = browserWindow.frame
    rootViewController.view.setFrameSize(browserWindow.contentRect(forFrameRect: frame).size)
    browserWindow.contentViewController = rootViewController
    browserWindow.setFrame(frame, display: false)
    LayoutCheck.current?.watch(browserWindow)
    model.isWindowKey = browserWindow.isKeyWindow
    observeWindow()
    overlaysEffect = ModelEffect { [weak self] in self?.updateOverlays() }
    selectionEffect = ModelEffect { [weak self] in self?.followSelection() }
    setUpWindowDrag()
    spaces.addListener(self)
    model.reloadTabs()
    // add-sidebar-media-player D3: the tabs that play already.
    model.mediaPlayers.tabsChanged(Array(switcherTabs.values))
    refreshPinPreferences()
    observers.append(
      NotificationCenter.default.addObserver(
        forName: PinsPreferences.collapsedDidChange, object: nil, queue: .main
      ) { [weak self] _ in
        // The collapse animates, as in Arc: the rows below slide over the
        // pinned rows that go, and the chevron turns.
        MainActor.assumeIsolated { self?.refreshPinPreferences() }
      })
    // Every way of changing the toolbar preference reaches every window
    // (add-page-toolbar D8). Posted on the thread that changed the defaults:
    // the main thread for Clair's own changes.
    observers.append(
      NotificationCenter.default.addObserver(
        forName: UserDefaults.didChangeNotification, object: nil, queue: nil
      ) { [weak self] _ in
        if Thread.isMainThread {
          MainActor.assumeIsolated {
            self?.refreshToolbarPreference()
            self?.refreshSpaceShortcutPreference()
          }
        } else {
          DispatchQueue.main.async {
            self?.refreshToolbarPreference()
            self?.refreshSpaceShortcutPreference()
          }
        }
      })
    model.setExtensionActions(browser.extensionActions)
    model.setDownloads(browser.downloads, progress: browser.downloadProgress)
    stillDidChange()
    activeTabDidChange(browser.activeTabID)
    tabSwitcher.start()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Reads the toolbar preference again; only a change touches the model.
  func refreshToolbarPreference() {
    let isOn = toolbarPreference.isOn
    if model.showsToolbar != isOn {
      model.showsToolbar = isOn
    }
  }

  /// Reads the Spaces' shortcut preference again; only a change touches the
  /// model (add-space-shortcut-setting D4).
  func refreshSpaceShortcutPreference() {
    let modifier = spaceShortcutPreference.modifier
    if model.spaceShortcutModifier != modifier {
      model.spaceShortcutModifier = modifier
    }
  }

  private func observeWindow() {
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      observers.append(
        center.addObserver(forName: name, object: browserWindow, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { self?.windowKeyChanged() }
        })
    }
    observers.append(
      center.addObserver(forName: NSWindow.didMoveNotification, object: browserWindow, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.extensionPopup?.dismiss() }
      })
    for name in [NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification,
                 NSWindow.didExitFullScreenNotification] {
      observers.append(
        center.addObserver(forName: name, object: browserWindow, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated {
            guard let self else { return }
            self.model.isWindowFullscreen = self.isWindowFullscreen
            self.extensionPopup?.dismiss()
          }
        })
    }
  }

  /// The window, or a folder's popover that stands for it, took the keyboard
  /// or lost it (add-folder-hover-list D1, D6): the window is drawn as key
  /// while either has it, and the popover goes once neither has.
  private func windowKeyChanged() {
    let isKey = browserWindow.isKeyForHover
    model.isWindowKey = isKey
    if browserWindow.isKeyWindow {
      model.mediaPlayers.windowShown()
    } else {
      // Another window or app: the switcher closes without switching.
      tabSwitcher.cancel()
    }
    if !isKey {
      // The keyboard may be passing between the two.
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.browserWindow.isKeyForHover else { return }
        self.folderPopover.dismiss()
      }
    }
    offerCommandBarIfNew()
  }

  /// Shows and hides the overlays, a turn after the model changes, and gives
  /// the keyboard to the one that takes it: adding a view and moving the
  /// keyboard aren't layout (adopt-idiomatic-appkit-window D9).
  private func updateOverlays() {
    let model = self.model
    // The command bar, which takes the keyboard here, a turn after the model
    // changed: the engine gives the page the keyboard after it reports a new
    // active tab, which can open the bar (migrate-window-to-appkit D13).
    if let commandBar = model.commandBar {
      if overlays.commandBarView?.model !== commandBar {
        let panel = CommandBarPanelView(model: commandBar)
        overlays.commandBarView = panel
        // Laid out and given the keyboard without this effect following what
        // the window's views read as they lay out.
        ModelEffect.untracked { [weak self] in
          self?.rootViewController.view.layoutSubtreeIfNeeded()
          panel.takeKeyboard()
        }
      }
    } else if overlays.commandBarView != nil {
      overlays.commandBarView = nil
    }
    // Find.
    if let find = model.find {
      if overlays.findView == nil {
        let opening = findOpening
        findOpening = FindOpening()
        let view = FindBarView(text: find.text, searches: opening.searches, model: model, actions: self)
        overlays.findView = view
        ModelEffect.untracked { [weak self] in
          self?.rootViewController.view.layoutSubtreeIfNeeded()
          if opening.takesKeyboard {
            view.show(nil, takesKeyboard: true)
          }
        }
      }
    } else if overlays.findView != nil {
      overlays.findView = nil
    }
    settleSplitRatio()
    // The link status, worded with the modifier keys held (add-split-view
    // D13a).
    reportStatus(model.commandBar == nil ? model.wordedStatus : nil, commandBarOpen: model.commandBar != nil)
    // Toasts.
    overlays.toast = model.toast?.message
    // The active tab's infobars and crashed page, or each pane's while
    // split (add-split-view D3).
    let split = model.shownSplit
    let paneTabs: [(PageCardView, (any ClairTab)?)] =
      split.map { split in
        [pageArea.card, pageArea.secondCard].enumerated().map { index, card in
          let paneID = split.paneIDs[index]
          let shown = model.shownPeek?.parentID == paneID ? model.peekTab : model.allTabs.first { $0.tabID == paneID }
          return (card, shown)
        }
      } ?? [(pageArea.card, model.activeTab), (pageArea.secondCard, nil)]
    // The page area shows the page-top strip only over a page that hasn't
    // crashed, which this may change.
    pageArea.needsLayout = true
    for (card, tab) in paneTabs {
      card.showOverlays(of: tab, actions: self)
      // Clair's new tab page over the tab's empty one
      // (add-new-tab-page-shortcuts D3).
      let showsStill = card === pageArea.card && model.isShowingStill
      if NewTabPageVisibility.shows(tab: tab, profileKind: model.profileKind, showsStill: showsStill) {
        if card.newTabPageView == nil { card.newTabPageView = NewTabPageView() }
      } else if card.newTabPageView != nil {
        card.newTabPageView = nil
      }
    }
  }

  // MARK: The link status (design D18)

  /// Hands Chromium's link status to the capsule's timing rules, once per
  /// change; the command bar hides the capsule at once.
  private func reportStatus(_ text: String?, commandBarOpen: Bool) {
    guard text != statusState.reportedText || (commandBarOpen && statusState.shownText != nil) else { return }
    if commandBarOpen {
      statusState.reset()
    } else {
      statusState.report(text, at: ProcessInfo.processInfo.systemUptime)
    }
    applyStatus()
  }

  /// Shows what the capsule's state says, and waits for its next change.
  private func applyStatus() {
    statusTimer?.cancel()
    statusTimer = nil
    if let text = statusState.shownText {
      if let capsule = overlays.statusView {
        // New text, such as the words Option or Shift add, takes a new
        // width, in the same pass.
        capsule.text = text
        fade(capsule, to: 1)
      } else {
        let capsule = CapsuleLabelView(text: text, font: CapsuleLabelView.statusFont, identifier: "clair.status")
        capsule.alphaValue = 0
        overlays.statusView = capsule
        fade(capsule, to: 1)
      }
    } else if let capsule = overlays.statusView {
      fade(capsule, to: 0) { [weak self, weak capsule] in
        guard let self, let capsule, self.statusState.shownText == nil, self.overlays.statusView === capsule else {
          return
        }
        self.overlays.statusView = nil
      }
    }
    if let deadline = statusState.deadline {
      statusTimer = Task { [weak self] in
        try? await Task.sleep(for: .seconds(max(0, deadline - ProcessInfo.processInfo.systemUptime)))
        guard !Task.isCancelled, let self else { return }
        if self.statusState.tick(at: max(deadline, ProcessInfo.processInfo.systemUptime)) {
          self.applyStatus()
        }
      }
    }
  }

  private func fade(_ view: NSView, to alpha: CGFloat, completion: (@MainActor () -> Void)? = nil) {
    guard view.alphaValue != alpha else {
      completion?()
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.15
      view.animator().alphaValue = alpha
    } completionHandler: {
      MainActor.assumeIsolated { completion?() }
    }
  }

  isolated deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
    if let flagsMonitor {
      NSEvent.removeMonitor(flagsMonitor)
    }
  }

  // MARK: Dragging the window from the top of the page

  private func setUpWindowDrag() {
    let strip = pageArea.dragStrip
    strip.isEnabled = { [weak self] in
      guard let self else { return false }
      return self.dragPreference.isEnabled && !self.model.isPageFullscreen && !self.isWindowFullscreen
    }
    strip.onDragWindow = { [weak self] event in self?.dragWindow(with: event) }
    pageArea.topInset.onDoubleClick = { [weak self] in self?.titleBarDoubleClicked() }
  }

  private func dragWindow(with event: NSEvent) {
    removeSafetyNet()
    safetyNet = WindowDragSafetyNet()
    safetyNetMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDragged, .leftMouseUp, .leftMouseDown]
    ) { [weak self] event in
      let keeps = MainActor.assumeIsolated { self?.keepsFromPage(event) ?? false }
      return keeps ? nil : event
    }
    browserWindow.performDrag(with: event)
  }

  /// Keeps the page from a press whose window drag didn't start (design D1,
  /// step 3).
  private func keepsFromPage(_ event: NSEvent) -> Bool {
    guard event.window === browserWindow else { return false }
    switch event.type {
    case .leftMouseDragged:
      safetyNet.drag(dx: event.deltaX, dy: event.deltaY)
      return true
    case .leftMouseUp:
      removeSafetyNet()
      return safetyNet.keepsRelease
    default:
      removeSafetyNet()
      return false
    }
  }

  private func removeSafetyNet() {
    if let safetyNetMonitor {
      NSEvent.removeMonitor(safetyNetMonitor)
    }
    safetyNetMonitor = nil
  }

  // MARK: ClairWindow

  var pageContainerView: NSView {
    // The Peek's container while a Peek shows, so its dialogs centre on it
    // (add-peek design D4).
    pageArea.card.activeContainer
  }

  var opensPeekOnShiftClick: Bool {
    peekPreference.isEnabled
  }

  var opensPeekForOtherSites: Bool {
    peekPreference.opensForOtherSites
  }

  func peekDidKeepEscape(for duration: TimeInterval) {
    model.peekConfirm.show(for: duration)
  }

  // MARK: Spaces and their tabs (add-spaces design D10)

  func shownSpaceDidChange(
    _ spaceID: SpaceID, from previousSpaceID: SpaceID?, swappedInFor outgoingBrowserID: BrowserID
  ) {
    // The earlier Space's header and rows slide out as the new one's slide
    // in, unless Reduce Motion is on (D10).
    // Nor from a Space that's gone: there's no header to slide out, and no
    // place in the order to tell the side from.
    // A window of another profile that the group swaps in (add-profiles
    // D12) didn't show the earlier Space: it draws it from the model, and
    // takes the outgoing window's sidebar (D3). The engine tells it which
    // window it replaces, before it orders the window in.
    let swappedIn = outgoingBrowserID != ClairBrowserIDNone
    let outgoing = swappedIn ? Self.controller(of: outgoingBrowserID, spaces: model.spaces) : nil
    if let outgoing {
      model.sidebar.width = outgoing.model.sidebar.width
      model.sidebar.isHidden = outgoing.model.sidebar.isHidden
      model.sidebar.isRevealed = false
    }
    if let previousSpaceID, previousSpaceID != spaceID, model.showsSpaces, browserWindow.isVisible || swappedIn,
      let previousSpace = model.spaces.space(previousSpaceID),
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      model.spaceSlide = SpaceSlide(
        fromSpace: previousSpace, fromTabs: swappedIn ? model.spaces.tabs(inSpace: previousSpaceID) : model.tabs,
        fromTrailing: SpacesLogic.slidesFromTrailing(to: spaceID, from: previousSpaceID, in: model.spaces.spaces),
        fromItems: model.spaces.pinnedItems(inSpace: previousSpaceID))
    } else {
      model.spaceSlide = nil
    }
    model.spaceHeaderEdit = nil
    model.newSpaceForm = nil
    model.renaming = nil
    model.setShownSpace(spaceID)
    refreshPinPreferences()
    // add-tab-switcher-and-tabs-menu D1: the recents belong to the window as
    // the user sees it.
    if let outgoing {
      recents = outgoing.recents
      // show-media-player-in-every-window D3.
      outgoing.model.mediaPlayers.swappedOut(for: model.mediaPlayers)
      recentTabsChanged()
      // The engine reports no change of tab when the Space shows the tab this
      // window had active already, which the list taken over may lack
      // (keep-tab-switcher-in-profile D2).
      if model.activeTab != nil {
        noteShownTab()
      }
    }
    tabsChanged()
    if let outgoing {
      takeManageSpaces(from: outgoing)
    }
  }

  /// The window of the browser `browserID`, sharing `spaces`: the one a
  /// swapped-in window replaces.
  private static func controller(of browserID: BrowserID, spaces: SpacesModel) -> BrowserWindowController? {
    all.allObjects.first { $0.browser?.browserID == browserID && $0.model.spaces === spaces }
  }

  /// D12: a dialog follows a swap. When the group swaps from a window with
  /// Manage Spaces open, as when the shown Space's profile changes there,
  /// this window presents it again with the same selection.
  private func takeManageSpaces(from other: BrowserWindowController) {
    guard dialogs.showing == nil, let state = other.openManageSpaces else { return }
    other.closeManageSpaces()
    ManageSpacesDialog.show(for: self, state: state)
  }

  /// The Manage Spaces dialog on the window, if it's open.
  private(set) var openManageSpaces: ManageSpacesState?
  private weak var manageSpacesDialog: ClairDialog?

  /// Manage Spaces opened on the window.
  func manageSpacesDidOpen(_ state: ManageSpacesState, dialog: ClairDialog) {
    openManageSpaces = state
    manageSpacesDialog = dialog
  }

  /// Manage Spaces closed, or moved to another window.
  func manageSpacesDidClose(_ state: ManageSpacesState) {
    if openManageSpaces === state {
      openManageSpaces = nil
      manageSpacesDialog = nil
    }
  }

  private func closeManageSpaces() {
    if let dialog = manageSpacesDialog {
      openManageSpaces = nil
      manageSpacesDialog = nil
      dialogs.dismiss(dialog)
    }
  }

  func spaceTabsDidChange(_ spaceID: SpaceID) {
    guard spaceID == model.shownSpaceID else {
      recentTabsChanged()
      return
    }
    model.reloadTabs()
    tabsChanged()
    recentTabsChanged()
  }

  func spaceTabDidChange(_ tab: any ClairTab) {
    // add-sidebar-media-player D3: a tab in any Space and window.
    model.mediaPlayers.tabChanged(tab)
    guard model.lists(tab) else { return }
    tabChanged(tab)
  }

  func spacesDidChange() {
    recentTabsChanged()
  }

  func spacePinsDidChange(_ spaceID: SpaceID) {
    guard spaceID == model.shownSpaceID, model.showsPins else {
      recentTabsChanged()
      return
    }
    pinsChanged()
    tabsChanged()
    recentTabsChanged()
  }

  func favoritesDidChange(_ profileID: ProfileID) {
    guard profileID == model.profileID, model.showsPins else {
      recentTabsChanged()
      return
    }
    pinsChanged()
    tabsChanged()
    recentTabsChanged()
  }

  /// The window's rows were added, closed or moved, or it shows another
  /// Space.
  private func tabsChanged() {
    // A Peek opened, closed or expanded, or a split changed.
    showPages()
    devToolsDidChange()
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
  }

  private func tabChanged(_ tab: any ClairTab) {
    let split = model.shownSplit
    model.updateTab(tab)
    // A split made, changed or ended shows its panes (add-split-view D3).
    if model.shownSplit != split {
      showPages()
      devToolsDidChange()
    }
    if tab.tabID == model.activeTabID {
      model.reloadStop.loadingChanged(tab.isLoading)
    }
    offerCommandBarIfNew()
    // The command bar a new window opened with gives way to a page that
    // loads without it, as a link from another app.
    if let offered = offeredCommandBar, offered === model.commandBar, tab.tabID == model.activeTabID,
      !tab.isNewTabPage, offered.text.isEmpty {
      offered.cancel()
    }
  }

  // MARK: The command bar in a new window (design D18)

  /// Whether the window may still open the command bar for its first tab.
  private var offersCommandBar = true
  private weak var offeredCommandBar: CommandBarModel?

  /// Opens the command bar once, when the window first shows a single new tab
  /// page, so typing goes straight into it, as in Arc.
  private func offerCommandBarIfNew() {
    guard offersCommandBar, browserWindow.isKeyWindow, let tab = model.activeTab else { return }
    // A new tab has no URL until its first navigation starts.
    guard tab.isNewTabPage || !(tab.urlText.isEmpty && (tab.url?.absoluteString ?? "").isEmpty) else { return }
    offersCommandBar = false
    guard model.tabs.count == 1, tab.isNewTabPage, model.commandBar == nil else { return }
    editURL()
    offeredCommandBar = model.commandBar
  }

  // MARK: The still (share-tabs-across-windows D2)

  func stillDidChange() {
    guard let browser else { return }
    let wasShowing = model.isShowingStill
    model.setStill(browser.stillTabID, image: browser.stillImage)
    if model.isShowingStill && !wasShowing {
      // The command bar belonged to the page that left.
      model.commandBar?.cancel()
    }
    pageArea.card.showStill(model.isShowingStill, image: model.stillImage)
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
  }

  func activeTabDidChange(_ tabID: TabID) {
    // The command bar belongs to the tab it opened on; another tab coming to
    // the front, from the command bar or not, closes it.
    let switched = tabID != model.activeTabID
    if switched {
      model.commandBar?.cancel()
    }
    model.setActiveTab(tabID)
    forgetPendingSplitPage(unlessShowing: tabID)
    noteShownTab()
    if switched {
      model.reloadStop.tabSwitched(isLoading: model.activeTab?.isLoading == true)
    }
    showPages()
    devToolsDidChange()
    if opensCommandBarOnNewPane, switched, model.activeTab?.isNewTabPage != false {
      opensCommandBarOnNewPane = false
      showCommandBar(mode: .currentTab)
    } else {
      offerCommandBarIfNew()
    }
  }

  /// What the card shows: the active tab's page, or a Peek over its parent's
  /// (add-peek design D4).
  private func showPages() {
    let shown = TabListLogic.shownPeek(activeTabID: model.activeTabID, in: model.allTabs)
    if shown?.peekID != shownPeek?.peekID {
      model.peekConfirm.hide()
    }
    shownPeek = shown
    if model.shownPeek != shown {
      model.shownPeek = shown
    }
    // add-split-view D3: each pane its tab's page, a Peek over its parent's;
    // without a split, the first card the active tab's.
    let cards = [pageArea.card, pageArea.secondCard]
    let pages: [(NSView?, NSView?)] =
      if let split = model.shownSplit {
        split.paneIDs.map { paneID in
          if let shown, shown.parentID == paneID {
            (browser?.pageView(for: shown.peekID), browser?.pageView(for: paneID))
          } else {
            (browser?.pageView(for: paneID), nil)
          }
        }
      } else if let shown {
        [(browser?.pageView(for: shown.peekID), browser?.pageView(for: shown.parentID)), (nil, nil)]
      } else {
        [(browser?.pageView(for: model.activeTabID), nil), (nil, nil)]
      }
    // A page keeps its size while it isn't shown, or Chromium lays it out
    // again each time it comes back: the pages that leave go before the
    // panes change shape, and those that arrive come after.
    let staying = pages.flatMap { [$0.0, $0.1] }.compactMap { $0 }
    cards.forEach { $0.removePages(notAmong: staying) }
    panes.placeForModel()
    if model.shownSplit != nil {
      // The card losing a page goes first, so the one taking it keeps it.
      // A card taking a page the other card holds goes first, so the page
      // moves once, rather than leaving its card and coming back.
      let takes = cards.indices.map { index in
        [pages[index].0, pages[index].1].contains { $0?.isDescendant(of: cards[1 - index]) == true }
      }
      for index in takes[1] && !takes[0] ? [1, 0] : [0, 1] {
        cards[index].show(page: pages[index].0, behind: pages[index].1)
      }
      // The Peek's buttons and toolbar go with its card, which the other
      // card stops holding.
      let peeking = cards.first { $0.isPeeking } ?? pageArea.card
      if let controls = pageArea.card.peekControls ?? pageArea.secondCard.peekControls, controls.superview !== peeking {
        cards.forEach {
          if $0 !== peeking {
            $0.peekControls = nil
            $0.peekToolbar = nil
          }
        }
        peeking.peekControls = controls
        peeking.peekToolbar = peekToolbar
      }
    } else {
      pageArea.secondCard.show(page: nil)
      if let controls = pageArea.secondCard.peekControls {
        pageArea.secondCard.peekControls = nil
        pageArea.secondCard.peekToolbar = nil
        pageArea.card.peekControls = controls
        pageArea.card.peekToolbar = peekToolbar
      }
      pageArea.card.show(page: pages[0].0, behind: pages[0].1)
    }
    pageArea.needsLayout = true
  }

  /// The Peek the card shows, if any.
  private var shownPeek: TabListLogic.ShownPeek?

  // MARK: PeekActions

  func closePeek() {
    guard let shownPeek else { return }
    browser?.closePeek(of: shownPeek.parentID)
  }

  func expandPeek() {
    guard let shownPeek else { return }
    browser?.expandPeek(of: shownPeek.parentID)
  }

  func devToolsDidChange() {
    guard let browser else { return }
    // The active tab's DevTools docks in its pane (add-split-view D3).
    let holder = pageArea.card(showing: model.activeTabID)
    let other = holder === pageArea.card ? pageArea.secondCard : pageArea.card
    other.show(devTools: nil, layout: DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false))
    holder.show(devTools: browser.devToolsView, layout: browser.devToolsLayout)
  }

  /// The command bar a press in the sidebar closed: its mode, the tab it
  /// opened on, and the press's event number, which its release shares.
  private var commandBarClosedByPress: (mode: CommandBarMode, tabID: TabID, eventNumber: Int)?

  /// A press in the sidebar closes the command bar and goes on to the
  /// sidebar, as in Arc.
  private func sidebarPressClosesCommandBar(_ event: NSEvent) {
    guard let open = model.commandBar else { return }
    commandBarClosedByPress = (open.mode, model.activeTabID, event.eventNumber)
    open.cancel()
  }

  /// Whether this is "New Tab" or the URL field, clicked while their own
  /// command bar showed: the press closed it, and the click only does that,
  /// as the same shortcut again does. A click that showed another tab, such
  /// as a Space's new tab page, opens that tab's command bar as usual.
  private func clickClosedCommandBar(_ mode: CommandBarMode) -> Bool {
    guard let closed = commandBarClosedByPress else { return false }
    commandBarClosedByPress = nil
    guard let event = NSApp.currentEvent, event.type == .leftMouseUp else { return false }
    return event.eventNumber == closed.eventNumber && closed.mode == mode && closed.tabID == model.activeTabID
  }

  func showCommandBar(mode: CommandBarMode) {
    guard let browser else { return }
    if clickClosedCommandBar(mode) { return }
    if let open = model.commandBar {
      // The same shortcut again closes it, as in Arc.
      open.cancel()
      if open.mode == mode { return }
    }
    let text = mode == .currentTab ? URLDisplay.editingText(for: model.activeTab) : ""
    model.commandBar = CommandBarModel(mode: mode, text: text, browser: browser) { [weak self] opened in
      guard let self else { return }
      self.model.commandBar = nil
      if !opened {
        self.browser?.focusPage()
      }
    }
  }

  /// Whether the sidebar is hidden, for View › Hide Sidebar's title.
  var isSidebarHidden: Bool {
    model.sidebar.isHidden
  }

  func toggleSidebar() {
    model.sidebar.isHidden.toggle()
    model.sidebar.isRevealed = false
    preferences.rememberHidden(model.sidebar.isHidden)
  }

  func showQuitConfirmation() {
    guard let host = NativeLayer.current?.host else { return }
    QuitConfirmation.show(on: dialogs, host: host)
  }

  // MARK: Bookmarks (add-bookmarks-menu D4 to D6)

  func showBookmarkDialog(_ bookmark: any ClairBookmark) {
    guard let browser else { return }
    BookmarkDialog.show(bookmark, browser: browser, on: dialogs)
  }

  func showBookmarksBarNotice() {
    BookmarksBarNotice.show(on: dialogs)
  }

  /// Does what System Settings says a title bar double-click does.
  func titleBarDoubleClicked() {
    guard !isWindowFullscreen, !model.isPageFullscreen else { return }
    TitleBarDoubleClickAction.current().perform(on: browserWindow)
  }

  /// Shows find holding `text`, and gives it the keyboard with `focus`
  /// (migrate-window-to-appkit D14). Chromium calls it to open find, for
  /// Cmd+F again, when it shows a tab whose find is open, and, without
  /// `focus`, when it gives a field that shows another text: the page's
  /// selection, or a find pasteboard another app changed. It searches that
  /// text itself.
  func showFind(text: String, focus: Bool) {
    if model.find == nil {
      // The view is made a turn later, in updateOverlays.
      model.find = FindState(text: text)
      findOpening = FindOpening(takesKeyboard: focus, searches: true)
    } else if let view = overlays.findView {
      // Cmd+F again, wherever the keyboard is: the field takes it with its
      // text selected, and keeps what the user typed, which is Chromium's
      // text too (D14).
      if view.show(text, takesKeyboard: focus) {
        model.find?.text = text
      }
    } else if focus {
      findOpening.takesKeyboard = true
    } else {
      // A text Chromium gives before the view is made, such as the page's
      // selection on Cmd+F: the view opens with it and doesn't search it,
      // since Chromium has (D14).
      model.find?.text = text
      findOpening.searches = false
    }
  }

  /// Whether the command bar is open with something the user did in it
  /// (refine-tab-close-and-launch D10).
  var commandBarIsTouched: Bool {
    model.commandBar?.isTouched ?? false
  }

  /// Whether the find field has the keyboard, which Chromium keeps for the
  /// tab it leaves (D14).
  var findHasKeyboard: Bool {
    overlays.findView?.hasKeyboard ?? false
  }

  func hideFind() {
    model.find = nil
  }

  func findResultDidChange(_ result: FindResult) {
    model.find?.result = result
  }

  func statusTextDidChange(_ text: String?, isLink: Bool, tab tabID: TabID) {
    model.opensPeekOnShiftClick = peekPreference.isEnabled
    model.statusText = text
    model.statusIsLink = isLink && text != nil
    model.statusTabID = tabID
    model.statusModifiers = NSEvent.modifierFlags
  }

  /// Waits out a toast's time; tests replace it so they don't depend on the
  /// clock.
  var toastWait: (Duration) async -> Void = { duration in
    try? await Task.sleep(for: duration)
  }

  func showToast(_ message: String) {
    let toast = Toast(message: message)
    model.toast = toast
    let wait = toastWait
    Task { [weak self] in
      await wait(Self.toastDuration)
      if self?.model.toast?.id == toast.id {
        self?.model.toast = nil
      }
    }
  }

  func pageFullscreenDidChange(_ fullscreen: Bool) {
    model.isPageFullscreen = fullscreen
    // Esc ends page full screen only when it reaches the page, so the page
    // takes the keyboard from the sidebar or an overlay.
    if fullscreen {
      model.commandBar?.cancel()
      if model.find != nil {
        browser?.stopFinding()
      }
      browser?.focusPage()
    }
  }

  /// Chromium's exclusive-access notices, such as "To exit full screen,
  /// press [esc]", in the same popup as Copy URL's (design D18) and for as
  /// long (arc-popup-notices D6). Nil hides the notice only while it still
  /// shows, when its mode ends.
  func showExclusiveAccessNotice(_ text: String?) {
    model.exclusiveAccessNotice = text
    if let text {
      model.notice.show(Notice(text: text, identifier: Self.fullscreenNoticeID))
    } else if model.notice.notice?.identifier == Self.fullscreenNoticeID {
      model.notice.hide()
    }
  }

  static let fullscreenNoticeID = "clair.fullscreenNotice"

  /// The page's zoom level alone, as Arc shows it, in place of a toast
  /// (arc-popup-notices D4). A further zoom updates the popup showing.
  func showZoomLevel(_ percent: Int) {
    model.notice.show(
      Notice(
        text: String(
          localized: "\(percent)%", bundle: #bundle,
          comment: "Brief notice after zooming the page in or out. The placeholder is the zoom level, such as 110."),
        identifier: Self.zoomNoticeID))
  }

  static let zoomNoticeID = "clair.zoomNotice"

  func anchor(for kind: AnchorKind, indicator: TabIndicators, extensionID: String?) -> BubbleAnchor {
    rootViewController.view.layoutSubtreeIfNeeded()
    return anchorResolver.anchor(for: kind, indicator: indicator, extensionID: extensionID)
  }

  /// The controls' frames, each source's in window coordinates, and where
  /// the window shows them now: the sidebar's and the focused pane's
  /// header's, or the Peek's toolbar's, asked now (migrate-window-to-appkit
  /// D11).
  var anchorResolver: AnchorResolver {
    var controls: [AnchorControl: CGRect] = [:]
    for (control, frame) in controlFrames {
      controls[control] = sidebar.view.convert(frame, to: nil)
    }
    let toolbarControls = focusedToolbar.controlFrames()
    let card = focusedCardView
    return AnchorResolver(
      sidebarInPlace: model.sidebar.isShownInPlace && !model.isPageFullscreen && !isWindowFullscreen,
      controls: controls,
      card: card.convert(card.bounds, to: nil),
      toolbarShown: isToolbarShown, toolbarControls: toolbarControls, prefersSidebar: model.bubblesInSidebar)
  }

  /// The header above the page the window acts on: the Peek's toolbar while
  /// one shows, else the focused pane's header, or the page's toolbar.
  var focusedToolbar: PageHeaderView {
    if showsPeek { return peekToolbar }
    return model.shownSplit?.focusedIndex == 1 ? secondToolbar : toolbar
  }

  /// The card under `focusedToolbar`: the Peek's, or the focused pane's.
  private var focusedCardView: NSView {
    guard showsPeek, let parentID = model.shownPeek?.parentID else { return pageArea.focusedCard }
    return pageArea.card(showing: parentID).peek.card
  }

  /// Whether a Peek and its toolbar, if the window shows any, are over the
  /// page: not while a still shows.
  private var showsPeek: Bool { model.shownPeek != nil && !model.isShowingStill }

  /// Whether the toolbar shows above the page: not while a page is in full
  /// screen.
  private var isToolbarShown: Bool {
    model.showsPageHeader && !model.isPageFullscreen
  }

  private var isWindowFullscreen: Bool {
    browserWindow.styleMask.contains(.fullScreen)
  }

  func extensionActionsDidChange(_ actions: [any ClairExtensionAction]) {
    model.setExtensionActions(actions)
  }

  func showExtensionPopup(_ view: NSView, size: NSSize, extension extensionID: String, anchor: AnchorKind) {
    extensionPopup?.dismiss(notify: false)
    let anchorRect = self.anchor(for: anchor, indicator: [], extensionID: extensionID).rect
    let name = model.extensionActions.first { $0.extensionID == extensionID }?.name ?? ""
    // While the toolbar shows, every popup opens at the same place over it,
    // the focused pane's in a split, as in Arc; its tile still closes it
    // (add-page-toolbar D6).
    let resolver = anchorResolver
    var placement = ExtensionPopupWindow.Placement.besideAnchor
    if isToolbarShown && !resolver.anchorsInSidebar {
      let card = resolver.card
      placement = .topTrailing(NSPoint(x: card.maxX - ExtensionPopupWindow.toolbarInset, y: card.maxY))
    }
    let popup = ExtensionPopupWindow(
      page: view, size: size, name: name, parent: browserWindow, anchor: anchorRect, placement: placement
    ) { [weak self] in
      self?.extensionPopup = nil
      self?.browser?.extensionPopupDidClose()
    }
    extensionPopup = popup
    popup.present()
  }

  func extensionPopupDidResize(_ size: NSSize) {
    extensionPopup?.resize(to: size)
  }

  func closeExtensionPopup() {
    extensionPopup?.dismiss(notify: false)
    extensionPopup = nil
  }

  func showExtensionPrompt(_ prompt: any ClairExtensionPrompt) {
    extensionPrompts.show(prompt)
  }

  func dismissExtensionPrompt(_ promptID: Int) {
    extensionPrompts.dismiss(promptID)
  }

  func downloadsDidChange(_ downloads: [any ClairDownload], progress: DownloadProgress) {
    model.setDownloads(downloads, progress: progress)
  }

  func downloadDidStart(_ downloadID: String) {
    downloadFlights.fly()
  }

  /// Where a download's glyph lands (add-download-animation D6): on the
  /// downloads button while the sidebar shows it, in place or revealed, else
  /// on the window's leading edge at the button's height.
  var downloadFlightLanding: DownloadFlightLanding {
    let button = controlFrames[.downloads].map { sidebar.view.convert($0, to: nil) }
    let onScreen = !model.isPageFullscreen && (model.sidebar.isShownInPlace || model.sidebar.isRevealed)
    return .resolve(
      buttonFrame: button, buttonOnScreen: onScreen, window: overlays.convert(overlays.bounds, to: nil),
      layoutDirection: overlays.userInterfaceLayoutDirection)
  }

  func browserDidClose() {
    // The pages belong to Chromium; let go of them and of the browser.
    model.spaces.removeListener(self)
    model.commandBar?.cancel()
    // The Site Control Center closes with its button (migrate-window-to-appkit
    // D12): its anchor stays in the window that's closing.
    model.isSiteControlCenterOpen = false
    closeExtensionPopup()
    dialogs.cancelAll()
    pageArea.card.show(page: nil)
    pageArea.secondCard.show(page: nil)
    pageArea.card.showStill(false, image: nil)
    removeSafetyNet()
    tabSwitcher.stop()
    pageArea.card.show(devTools: nil, layout: DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false))
    browser = nil
  }

  // MARK: WindowActions

  func plusMenuPress(_ press: IconButton.Press, on button: NSView) {
    plusMenuPresenter.press(press, on: button)
  }

  // The update banner (add-update-banners D2, D6).

  func restartToUpdate() {
    NativeLayer.current?.updates?.restartToUpdate(confirming: false)
  }

  func closeUpdateComplete() {
    NativeLayer.current?.updates?.closeUpdateComplete()
  }

  func updateWhatsNewChosen() {
    guard case .complete(let version) = model.updateBanner.banner,
      let url = UpdateBanner.releaseURL(forVersion: version)
    else { return }
    browser?.open(url, disposition: .newForegroundTab)
    closeUpdateComplete()
  }

  func activate(tab: TabID) {
    // A tab with a Peek shows with its Peek (add-peek D4).
    browser?.activate(tab: TabListLogic.tabToActivate(forRow: tab, in: model.allTabs))
  }

  func close(tab: TabID) {
    browser?.close(tab: tab)
  }

  func closeTabs(below tab: TabID) {
    browser?.closeTabs(below: tab)
  }

  func duplicate(tab: TabID) {
    browser?.duplicate(tab: tab)
  }

  func setMuted(_ muted: Bool, tab: TabID) {
    browser?.setMuted(muted, tab: tab)
  }

  // MARK: The media player (add-sidebar-media-player D5)

  func setMediaPlaying(_ playing: Bool, tab: TabID) {
    if playing { model.spaces.playMedia(tab: tab) } else { model.spaces.pauseMedia(tab: tab) }
  }

  func changeMediaTrack(toNext next: Bool, tab: TabID) {
    if next { model.spaces.nextMediaTrack(tab: tab) } else { model.spaces.previousMediaTrack(tab: tab) }
  }

  /// Another browser may hold a card's tab, another window's or the same
  /// window's for another profile (add-profiles D3): that one mutes it.
  func setMediaMuted(_ muted: Bool, tab: TabID) {
    let holder = model.mediaPlayers.tab(tab).flatMap { Self.controller(of: $0.browserID, spaces: model.spaces) }
    (holder ?? self).browser?.setMuted(muted, tab: tab)
  }

  /// Back to a card's tab, in this window whatever its Space: a tab another
  /// window holds comes here (show-media-player-in-every-window D2).
  func showMediaTab(_ tab: TabID) {
    browser?.show(tab: tab)
  }

  func dismissMediaPlayer(of tab: TabID) {
    model.mediaPlayers.dismiss(tab)
  }

  func copyLink(of tab: TabID) {
    guard let tab = model.allTabs.first(where: { $0.tabID == tab }), let link = TabListLogic.link(of: tab) else {
      return
    }
    copyLinkToPasteboard(link)
  }

  /// Copies a row's link and says so.
  func copyLinkToPasteboard(_ link: String) {
    copyToPasteboard(link)
    showToast(
      String(
        localized: "Copied Link", bundle: #bundle,
        comment: "Brief notice after Copy Link, in a tab's or pinned tab's menu in the sidebar, copies its address."))
  }

  func move(tab: TabID, to index: Int) {
    // A regular window lists the Space's whole list, so the index is the
    // engine's (share-tabs-across-windows D1).
    guard model.listsOwnTabsOnly else {
      browser?.move(tab: tab, to: index)
      return
    }
    // An incognito or guest window's index counts its own tabs; the engine
    // counts the Space's, which its other windows' tabs share (add-spaces D2).
    let spaceTabs = model.spaces.tabs(inSpace: model.shownSpaceID)
    guard
      let spaceIndex = TabListLogic.spaceIndex(
        movingTab: tab, toWindowIndex: index, windowTabs: model.tabs, spaceTabs: spaceTabs)
    else { return }
    browser?.move(tab: tab, to: spaceIndex)
  }

  func newTab() {
    showCommandBar(mode: .newTab)
  }

  func goBack() {
    browser?.goBack()
  }

  func goForward() {
    browser?.goForward()
  }

  func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder? {
    browser.flatMap { HistoryMenuBuilder(browser: $0, direction: direction) }
  }

  func reloadOrStop() {
    switch model.reloadStop.press() {
    case .stop: browser?.stop()
    case .reload: browser?.reload()
    case nil: break
    }
  }

  func reloadOrStop(pane tabID: TabID) {
    // An unfocused pane's button follows its own page; the engine's active
    // tab is the pane at once, before the window hears of it.
    let isLoading = model.allTabs.first { $0.tabID == tabID }?.isLoading == true
    focusPane(tabID)
    if isLoading { browser?.stop() } else { browser?.reload() }
  }

  func reloadButtonHovered(_ hovering: Bool) {
    if hovering {
      model.reloadStop.pointerEntered()
    } else {
      model.reloadStop.pointerExited()
    }
  }

  func editURL() {
    showCommandBar(mode: .currentTab)
  }

  func copyURL() {
    copyURL(of: model.activeTabID)
  }

  func copyURL(of tabID: TabID) {
    let tab = tabID == model.activeTabID ? model.activeTab : model.allTabs.first { $0.tabID == tabID }
    guard let tab, !tab.isNewTabPage, let link = TabListLogic.link(of: tab) else { return }
    copyToPasteboard(link)
    // Arc's popup, with a share button for the page.
    model.notice.show(
      Notice(
        text: String(
          localized: "Copied Current URL", bundle: #bundle,
          comment: "Notice after Copy URL copies the page's address. It also offers a button to share the page."),
        shareURL: URL(string: link), identifier: "clair.copiedURL"))
  }

  func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }

  func showSiteControls(indicator: TabIndicators) {
    browser?.showPageInfo(at: indicator.isEmpty ? .siteControls : .indicator, indicator: indicator)
  }

  func runExtension(_ extensionID: String, pinned: Bool) {
    browser?.runExtensionAction(extensionID, anchor: pinned ? .extensionAction : .siteControls)
  }

  func openInNewTab(_ url: URL) {
    browser?.open(url, disposition: .newForegroundTab)
  }

  func contextMenu(forExtension extensionID: String) -> NSMenu? {
    browser?.contextMenu(forExtension: extensionID)
  }

  func setExtension(_ extensionID: String, pinned: Bool) {
    browser?.setExtensionAction(extensionID, pinned: pinned)
  }

  func openDownload(_ downloadID: String) {
    browser?.openDownload(downloadID)
  }

  func showDownloadInFinder(_ downloadID: String) {
    browser?.showDownloadInFinder(downloadID)
  }

  func cancelDownload(_ downloadID: String) {
    browser?.cancelDownload(downloadID)
  }

  func resumeDownload(_ downloadID: String) {
    browser?.resumeDownload(downloadID)
  }

  func keepDownload(_ downloadID: String) {
    browser?.keepDownload(downloadID)
  }

  func discardDownload(_ downloadID: String) {
    browser?.discardDownload(downloadID)
  }

  func downloadsListOpened() {
    browser?.markDownloadsSeen()
  }

  func setToolbarShown(_ shown: Bool) {
    toolbarPreference.isOn = shown
    // Every window hears the change; this one needn't wait for it.
    refreshToolbarPreference()
  }

  // MARK: SpaceActions (add-spaces D10)

  func showSpace(_ spaceID: SpaceID) {
    guard model.showsSpaces else { return }
    model.newSpaceForm = nil
    browser?.showSpace(spaceID)
  }

  /// Next and Previous Space, wrapping around at the ends.
  func showSpace(step: Int) {
    guard model.showsSpaces,
      let spaceID = SpacesLogic.neighbour(of: model.shownSpaceID, by: step, in: model.spaces.spaces)
    else { return }
    showSpace(spaceID)
  }

  /// Ctrl+1 to Ctrl+9.
  func showSpace(number: Int) {
    guard let spaceID = SpacesLogic.space(number: number, in: model.spaces.spaces) else { return }
    showSpace(spaceID)
  }

  /// The form and the header's edits need the sidebar in its place.
  private func showSidebarForEditing() {
    if model.sidebar.isHidden {
      toggleSidebar()
    }
  }

  func beginNewSpace() {
    guard model.showsSpaces else { return }
    showSidebarForEditing()
    model.spaceHeaderEdit = nil
    // The popup starts on the profile of the Space shown before.
    model.newSpaceForm = NewSpaceFormState(profileID: model.spaces.defaultProfile(after: model.shownSpaceID))
  }

  func cancelNewSpace() {
    model.newSpaceForm = nil
    returnKeyboardToPage()
  }

  func createSpace(named name: String, icon: String?, profile: ProfileID?) {
    guard let profile = profile ?? model.spaces.defaultProfile(after: model.shownSpaceID),
      let spaceID = model.spaces.createSpace(named: name, icon: icon, profile: profile)
    else { return }
    model.newSpaceForm = nil
    // A Space with no tab here opens on a new tab page with the command bar.
    browser?.showSpace(spaceID)
  }

  func beginRenamingSpace() {
    guard model.shownSpace != nil else { return }
    showSidebarForEditing()
    model.newSpaceForm = nil
    model.spaceHeaderEdit = .renaming
  }

  func beginChangingSpaceIcon() {
    guard model.shownSpace != nil else { return }
    showSidebarForEditing()
    model.newSpaceForm = nil
    model.spaceHeaderEdit = .icon
  }

  /// The Space's name field ended by Return, "Done" or Esc, and the icon
  /// picker closed.
  func endEditingSpaceHeader() {
    model.spaceHeaderEdit = nil
    returnKeyboardToPage()
  }

  /// Gives the page the keyboard once a field in the sidebar has ended its
  /// edit, or Tab has left the Space's name field, unless something else has
  /// taken it (migrate-window-to-appkit D19): otherwise AppKit leaves it with
  /// the window, and keys go nowhere. It waits a turn, for the field to leave
  /// the window and for a click that ended the edit to put the keyboard where
  /// it goes, and then acts only while the window, or the sidebar's field
  /// that was being edited, still has it: a field elsewhere, such as find,
  /// keeps it.
  func returnKeyboardToPage() {
    let editing = (browserWindow.firstResponder as? NSTextView)?.delegate as? NSView
    let edited = editing.flatMap { $0.isDescendant(of: sidebar.view) ? $0 : nil }
    Task { @MainActor [weak self, weak edited] in
      guard let self else { return }
      let responder = self.browserWindow.firstResponder
      let isTheEditedField = edited != nil && (responder as? NSTextView)?.delegate === edited
      guard responder === self.browserWindow || isTheEditedField else { return }
      self.browser?.focusPage()
    }
  }

  func renameSpace(_ spaceID: SpaceID, to name: String) {
    model.spaces.renameSpace(spaceID, to: name)
  }

  func setIcon(_ icon: String?, forSpace spaceID: SpaceID) {
    model.spaces.setIcon(icon, forSpace: spaceID)
  }

  func deleteSpace(_ spaceID: SpaceID) {
    let spaces = model.spaces
    guard let deletion = spaces.deletion(of: spaceID) else { return }
    guard deletion.needsConfirmation else {
      spaces.deleteSpace(spaceID)
      return
    }
    let dialog = ClairDialog(
      Self.deletionPage(for: deletion.space, tabCount: deletion.tabCount, folderCount: deletion.folderCount))
    dialogs.show(dialog) { answer in
      if answer == .accepted {
        spaces.deleteSpace(spaceID)
      }
    }
  }

  /// The confirmation for deleting a Space with tabs (spaces spec, "Deleting
  /// a Space"), worded for Clair: its tabs close.
  static func deletionPage(
    for space: any ClairSpace, tabCount: Int, folderCount: Int = 0,
    confirm: (@MainActor (ClairDialog) -> Void)? = nil, cancel: (@MainActor (ClairDialog) -> Void)? = nil
  ) -> ClairDialogPage {
    ClairDialogPage(
      title: SpacesLogic.deletionTitle(space.name),
      message: SpacesLogic.deletionMessage(tabCount: tabCount, folderCount: folderCount),
      buttons: [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel, action: cancel),
        ClairDialogButton(
          title: String(
            localized: "Delete Space", bundle: #bundle,
            comment: "Button in the dialog that confirms deleting a Space. Deletes it and closes its tabs."),
          role: .destructive, action: confirm),
      ])
  }

  func moveSpace(_ spaceID: SpaceID, to index: Int) {
    model.spaces.moveSpace(spaceID, to: index)
  }

  func moveTab(_ tab: TabID, toSpace spaceID: SpaceID) {
    // add-profiles D9: the window follows its active tab; moving any other
    // tab leaves it, and says where the tab went.
    let isActive =
      !model.isShowingStill && TabListLogic.highlightedRow(activeTabID: model.activeTabID, in: model.allTabs) == tab
    guard let space = model.spaces.space(spaceID) else { return }
    model.spaces.moveTab(tab, toSpace: spaceID)
    if !isActive {
      model.notice.show(
        Notice(text: SpacesLogic.movedNotice(space.name), identifier: Self.movedNoticeID))
    }
  }

  static let movedNoticeID = "clair.tabMoved"

  // MARK: Profiles (add-profiles D9, D10, D12)

  func newProfileForNewSpace() {
    ProfileDialogs.showNewProfile(on: dialogs, spaces: model.spaces) { [weak self] profileID in
      guard let self, let profileID, self.model.newSpaceForm != nil else { return }
      self.model.newSpaceForm?.profileID = profileID
    }
  }

  func setProfile(_ profileID: ProfileID, forSpace spaceID: SpaceID) {
    let spaces = model.spaces
    guard let change = spaces.profileChange(of: spaceID, to: profileID) else { return }
    guard change.needsConfirmation else {
      spaces.setProfile(profileID, forSpace: spaceID)
      return
    }
    dialogs.show(ClairDialog(Self.profileChangePage(for: change))) { answer in
      if answer == .accepted {
        spaces.setProfile(profileID, forSpace: spaceID)
      }
    }
  }

  func newProfile(forSpace spaceID: SpaceID) {
    ProfileDialogs.showNewProfile(on: dialogs, spaces: model.spaces) { [weak self] profileID in
      guard let self, let profileID else { return }
      self.setProfile(profileID, forSpace: spaceID)
    }
  }

  /// The confirmation for a Space with tabs taking another profile, after
  /// Arc's.
  static func profileChangePage(
    for change: SpacesModel.ProfileChange, confirm: (@MainActor (ClairDialog) -> Void)? = nil,
    cancel: (@MainActor (ClairDialog) -> Void)? = nil
  ) -> ClairDialogPage {
    ClairDialogPage(
      title: SpacesLogic.profileChangeTitle(change.profile.name),
      message: SpacesLogic.profileChangeMessage(change.space.name),
      buttons: [
        ClairDialogButton(
          title: String(localized: "Cancel", bundle: #bundle, comment: "Button that closes a dialog without acting."),
          role: .cancel, action: cancel),
        ClairDialogButton(title: SpacesLogic.profileChangeButton, role: .default, action: confirm),
      ])
  }

  func manageSpaces() {
    guard model.showsSpaces, dialogs.showing == nil else { return }
    ManageSpacesDialog.show(for: self)
  }

  // MARK: OverlayActions

  func find(_ text: String, forward: Bool) {
    model.find?.text = text
    browser?.find(text, forward: forward)
  }

  func closeFind() {
    model.find = nil
    browser?.stopFinding()
  }

  func infobar(_ infobarID: Int, of tabID: TabID, didChoose action: InfobarAction) {
    browser?.infobar(infobarID, tab: tabID, didChoose: action)
  }

  func reloadCrashedPage(of tabID: TabID) {
    // The engine reloads its active tab, which the pane becomes at once.
    focusPane(tabID)
    browser?.reload()
  }
}

/// How a native window looks before its content is added (design D4): no
/// title bar, a full-size content view, and the incognito appearance.
enum WindowStyle {
  static func apply(to window: NSWindow, profileKind: ProfileKind) {
    window.styleMask.formUnion([.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView])
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.toolbar = nil
    window.isMovableByWindowBackground = false
    window.isOpaque = false
    window.backgroundColor = .clear
    window.appearance = profileKind == .incognito ? NSAppearance(named: .darkAqua) : nil
    window.tabbingMode = .disallowed
    window.minSize = NSSize(width: 500, height: 300)
  }
}
