// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import os

/// One native browser window (`ClairWindow`, design D3 and D4). Chromium
/// creates the `NSWindow` and the browser; this styles the window, fills it,
/// and keeps `BrowserWindowModel` up to date with what Chromium reports.
final class BrowserWindowController: NSObject, ClairWindow, SidebarActions, OverlayActions, PeekActions,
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
    return open.first { $0.window === NSApp.mainWindow } ?? open.first { $0.window.isVisible }
  }

  /// The key window's controller, if a browser window is key.
  static var key: BrowserWindowController? {
    all.allObjects.first { $0.browser != nil && $0.window === NSApp.keyWindow }
  }

  /// The browser, until Chromium closes the window.
  private(set) var browser: (any ClairBrowser)?
  let window: NSWindow
  let model: BrowserWindowModel
  let rootView: BrowserRootView
  /// The sidebar (migrate-sidebar-to-appkit D22).
  let sidebar: SidebarViewController
  /// The toolbar above the page, and the Peek's (add-page-toolbar D2, D3);
  /// the first is the leading pane's header while split, the second the
  /// trailing pane's (add-split-view D9).
  private let toolbarHost: NSHostingView<PageToolbar>
  private let secondToolbarHost: NSHostingView<PageToolbar>
  private let peekToolbarHost: NSHostingView<PageToolbar>
  private let preferences: SidebarPreferences
  /// The sidebar's controls, in its root view's coordinates.
  private(set) var controlFrames: [AnchorControl: CGRect] = [:]
  /// The toolbar's controls, in its hosting view's coordinates, apart from
  /// the sidebar's, whose stale frames mustn't win (add-page-toolbar D6).
  private var toolbarFrames: [AnchorControl: CGRect] = [:]
  /// The pane whose header reported `toolbarFrames`.
  private var toolbarFramesPane = 0
  private var extensionPopup: ExtensionPopupWindow?
  /// Centres a split's divider when it's double-clicked.
  let splitRatioAnimator = SplitRatioAnimator()
  /// The window's dialogs (add-clair-dialogs D1), for every dialog on it.
  private(set) lazy var dialogs = ClairDialogPresenter(window: window)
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
  /// The collapse of pinned sections and the favorites box
  /// (add-pinned-tabs-and-favorites D11).
  let pinsPreferences: PinsPreferences
  /// The folder New Folder just added, whose name field shows once it's
  /// listed (add-tab-folders D6).
  var pendingNewFolder: FolderID?
  /// Watches the rest of a press once the window server has its window drag.
  private var safetyNetMonitor: Any?
  private var safetyNet = WindowDragSafetyNet()
  /// Watches for Delete while the command bar is open.
  private var commandBarKeyMonitor: Any?
  /// When the link status capsule shows and hides.
  private var statusState = StatusCapsuleState()
  // Split view (add-split-view design D8, D13a, D13b).
  /// Watches Option and Shift for the link status.
  nonisolated(unsafe) var flagsMonitor: Any?
  /// A closed pin dropped on the page, which splits once its page opens.
  var pendingPinSplit: (pinID: PinID, then: (TabID) -> Void)?
  /// The window's recent tabs, and a shown tab no list has yet
  /// (add-tab-switcher-and-tabs-menu D1).
  var recents = RecentTabs()
  var pendingRecent: TabID = ClairTabIDNone
  /// Ctrl+Tab's switcher (D2).
  private(set) lazy var tabSwitcher = TabSwitcher(host: self)
  /// Add Split View and New Tab open the command bar on the new pane once
  /// it's active.
  var opensCommandBarOnNewPane = false
  private var statusTimer: Task<Void, Never>?

  /// `spaces` is the app's model of Spaces, and `updateBanner` its update
  /// banner, the running native layer's when nil.
  init(
    browser: any ClairBrowser, spaces: SpacesModel? = nil, updateBanner: UpdateBannerState? = nil,
    preferences: SidebarPreferences = SidebarPreferences(),
    dragPreference: WindowDragPreference = WindowDragPreference(),
    peekPreference: PeekPreference = PeekPreference(), pinsPreferences: PinsPreferences = PinsPreferences(),
    toolbarPreference: ToolbarPreference = ToolbarPreference()
  ) {
    self.browser = browser
    self.window = browser.window
    self.preferences = preferences
    self.dragPreference = dragPreference
    self.peekPreference = peekPreference
    self.pinsPreferences = pinsPreferences
    self.toolbarPreference = toolbarPreference
    let spaces = spaces ?? NativeLayer.current?.spaces ?? .detached
    let updateBanner = updateBanner ?? NativeLayer.current?.updates?.bannerState ?? .detached
    let model = BrowserWindowModel(
      profileKind: browser.profileKind, sidebar: preferences.initialState, browserID: browser.browserID,
      shownSpaceID: browser.shownSpaceID, spaces: spaces, updateBanner: updateBanner,
      showsToolbar: toolbarPreference.isOn)
    self.model = model
    sidebar = SidebarViewController(model: model)
    toolbarHost = NSHostingView.edgeToEdge(rootView: PageToolbar(model: model, slot: .pane(0), actions: nil))
    secondToolbarHost = NSHostingView.edgeToEdge(rootView: PageToolbar(model: model, slot: .pane(1), actions: nil))
    peekToolbarHost = NSHostingView.edgeToEdge(rootView: PageToolbar(model: model, slot: .peek, actions: nil))
    rootView = BrowserRootView(model: model, sidebar: sidebar.view)
    super.init()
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
    for host in [toolbarHost, secondToolbarHost, peekToolbarHost] {
      host.rootView = PageToolbar(model: model, slot: host.rootView.slot, actions: self)
      // The toolbar is laid out by the card, not sized by its content.
      host.sizingOptions = []
    }
    rootView.card.toolbar = toolbarHost
    rootView.secondCard.toolbar = secondToolbarHost
    rootView.card.peekToolbar = peekToolbarHost
    setUpSplitView()
    rootView.onScrimClick = { [weak self] in self?.model.commandBar?.cancel() }
    rootView.onSidebarPressUnderCommandBar = { [weak self] event in self?.sidebarPressClosesCommandBar(event) }
    rootView.onCopyURL = { [weak self] in self?.copyURL() }
    rootView.canCopyURL = { [weak self] in
      guard let tab = self?.model.activeTab else { return false }
      return TabListLogic.link(of: tab) != nil && !tab.isNewTabPage
    }
    // The popup in the card's corner stays; it's empty while nothing shows.
    let noticeHost = SelfSizingHostingView(rootView: NoticePopupView(state: model.notice))
    noticeHost.hitInset = NoticePopupView.margin
    rootView.noticeHost = noticeHost
    noticeHost.rootView = NoticePopupView(state: model.notice) { [weak self, weak noticeHost] url in
      guard self != nil, let noticeHost else { return }
      NSSharingServicePicker(items: [url]).show(relativeTo: noticeHost.bounds, of: noticeHost, preferredEdge: .minY)
    }
    rootView.resizeHandle.currentWidth = { [weak model] in model?.sidebar.width ?? SidebarState.defaultWidth }
    rootView.resizeHandle.onResize = { [weak self] width, done in
      guard let self else { return }
      self.model.sidebar.width = max(width, self.model.windowControls.narrowestSidebar)
      if done { self.preferences.remember(self.model.sidebar) }
    }
    // The Peek's buttons, and a click beside it, close or expand it
    // (add-peek design D4).
    let peekControls = NSHostingView(rootView: PeekControlsView(confirm: model.peekConfirm, model: model, actions: self))
    // Near the window's top edge the title bar's safe area pushed the
    // buttons about 10 pt down from Arc's place.
    peekControls.safeAreaRegions = []
    peekControls.sizingOptions = []
    rootView.card.peekControls = peekControls
    for card in [rootView.card, rootView.secondCard] {
      card.peekClickCatcher.onClick = { [weak self] in self?.closePeek() }
      card.onConfirmDirectionChange = { [weak model] towardPeek in
        model?.peekConfirm.growsTowardPeek = towardPeek
      }
    }
    WindowStyle.apply(to: window, profileKind: browser.profileKind)
    window.contentView = rootView
    model.isWindowKey = window.isKeyWindow
    observeWindow()
    observeOverlays()
    setUpWindowDrag()
    spaces.addListener(self)
    model.reloadTabs()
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
          MainActor.assumeIsolated { self?.refreshToolbarPreference() }
        } else {
          DispatchQueue.main.async { self?.refreshToolbarPreference() }
        }
      })
    model.setExtensionActions(browser.extensionActions)
    model.setDownloads(browser.downloads, progress: browser.downloadProgress)
    stillDidChange()
    activeTabDidChange(browser.activeTabID)
    tabSwitcher.start()
  }

  /// Reads the toolbar preference again; only a change touches the model.
  func refreshToolbarPreference() {
    let isOn = toolbarPreference.isOn
    if model.showsToolbar != isOn {
      model.showsToolbar = isOn
    }
  }

  private func observeWindow() {
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      observers.append(
        center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated {
            guard let self else { return }
            self.model.isWindowKey = self.window.isKeyWindow
            // Another window or app: the switcher closes without switching.
            if !self.window.isKeyWindow {
              self.tabSwitcher.cancel()
            }
            self.offerCommandBarIfNew()
          }
        })
    }
    observers.append(
      center.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.extensionPopup?.dismiss() }
      })
    for name in [NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification,
                 NSWindow.didExitFullScreenNotification] {
      observers.append(
        center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated {
            guard let self else { return }
            self.model.isWindowFullscreen = self.isWindowFullscreen
            self.rootView.needsLayout = true
            self.extensionPopup?.dismiss()
          }
        })
    }
  }

  /// Shows and hides the overlays as the model changes.
  private func observeOverlays() {
    withObservationTracking {
      updateOverlays()
    } onChange: { [weak self] in
      Task { @MainActor in self?.observeOverlays() }
    }
  }

  private func updateOverlays() {
    let model = self.model
    // The command bar.
    if let commandBar = model.commandBar {
      if (rootView.commandBarHost as? NSHostingView<CommandBarView>)?.rootView.model !== commandBar {
        // Lays the window out again as results come and go, so the panel
        // keeps its top and grows downwards (design D18).
        let host = SelfSizingHostingView(rootView: CommandBarView(model: commandBar))
        rootView.commandBarHost = host
        window.makeFirstResponder(host)
      }
    } else if rootView.commandBarHost != nil {
      rootView.commandBarHost = nil
    }
    // Only keyword mode needs Delete watched (see leavesKeywordMode).
    if model.commandBar?.keywordName != nil {
      startCommandBarKeyMonitor()
    } else {
      stopCommandBarKeyMonitor()
    }
    // Find.
    if model.find != nil {
      if rootView.findHost == nil {
        let host = NSHostingView.edgeToEdge(rootView: FindFieldView(model: model, actions: self))
        rootView.findHost = host
        window.makeFirstResponder(host)
      }
    } else if rootView.findHost != nil {
      rootView.findHost = nil
    }
    settleSplitRatio()
    // The link status, worded with the modifier keys held (add-split-view
    // D13a).
    reportStatus(model.commandBar == nil ? model.wordedStatus : nil, commandBarOpen: model.commandBar != nil)
    // Toasts.
    if let toast = model.toast {
      rootView.toastHost = NSHostingView(
        rootView: CapsuleText(text: toast.message, font: .system(size: 13, weight: .medium), identifier: "clair.toast"))
    } else if rootView.toastHost != nil {
      rootView.toastHost = nil
    }
    // The active tab's infobars and crashed page, or each pane's while
    // split (add-split-view D3).
    let split = model.shownSplit
    let paneTabs: [(PageCardView, (any ClairTab)?)] =
      split.map { split in
        [rootView.card, rootView.secondCard].enumerated().map { index, card in
          let paneID = split.paneIDs[index]
          let shown = model.shownPeek?.parentID == paneID ? model.peekTab : model.allTabs.first { $0.tabID == paneID }
          return (card, shown)
        }
      } ?? [(rootView.card, model.activeTab), (rootView.secondCard, nil)]
    for (card, tab) in paneTabs {
      if let tab, !tab.infobars.isEmpty {
        card.infobarView = NSHostingView.edgeToEdge(rootView: InfobarsView(tab: tab, actions: self))
      } else if card.infobarView != nil {
        card.infobarView = nil
      }
      if let tab, tab.isCrashed {
        let crashed = CrashedPageView(tabID: tab.tabID, actions: self)
        if let host = card.crashedView as? NSHostingView<CrashedPageView> {
          if host.rootView.tabID != tab.tabID { host.rootView = crashed }
        } else {
          card.crashedView = NSHostingView.edgeToEdge(rootView: crashed)
        }
      } else if card.crashedView != nil {
        card.crashedView = nil
      }
      // Clair's new tab page over the tab's empty one
      // (add-new-tab-page-shortcuts D3).
      let showsStill = card === rootView.card && model.isShowingStill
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
      let capsule = CapsuleText(text: text, identifier: "clair.status")
      if let host = rootView.statusHost as? SelfSizingHostingView<CapsuleText> {
        host.rootView = capsule
        // New text, such as the words Option or Shift add, takes a new width,
        // and the pane holding the link may have changed.
        rootView.needsLayout = true
        fade(host, to: 1)
      } else {
        let host = SelfSizingHostingView(rootView: capsule)
        host.tracksWidth = true
        host.alphaValue = 0
        rootView.statusHost = host
        fade(host, to: 1)
      }
    } else if let host = rootView.statusHost {
      fade(host, to: 0) { [weak self, weak host] in
        guard let self, let host, self.statusState.shownText == nil, self.rootView.statusHost === host else { return }
        self.rootView.statusHost = nil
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
    // A window closed while the divider centres suspends the display link
    // rather than invalidating it, which would keep it and the animator.
    splitRatioAnimator.stop()
  }

  // MARK: Dragging the window from the top of the page

  private func setUpWindowDrag() {
    let strip = rootView.card.dragStrip
    strip.isEnabled = { [weak self] in
      guard let self else { return false }
      return self.dragPreference.isEnabled && !self.model.isPageFullscreen && !self.isWindowFullscreen
    }
    strip.onDragWindow = { [weak self] event in self?.dragWindow(with: event) }
    rootView.topInset.onDoubleClick = { [weak self] in self?.titleBarDoubleClicked() }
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
    window.performDrag(with: event)
  }

  /// Keeps the page from a press whose window drag didn't start (design D1,
  /// step 3).
  private func keepsFromPage(_ event: NSEvent) -> Bool {
    guard event.window === window else { return false }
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

  /// Delete in the command bar's empty field leaves keyword mode, as in the
  /// omnibox. The field editor takes Delete before SwiftUI's key handlers
  /// and shortcuts see it, so it's caught here, before the window sends it.
  private func startCommandBarKeyMonitor() {
    guard commandBarKeyMonitor == nil else { return }
    commandBarKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      let handled = MainActor.assumeIsolated { self?.leavesKeywordMode(event) ?? false }
      return handled ? nil : event
    }
  }

  private func stopCommandBarKeyMonitor() {
    if let commandBarKeyMonitor {
      NSEvent.removeMonitor(commandBarKeyMonitor)
    }
    commandBarKeyMonitor = nil
  }

  private func leavesKeywordMode(_ event: NSEvent) -> Bool {
    // A fresh press of Delete (kVK_Delete, 51) without modifiers: holding
    // Delete to clear the query stops at the empty field.
    guard event.window === window, event.keyCode == 51, !event.isARepeat,
      event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]),
      let commandBar = model.commandBar, let host = rootView.commandBarHost,
      // In the command bar's own field, not another one such as Find, and
      // not while an input method is composing text there.
      let editor = window.firstResponder as? NSTextView,
      (editor.delegate as? NSView)?.isDescendant(of: host) == true,
      !editor.hasMarkedText(), editor.string.isEmpty
    else {
      return false
    }
    return commandBar.deleteBackwardInEmptyField()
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
    rootView.card.activeContainer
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
    if let previousSpaceID, previousSpaceID != spaceID, model.showsSpaces, window.isVisible || swappedIn,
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
      recentTabsChanged()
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
    finishPendingPinSplit()
  }

  func favoritesDidChange(_ profileID: ProfileID) {
    guard profileID == model.profileID, model.showsPins else {
      recentTabsChanged()
      return
    }
    pinsChanged()
    tabsChanged()
    recentTabsChanged()
    finishPendingPinSplit()
  }

  /// The window's rows were added, closed or moved, or it shows another
  /// Space.
  private func tabsChanged() {
    // A Peek opened, closed or expanded, or a split changed.
    showPages()
    devToolsDidChange()
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
    rootView.loadingIndicator.loadingChanged(model.activeTab?.isLoading == true)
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
      rootView.loadingIndicator.loadingChanged(tab.isLoading)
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
    guard offersCommandBar, window.isKeyWindow, let tab = model.activeTab else { return }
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
    rootView.card.showStill(model.isShowingStill, image: model.stillImage)
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
    rootView.loadingIndicator.loadingChanged(model.activeTab?.isLoading == true)
  }

  func activeTabDidChange(_ tabID: TabID) {
    // The command bar belongs to the tab it opened on; another tab coming to
    // the front, from the command bar or not, closes it.
    let switched = tabID != model.activeTabID
    if switched {
      model.commandBar?.cancel()
    }
    model.setActiveTab(tabID)
    noteShownTab()
    if switched {
      model.reloadStop.tabSwitched(isLoading: model.activeTab?.isLoading == true)
      rootView.loadingIndicator.tabSwitched(isLoading: model.activeTab?.isLoading == true)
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
    if let split = model.shownSplit {
      // add-split-view D3: each pane its tab's page, a Peek over its
      // parent's. The card losing a page goes first, so the one taking it
      // keeps it.
      let cards = [rootView.card, rootView.secondCard]
      let pages = split.paneIDs.map { paneID -> (NSView?, NSView?) in
        if let shown, shown.parentID == paneID {
          return (browser?.pageView(for: shown.peekID), browser?.pageView(for: paneID))
        }
        return (browser?.pageView(for: paneID), nil)
      }
      // A card taking a page the other card holds goes first, so the page
      // moves once, rather than leaving its card and coming back.
      let takes = cards.indices.map { index in
        [pages[index].0, pages[index].1].contains { $0?.isDescendant(of: cards[1 - index]) == true }
      }
      for index in takes[1] && !takes[0] ? [1, 0] : [0, 1] {
        cards[index].show(page: pages[index].0, behind: pages[index].1)
      }
      // The Peek's buttons go with its card.
      let peeking = cards.first { $0.isPeeking } ?? rootView.card
      if let controls = rootView.card.peekControls ?? rootView.secondCard.peekControls, controls.superview !== peeking {
        cards.forEach { if $0 !== peeking { $0.peekControls = nil } }
        peeking.peekControls = controls
        peeking.peekToolbar = peekToolbarHost
      }
    } else {
      rootView.secondCard.show(page: nil)
      if let controls = rootView.secondCard.peekControls {
        rootView.secondCard.peekControls = nil
        rootView.card.peekControls = controls
        rootView.card.peekToolbar = peekToolbarHost
      }
      if let shown {
        rootView.card.show(page: browser?.pageView(for: shown.peekID), behind: browser?.pageView(for: shown.parentID))
      } else {
        rootView.card.show(page: browser?.pageView(for: model.activeTabID), behind: nil)
      }
    }
    rootView.needsLayout = true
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
    let holder = rootView.card(showing: model.activeTabID)
    let other = holder === rootView.card ? rootView.secondCard : rootView.card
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
    preferences.remember(model.sidebar)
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
    TitleBarDoubleClickAction.current().perform(on: window)
  }

  func showFind(text: String) {
    if model.find == nil {
      model.find = FindState(text: text)
    } else {
      model.findFocusRequest += 1
      if let host = rootView.findHost {
        window.makeFirstResponder(host)
      }
    }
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
    rootView.layoutSubtreeIfNeeded()
    return anchorResolver.anchor(for: kind, indicator: indicator, extensionID: extensionID)
  }

  /// The controls' frames, each source's in window coordinates, and where
  /// the window shows them now.
  var anchorResolver: AnchorResolver {
    var controls: [AnchorControl: CGRect] = [:]
    for (control, frame) in controlFrames {
      controls[control] = sidebar.view.convert(frame, to: nil)
    }
    var toolbarControls: [AnchorControl: CGRect] = [:]
    let reportingHost = toolbarFramesPane == 1 ? secondToolbarHost : toolbarHost
    for (control, frame) in toolbarFrames {
      toolbarControls[control] = reportingHost.convert(frame, to: nil)
    }
    return AnchorResolver(
      sidebarInPlace: model.sidebar.isShownInPlace && !model.isPageFullscreen && !isWindowFullscreen,
      controls: controls,
      card: rootView.convert(rootView.focusedCard.frame, to: nil),
      toolbarShown: isToolbarShown, toolbarControls: toolbarControls, prefersSidebar: model.bubblesInSidebar)
  }

  /// Whether the toolbar shows above the page: not while a page is in full
  /// screen.
  private var isToolbarShown: Bool {
    model.showsPageHeader && !model.isPageFullscreen
  }

  private var isWindowFullscreen: Bool {
    window.styleMask.contains(.fullScreen)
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
      page: view, size: size, name: name, parent: window, anchor: anchorRect, placement: placement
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

  func downloadProgressDidChange(_ progress: DownloadProgress) {
    model.setDownloadProgress(progress)
  }

  func browserDidClose() {
    // The pages belong to Chromium; let go of them and of the browser.
    model.spaces.removeListener(self)
    model.commandBar?.cancel()
    closeExtensionPopup()
    dialogs.cancelAll()
    rootView.card.show(page: nil)
    rootView.secondCard.show(page: nil)
    rootView.card.showStill(false, image: nil)
    removeSafetyNet()
    stopCommandBarKeyMonitor()
    tabSwitcher.stop()
    rootView.card.show(devTools: nil, layout: DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false))
    browser = nil
  }

  // MARK: SidebarActions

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

  private func copyToPasteboard(_ text: String) {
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

  func openDownloadsPage() {
    if let url = URL(string: "chrome://downloads/") {
      browser?.open(url, disposition: .newForegroundTab)
    }
  }

  func controlFramesChanged(_ frames: [AnchorControl: CGRect]) {
    controlFrames = frames
  }

  func toolbarControlFramesChanged(_ frames: [AnchorControl: CGRect], pane: Int) {
    // The focused pane's header holds the bubbles' controls.
    let focused = model.shownSplit?.focusedIndex ?? 0
    guard pane == focused else { return }
    toolbarFramesPane = pane
    toolbarFrames = frames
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

  func endEditingSpaceHeader() {
    model.spaceHeaderEdit = nil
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
