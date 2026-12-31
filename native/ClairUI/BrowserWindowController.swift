// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import os

/// One native browser window (`ClairWindow`). Chromium creates the `NSWindow`
/// and the browser, and keeps the window's delegate; this window controller
/// styles the window, fills it with its content view controller, and keeps
/// `BrowserWindowModel` up to date with what Chromium reports.
final class BrowserWindowController: NSWindowController, ClairWindow, WindowActions, OverlayActions, PeekActions,
  SpacesModelListener, SidebarToggling
{

  /// Every window's controller, for app-wide menus such as Extensions.
  private static let all = NSHashTable<BrowserWindowController>.weakObjects()

  /// Called once each with the next window's controller, once it shows.
  private static var nextOpenWaiters: [(BrowserWindowController) -> Void] = []

  /// Calls `block` with the next window to open, as the import dialog waits
  /// for a window when none is open.
  static func whenNextOpens(_ block: @escaping (BrowserWindowController) -> Void) {
    nextOpenWaiters.append(block)
  }

  /// The main window's controller, or else a visible window's.
  static var main: BrowserWindowController? {
    let open = all.allObjects.filter { $0.browser != nil }
    return open.first { $0.browserWindow === NSApp.mainWindow } ?? open.first { $0.browserWindow.isVisible }
  }

  /// Whether a window that isn't incognito or guest is open.
  static var hasRegularWindow: Bool {
    all.allObjects.contains { $0.browser != nil && $0.model.profileKind == .regular }
  }

  /// The controller of the window that has `tabID`'s page.
  static func holding(_ tabID: TabID) -> BrowserWindowController? {
    all.allObjects.first { $0.browser?.pageView(for: tabID) != nil }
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
  /// The window's content.
  let rootViewController: BrowserRootViewController
  /// The sidebar.
  let sidebar: SidebarViewController
  /// The page's cards, and what shows over the page and the window.
  var pageArea: PageAreaView { rootViewController.pageArea }
  var overlays: WindowOverlaysView { rootViewController.overlays }
  /// The toolbar above the page, and the Peek's; the first is the leading
  /// pane's header while split, the second the trailing pane's.
  let toolbar: PageHeaderView
  let secondToolbar: PageHeaderView
  let peekToolbar: PageHeaderView
  private let preferences: SidebarPreferences
  /// The sidebar's controls, in its root view's coordinates, as it lays
  /// them out now.
  var controlFrames: [AnchorControl: CGRect] { sidebar.sidebarView.controlFrames() }
  private var extensionPopup: ExtensionPopupWindow?
  /// The window's dialogs, for every dialog on it.
  private(set) lazy var dialogs = ClairDialogPresenter(window: browserWindow)
  private lazy var extensionPrompts = ExtensionPromptSheets(dialogs: dialogs) { [weak self] promptID, accepted in
    self?.browser?.answerExtensionPrompt(promptID, accepted: accepted)
  }
  nonisolated(unsafe) private var observers: [any NSObjectProtocol] = []
  /// Dragging the window from the top of the page.
  private let dragPreference: WindowDragPreference
  /// Whether Shift+click opens a Peek.
  private let peekPreference: PeekPreference
  /// Whether the browser controls show in the toolbar.
  let toolbarPreference: ToolbarPreference
  let spaceShortcutPreference: SpaceShortcutPreference
  /// The collapse of pinned sections and the favorites box.
  let pinsPreferences: PinsPreferences
  /// The folder New Folder just added, whose name field shows once it's
  /// listed.
  var pendingNewFolder: FolderID?
  /// Watches the rest of a press once the window server has its window drag.
  private var safetyNetMonitor: Any?
  private var safetyNet = WindowDragSafetyNet()
  /// Behind the window controls while a page is in full screen.
  private let titleBarFill = TitleBarFillView()
  /// Whether the window is in macOS full screen, and neither going into it nor
  /// out of it.
  private var isFullscreenSettled = false
  /// When the link status capsule shows and hides.
  private var statusState = StatusCapsuleState()
  // Split view.
  /// Watches Option and Shift for the link status.
  nonisolated(unsafe) var flagsMonitor: Any?
  /// While a tab the page showed is dragged over it, the tab shown before,
  /// which the page shows in its place and a drop splits with.
  var pageDragStandIn: (dragged: TabID, shown: TabID)?
  /// The window's recent tabs, and a shown tab no list has yet.
  var recents = RecentTabs()
  var pendingRecent: TabID = ClairTabIDNone
  /// Ctrl+Tab's switcher.
  private(set) lazy var tabSwitcher = TabSwitcher(host: self)
  /// The glyphs that fly to the downloads button as downloads start.
  private(set) lazy var downloadFlights = DownloadFlightController(
    overlays: overlays, landing: { [weak self] in self?.downloadLanding ?? .nothing },
    catchLanding: { [weak self] in self?.sidebar.sidebarView.catchDownloadLanding() },
    landingClicked: { [weak self] in self?.showLatestDownload() })
  /// Shows files in Finder; tests set it.
  var finder: any FinderOpener = WorkspaceFinderOpener()
  let downloadsTip: DownloadsTipPresenter
  /// Add Split View and New Tab asked for a new pane, which the command bar
  /// opens on once it's active: the tab to split, and the tabs the window
  /// listed then, by which the pane is told from any other (`SplitLogic
  /// .isNewPane`). The engine makes none when the tab has gone meanwhile.
  var newPaneRequest: (target: TabID, known: Set<TabID>)?
  /// When a closed folder's popover shows and goes, and its panel.
  let folderPopover: FolderPopoverController
  private(set) lazy var folderPopoverPresenter: FolderPopoverPresenter = {
    let presenter = FolderPopoverPresenter(model: model, controller: folderPopover, actions: self)
    presenter.onKeyChange = { [weak self] in self?.windowKeyChanged() }
    return presenter
  }()
  /// The footer's plus menu.
  private(set) lazy var plusMenuPresenter: PlusMenuPresenter = {
    let presenter = PlusMenuPresenter(model: model, actions: self)
    presenter.onKeyChange = { [weak self] in self?.windowKeyChanged() }
    return presenter
  }()
  private var statusTimer: Task<Void, Never>?
  /// Shows and hides the overlays as the model changes.
  private var overlaysEffect: ModelEffect?
  /// Ends the selection of rows as the active tab or the Space changes.
  private var selectionEffect: ModelEffect?
  var selectionPlace: SelectionPlace?
  /// Shows the protected media message as the active tab arrives at a
  /// service, and closes its balloon or its notice as the tab leaves.
  private var protectedMediaEffect: ModelEffect?
  /// Reads the colours of the pages the window shows.
  private var pageColorsEffect: ModelEffect?
  /// What the protected media notice last showed for.
  var protectedMediaNotice: ProtectedMediaMessage?
  /// Opens a page in Safari; tests set it.
  var pageOpener: any PageOpener = WorkspacePageOpener()
  /// Follows the app's running capture of a page.
  private var pageCaptureEffect: ModelEffect?
  /// The capture this window's notice has told of.
  var noticedCapture: UUID?
  /// How the find view opens, once updateOverlays makes it.
  private struct FindOpening {
    /// Whether the field takes the keyboard.
    var takesKeyboard = true
    /// Whether it searches the text it opens with as it appears, which steps
    /// to the next match: not a text Chromium gave it after it opened.
    var searches = true
  }
  private var findOpening = FindOpening()

  /// `spaces` is the app's model of Spaces, `updateBanner` its update banner,
  /// `protectedMedia` its record of the protected media message,
  /// `developerMode` its record of the websites in developer mode,
  /// `contentBlocking` its model of what's blocked and `pageColors` its record
  /// of the pages' colours, the running native layer's when nil.
  init(
    browser: any ClairBrowser, spaces: SpacesModel? = nil, updateBanner: UpdateBannerState? = nil,
    protectedMedia: ProtectedMediaModel? = nil, developerMode: DeveloperModeModel? = nil,
    contentBlocking: ContentBlockingModel? = nil, pageColors: PageColors? = nil, pageCaptures: PageCaptures? = nil,
    preferences: SidebarPreferences = SidebarPreferences(),
    dragPreference: WindowDragPreference = WindowDragPreference(),
    peekPreference: PeekPreference = PeekPreference(), pinsPreferences: PinsPreferences = PinsPreferences(),
    toolbarPreference: ToolbarPreference = ToolbarPreference(),
    spaceShortcutPreference: SpaceShortcutPreference = SpaceShortcutPreference(),
    downloadsTipPreference: DownloadsTipPreference = DownloadsTipPreference()
  ) {
    self.browser = browser
    self.browserWindow = browser.window
    self.preferences = preferences
    self.dragPreference = dragPreference
    self.peekPreference = peekPreference
    self.pinsPreferences = pinsPreferences
    self.toolbarPreference = toolbarPreference
    self.spaceShortcutPreference = spaceShortcutPreference
    downloadsTip = DownloadsTipPresenter(preference: downloadsTipPreference)
    let spaces = spaces ?? NativeLayer.current?.spaces ?? .detached
    let updateBanner = updateBanner ?? NativeLayer.current?.updates?.bannerState ?? .detached
    let model = BrowserWindowModel(
      profileKind: browser.profileKind, isBlank: browser.isBlank, sidebar: preferences.initialState,
      browserID: browser.browserID, shownSpaceID: browser.shownSpaceID, spaces: spaces, updateBanner: updateBanner,
      showsToolbar: toolbarPreference.isOn)
    model.prefersFullURL = toolbarPreference.showsFullURL
    model.spaceShortcutModifier = spaceShortcutPreference.modifier
    if let protectedMedia = protectedMedia ?? NativeLayer.current?.protectedMedia {
      model.protectedMedia = protectedMedia
    }
    if let developerMode = developerMode ?? NativeLayer.current?.developerMode {
      model.developerMode = developerMode
    }
    if let contentBlocking = contentBlocking ?? NativeLayer.current?.contentBlocking {
      model.contentBlocking = contentBlocking
    }
    if let pageCaptures = pageCaptures ?? NativeLayer.current?.pageCaptures { model.pageCaptures = pageCaptures }
    if let pageColors = pageColors ?? NativeLayer.current?.pageColors { model.pageColors = pageColors }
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
      // Once Chromium has set the window up and shown it: a dialog begun
      // before then isn't attached to it, and shows in the screen's corner.
      browserWindow.whenShown { [weak self] in
        guard let self else { return }
        for waiter in waiters { waiter(self) }
      }
    }
    sidebar.start(actions: self)
    folderPopover.presenter = folderPopoverPresenter
    folderPopover.isBlocked = { [weak self] in
      guard let self else { return true }
      // A press, as a drag over the row; a menu; another window, a dialog's
      // sheet or the tab switcher.
      return SystemInput.current.pressedButtons != 0 || self.folderPopoverPresenter.isMenuOpen || self.model.isPlusMenuOpen
        || !self.browserWindow.isKeyForHover || self.browserWindow.attachedSheet != nil
        || self.dialogs.showing != nil || self.tabSwitcher.state.isOpen
    }
    for header in [toolbar, secondToolbar, peekToolbar] { header.actions = self }
    pageArea.card.toolbar = toolbar
    pageArea.secondCard.toolbar = secondToolbar
    pageArea.card.peekToolbar = peekToolbar
    setUpSplitView()
    overlays.onScrimClick = { [weak self] in self?.model.commandBar?.cancel() }
    overlays.onPressOutsideAddress = { [weak self] in self?.model.addressEdit?.bar.cancel() }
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
    // The Peek's buttons, and a click beside it, close or expand it.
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
    model.isWindowKey = SystemInput.current.hasKeyboard(browserWindow)
    model.isWindowVisible = browserWindow.occlusionState.contains(.visible)
    observeWindow()
    downloadFlights.onLanded = { [weak self] in self?.showDownloadsTip() }
    overlaysEffect = ModelEffect { [weak self] in self?.updateOverlays() }
    selectionEffect = ModelEffect { [weak self] in self?.followSelection() }
    setUpWindowDrag()
    spaces.addListener(self)
    model.reloadTabs()
    // The tabs that play already.
    model.mediaPlayers.tabsChanged(Array(switcherTabs.values))
    protectedMediaEffect = ModelEffect { [weak self] in self?.followProtectedMedia() }
    pageColorsEffect = ModelEffect { [weak self] in self?.followPageColors() }
    pageCaptureEffect = ModelEffect { [weak self] in
      _ = self?.model.pageCaptures.running
      ModelEffect.untracked { self?.followPageCapture() }
    }
    refreshPinPreferences()
    observers.append(
      NotificationCenter.default.addObserver(
        forName: PinsPreferences.collapsedDidChange, object: nil, queue: .main
      ) { [weak self] _ in
        // The collapse animates, as in Arc: the rows below slide over the
        // pinned rows that go, and the chevron turns.
        MainActor.assumeIsolated { self?.refreshPinPreferences() }
      })
    // Every way of changing the toolbar preference reaches every window.
    // Posted on the thread that changed the defaults: the main thread for
    // Clair's own changes.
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
    model.findDownloadFile = { [weak self] in self?.browser?.file(ofDownload: $0) }
    model.setDownloads(browser.downloads, progress: browser.downloadProgress)
    stillDidChange()
    activeTabDidChange(browser.activeTabID)
    tabSwitcher.start()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// Reads the toolbar's preferences again; only a change touches the model.
  func refreshToolbarPreference() {
    let isOn = toolbarPreference.isOn
    if model.showsToolbar != isOn {
      model.showsToolbar = isOn
    }
    let showsFullURL = toolbarPreference.showsFullURL
    if model.prefersFullURL != showsFullURL {
      model.prefersFullURL = showsFullURL
    }
  }

  /// Reads the Spaces' shortcut preference again; only a change touches the
  /// model.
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
      center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: browserWindow, queue: .main) {
        [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.model.isWindowVisible = self.browserWindow.occlusionState.contains(.visible)
        }
      })
    observers.append(
      center.addObserver(forName: NSWindow.didMoveNotification, object: browserWindow, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.extensionPopup?.dismiss() }
      })
    for name in [
      NSWindow.didResizeNotification, NSWindow.didEnterFullScreenNotification, NSWindow.willExitFullScreenNotification,
      NSWindow.didExitFullScreenNotification,
    ] {
      observers.append(
        center.addObserver(forName: name, object: browserWindow, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated {
            guard let self else { return }
            switch name {
            case NSWindow.didEnterFullScreenNotification: self.isFullscreenSettled = true
            case NSWindow.willExitFullScreenNotification:
              self.isFullscreenSettled = false
              self.model.isLeavingFullscreen = true
            case NSWindow.didExitFullScreenNotification: self.model.isLeavingFullscreen = false
            default: break
            }
            self.windowFullscreenChanged()
            self.extensionPopup?.dismiss()
          }
        })
    }
  }

  // MARK: macOS full screen

  /// The window whose full screen this one is in: itself, or the one it lies
  /// over as a child window, which is how the engine shows a Space of another
  /// profile there.
  private var fullscreenWindow: NSWindow? {
    if browserWindow.styleMask.contains(.fullScreen) { return browserWindow }
    return browserWindow.parent.flatMap { $0.styleMask.contains(.fullScreen) ? $0 : nil }
  }

  private var isWindowFullscreen: Bool { fullscreenWindow != nil }

  /// The window went into full screen or out of it, or may have: the views
  /// follow the model, and the title bar's parts, which are AppKit's, follow
  /// here.
  private func windowFullscreenChanged() {
    let isFullscreen = isWindowFullscreen
    if model.isWindowFullscreen != isFullscreen { model.isWindowFullscreen = isFullscreen }
    sidebar.placeWindowControls()
    updateTitleBarFill()
  }

  /// Fills the title bar macOS reveals at the top of the screen while a page
  /// is in full screen in this window, or in the one that lies over it: the
  /// full-screen window's own, once it has settled there, since the fill would
  /// show across the page's top as the window grows and shrinks.
  private func updateTitleBarFill() {
    guard let owner = fullscreenWindow?.windowController as? BrowserWindowController, owner !== self else {
      let windows = [browserWindow] + (browserWindow.childWindows ?? [])
      let showsPageAlone = windows.contains {
        ($0.windowController as? BrowserWindowController)?.model.isPageFullscreen == true
      }
      titleBarFill.show(isFullscreenSettled && showsPageAlone, in: browserWindow)
      return
    }
    owner.updateTitleBarFill()
  }

  /// The window, or a folder's popover that stands for it, took the keyboard
  /// or lost it: the window is drawn as key while either has it, and the
  /// popover goes once neither has.
  private func windowKeyChanged() {
    // The engine lays a window over the full-screen one, and shows the one
    // under it again, by making it key.
    windowFullscreenChanged()
    let isKey = browserWindow.isKeyForHover
    model.isWindowKey = isKey
    if SystemInput.current.hasKeyboard(browserWindow) {
      model.mediaPlayers.windowShown()
    } else {
      // Another window or app: the switcher closes without switching.
      tabSwitcher.cancel()
      overlays.addressPanel?.field.keyboardWasTaken()
    }
    if !isKey {
      // The keyboard may be passing between the two.
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.browserWindow.isKeyForHover else { return }
        self.folderPopover.dismiss()
      }
    }
  }

  /// Shows and hides the overlays, a turn after the model changes, and gives
  /// the keyboard to the one that takes it: adding a view and moving the
  /// keyboard aren't layout.
  private func updateOverlays() {
    let model = self.model
    // The command bar, which takes the keyboard here, a turn after the model
    // changed: the engine gives the page the keyboard after it reports a new
    // active tab, which can open the bar.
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
    followAddressEdit()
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
    // The link status, worded with the modifier keys held.
    reportStatus(model.commandBar == nil ? model.wordedStatus : nil, commandBarOpen: model.commandBar != nil)
    // The active tab's infobars and crashed page, or each pane's while
    // split.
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
      // Clair's new tab page over the tab's empty one, or in its place with no
      // tab.
      let isFirst = card === pageArea.card
      if NewTabPageVisibility.shows(
        tab: tab, showsNoTab: isFirst && model.showsNoTab, showsStill: isFirst && model.isShowingStill)
      {
        if card.newTabPageView == nil {
          card.newTabPageView = NewTabPageView(isIncognito: model.profileKind == .incognito)
        }
      } else if card.newTabPageView != nil {
        card.newTabPageView = nil
      }
    }
  }

  // MARK: The link status

  /// Hands Chromium's link status to the capsule's timing rules, once per
  /// change; the command bar hides the capsule at once.
  private func reportStatus(_ text: String?, commandBarOpen: Bool) {
    guard text != statusState.reportedText || (commandBarOpen && statusState.shownText != nil) else { return }
    if commandBarOpen {
      statusState.reset()
    } else {
      statusState.report(text, link: model.statusText, at: ProcessInfo.processInfo.systemUptime)
    }
    applyStatus()
  }

  /// Shows what the capsule's state says, and waits for its next change.
  private func applyStatus() {
    statusTimer?.cancel()
    statusTimer = nil
    if let text = statusState.shownText {
      let capsule: CapsuleLabelView
      if let shown = overlays.statusView {
        capsule = shown
      } else {
        capsule = CapsuleLabelView(text: "", font: CapsuleLabelView.statusFont, identifier: "clair.status")
        capsule.alphaValue = 0
        overlays.statusView = capsule
      }
      // New text, such as the words Option or Shift add, and a whole address
      // take a new width, in the same pass.
      capsule.show(text, address: statusState.link)
      overlays.showsWholeStatus = statusState.showsWhole
      fade(capsule, to: 1)
    } else if let capsule = overlays.statusView {
      fade(capsule, to: 0) { [weak self, weak capsule] in
        guard let self, let capsule, self.statusState.shownText == nil, self.overlays.statusView === capsule else {
          return
        }
        self.overlays.statusView = nil
      }
    }
    if let deadline = statusState.nextDeadline {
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
    // One over the page of each pane, the single page in the first, and
    // hidden while a Peek covers it.
    for (index, strip) in pageArea.dragStrips.enumerated() {
      strip.isEnabled = { [weak self] in
        guard let self else { return false }
        return self.dragPreference.isEnabled && !self.model.isPageFullscreen && !self.isWindowFullscreen
      }
      strip.isOverScrollbar = { [weak self] in
        guard let self, let browser = self.browser else { return false }
        return browser.isPointerOverScrollbar(of: self.model.shownSplit?.paneIDs[index] ?? self.model.activeTabID)
      }
      strip.onDragWindow = { [weak self] event in self?.dragWindow(with: event) }
    }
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

  /// Keeps the page from a press whose window drag didn't start.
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
    // The Peek's container while a Peek shows, so its dialogs centre on it.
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

  func peekWillClose(_ peekID: TabID, picture: NSImage?) {
    guard let shownPeek, shownPeek.peekID == peekID else { return }
    pageArea.card(showing: shownPeek.parentID).peekWillClose(page: picture)
  }

  // MARK: Spaces and their tabs

  func shownSpaceDidChange(
    _ spaceID: SpaceID, from previousSpaceID: SpaceID?, swappedInFor outgoingBrowserID: BrowserID
  ) {
    // The earlier Space's header and rows slide out as the new one's slide
    // in, unless Reduce Motion is on. Nor from a Space that's gone: there's
    // no header to slide out, and no place in the order to tell the side
    // from. A window of another profile that the group swaps in didn't show
    // the earlier Space: it draws it from the model, and takes the outgoing
    // window's sidebar. The engine tells it which window it replaces, before
    // it orders the window in.
    let swappedIn = outgoingBrowserID != ClairBrowserIDNone
    let outgoing = swappedIn ? Self.controller(of: outgoingBrowserID, spaces: model.spaces) : nil
    if let outgoing {
      model.sidebar.width = outgoing.model.sidebar.width
      model.sidebar.isHidden = outgoing.model.sidebar.isHidden
      model.sidebar.isRevealed = false
    }
    // A swipe that ended on this Space, in the window it was made in. One that
    // waits for another Space is over too.
    let swiped = outgoing?.model ?? model
    let swipe = swiped.spaceSwipe.flatMap { end in
      end.spaceID == spaceID ? SpaceSlide.Swipe(offset: end.offset(), speed: end.speed, listTop: end.listTop) : nil
    }
    if swiped.spaceSwipe != nil { swiped.spaceSwipe = nil }
    if let previousSpaceID, previousSpaceID != spaceID, model.showsSpaces, browserWindow.isVisible || swappedIn,
      let previousSpace = model.spaces.space(previousSpaceID),
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    {
      model.spaceSlide = SpaceSlide(
        fromSpace: previousSpace, fromTabs: swappedIn ? model.spaces.tabs(inSpace: previousSpaceID) : model.tabs,
        fromTrailing: SpacesLogic.slidesFromTrailing(to: spaceID, from: previousSpaceID, in: model.spaces.spaces),
        fromItems: model.spaces.pinnedItems(inSpace: previousSpaceID),
        fromCollapsed: pinsPreferences.isCollapsed(previousSpaceID),
        fromHighlighted: swappedIn ? outgoing?.model.highlightedTab ?? ClairTabIDNone : model.highlightedTab,
        width: outgoing?.sidebar.sidebarView.spaceWidth, swipe: swipe)
    } else {
      model.spaceSlide = nil
    }
    model.spaceHeaderEdit = nil
    model.newSpaceForm = nil
    model.renaming = nil
    model.iconEdit = nil
    // A switch closes the command bar (spaces spec, "Showing a Space that has
    // no tab here"), also when no other tab becomes active, as between two
    // Spaces the window shows no tab in. The engine asks for it again after
    // this, where the Space lists no tab.
    cancelCommandBarForEngine()
    outgoing?.cancelCommandBarForEngine()
    model.setShownSpace(spaceID)
    refreshPinPreferences()
    // The recents belong to the window as the user sees it.
    if let outgoing {
      recents = outgoing.recents
      outgoing.model.mediaPlayers.swappedOut(for: model.mediaPlayers)
      recentTabsChanged()
      // The engine reports no change of tab when the Space shows the tab this
      // window had active already, which the list taken over may lack.
      if model.activeTab != nil {
        noteShownTab()
      }
    }
    tabsChanged()
    sidebar.sidebarView.startSpaceSlide()
    if let outgoing {
      takeManageSpaces(from: outgoing)
    }
  }

  /// The window of the browser `browserID`, sharing `spaces`: the one a
  /// swapped-in window replaces.
  private static func controller(of browserID: BrowserID, spaces: SpacesModel) -> BrowserWindowController? {
    all.allObjects.first { $0.browser?.browserID == browserID && $0.model.spaces === spaces }
  }

  /// A dialog follows a swap. When the group swaps from a window with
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
    // A tab in any Space and window.
    model.mediaPlayers.tabChanged(tab)
    model.protectedMedia.tabChanged(tab.tabID, url: tab.url, isPlaying: tab.isPlayingMedia)
    model.pageColors.tabChanged(tab)
    guard model.lists(tab) else { return }
    tabChanged(tab)
  }

  /// A tab in any Space and window: every window tells the one model.
  func spaceTabDidRequestProtectedMedia(_ tab: any ClairTab) {
    model.protectedMedia.tabRequestedProtectedMedia(tab.tabID, url: tab.url, isPlaying: tab.isPlayingMedia)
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
    endIconEditOfUnlisted()
    // A Peek opened, closed or expanded, or a split changed.
    showPages()
    devToolsDidChange()
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
  }

  private func tabChanged(_ tab: any ClairTab) {
    let split = model.shownSplit
    model.updateTab(tab)
    // A split made, changed or ended shows its panes.
    if model.shownSplit != split {
      showPages()
      devToolsDidChange()
    }
    if tab.tabID == model.activeTabID {
      model.reloadStop.loadingChanged(tab.isLoading)
    }
  }

  /// While the engine tells of a change to its tabs, which it can't change again
  /// before the call returns.
  private var isHearingFromEngine = false

  /// Closes the command bar, or ends the edit of a URL, because the engine changed what the window shows.
  private func cancelCommandBarForEngine() {
    isHearingFromEngine = true
    model.commandBar?.cancel()
    model.addressEdit?.bar.cancel()
    isHearingFromEngine = false
  }

  // MARK: The still

  func stillDidChange() {
    guard let browser else { return }
    let wasShowing = model.isShowingStill
    model.setStill(browser.stillTabID, image: browser.stillImage)
    if model.isShowingStill && !wasShowing {
      // The command bar belonged to the page that left.
      cancelCommandBarForEngine()
    }
    pageArea.card.showStill(model.isShowingStill, image: model.stillImage)
    model.reloadStop.loadingChanged(model.activeTab?.isLoading == true)
  }

  func activeTabDidChange(_ tabID: TabID) {
    // The command bar belongs to the tab it opened on; another tab coming to
    // the front, from the command bar or not, closes it.
    let switched = tabID != model.activeTabID
    if switched {
      cancelCommandBarForEngine()
    }
    model.setActiveTab(tabID)
    noteShownTab()
    if switched {
      model.reloadStop.tabSwitched(isLoading: model.activeTab?.isLoading == true)
    }
    showPages()
    devToolsDidChange()
    if switched, let request = newPaneRequest,
      SplitLogic.isNewPane(model.activeTab, of: request.target, known: request.known)
    {
      newPaneRequest = nil
      showCommandBar(mode: .currentTab, onNewPane: tabID)
    }
  }

  /// What the card shows: the active tab's page, or a Peek over its parent's.
  private func showPages() {
    let shown = TabListLogic.shownPeek(activeTabID: model.activeTabID, in: model.allTabs)
    if shown?.peekID != shownPeek?.peekID {
      model.peekConfirm.hide()
    }
    shownPeek = shown
    if model.shownPeek != shown {
      model.shownPeek = shown
    }
    // Each pane its tab's page, a Peek over its parent's; without a split,
    // the first card the active tab's, or a closing Peek's parent's.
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
        [
          (browser?.pageView(for: TabListLogic.loneTab(activeTabID: model.activeTabID, in: model.allTabs)), nil),
          (nil, nil),
        ]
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
      // A trailing pane's Peek, expanded, becomes the first card's page.
      let expands = pageArea.secondCard.isPeeking && pageArea.secondCard.pageView === pages[0].0
      pageArea.secondCard.show(page: nil)
      if let controls = pageArea.secondCard.peekControls {
        pageArea.secondCard.peekControls = nil
        pageArea.secondCard.peekToolbar = nil
        pageArea.card.peekControls = controls
        pageArea.card.peekToolbar = peekToolbar
      }
      pageArea.card.show(page: pages[0].0, behind: pages[0].1)
      if expands { pageArea.card.swell() }
    }
    panes.pagesPlaced()
    followPageCapture()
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
    // The active tab's DevTools docks in its pane.
    let holder = pageArea.card(showing: model.activeTabID)
    let other = holder === pageArea.card ? pageArea.secondCard : pageArea.card
    other.show(devTools: nil, layout: DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false))
    holder.show(devTools: browser.devToolsView, layout: browser.devToolsLayout)
  }

  /// The command bar a press in the sidebar closed: its mode, the tab and the
  /// Space it opened on, and the press's event number, which its release
  /// shares.
  private var commandBarClosedByPress: (mode: CommandBarMode, tabID: TabID, spaceID: SpaceID, eventNumber: Int)?

  /// A press in the sidebar closes the command bar and goes on to the
  /// sidebar, as in Arc.
  private func sidebarPressClosesCommandBar(_ event: NSEvent) {
    guard let open = model.commandBar else { return }
    commandBarClosedByPress = (open.mode, model.activeTabID, model.shownSpaceID, event.eventNumber)
    open.cancel()
    // Out of the window now, not with the next turn's effects: AppKit looks for
    // the press's view after this, and closing a split's new pane moves the
    // command bar over the sidebar.
    if model.commandBar == nil { overlays.commandBarView = nil }
  }

  /// Whether this is "New Tab" or the URL field, clicked while their own
  /// command bar showed: the press closed it, and the click only does that,
  /// as the same shortcut again does. A click that showed another tab or
  /// Space, such as one that lists no tab, opens that one's command bar as
  /// usual.
  private func clickClosedCommandBar(_ mode: CommandBarMode) -> Bool {
    guard let closed = commandBarClosedByPress else { return false }
    commandBarClosedByPress = nil
    guard let event = NSApp.currentEvent, event.type == .leftMouseUp else { return false }
    return event.eventNumber == closed.eventNumber && closed.mode == mode && closed.tabID == model.activeTabID
      && closed.spaceID == model.shownSpaceID
  }

  /// The engine's, for the keys and the menus. For the page's URL, that's the
  /// developer bar's own field where one shows, as in Arc; the same shortcut
  /// again ends the edit, as it closes the command bar.
  func showCommandBar(mode: CommandBarMode) {
    if mode == .currentTab, model.commandBar?.mode != .currentTab, let slot = editableAddress {
      if model.addressEdit?.slot == slot { model.addressEdit?.bar.cancel() } else { editAddress(in: slot) }
      return
    }
    showCommandBar(mode: mode, onNewPane: nil)
  }

  /// The mode the command bar opens in when `mode` is asked for: with no tab
  /// there's none to navigate, so Cmd+L and the URL field open a new one, as
  /// Cmd+T does.
  static func commandBarMode(_ mode: CommandBarMode, showsNoTab: Bool) -> CommandBarMode {
    showsNoTab ? .newTab : mode
  }

  /// Opens the command bar; `newPane` is a split's new pane, which goes with it
  /// when no page is chosen (split-view spec, "Splitting with a new tab").
  private func showCommandBar(mode asked: CommandBarMode, onNewPane newPane: TabID?) {
    guard let browser else { return }
    let mode = Self.commandBarMode(asked, showsNoTab: model.showsNoTab)
    if clickClosedCommandBar(mode) { return }
    if let open = model.commandBar {
      // The same shortcut again closes it, as in Arc.
      open.cancel()
      if open.mode == mode { return }
    }
    model.addressEdit?.bar.cancel()
    let text = mode == .currentTab ? URLDisplay.editingText(for: model.activeTab) : ""
    // Only while the pane is on its new tab page: a page an extension loaded in
    // it meanwhile keeps its place in the history.
    let replacesPage = { [weak self] in
      guard let self, let newPane else { return false }
      return self.model.allTabs.first { $0.tabID == newPane }?.isNewTabPage == true
    }
    model.commandBar = CommandBarModel(
      mode: mode, text: text, pageIcon: mode == .currentTab ? model.activeTab?.favicon : nil,
      replacesPage: replacesPage, splitRoom: { [weak self] in self?.commandBarSplitRoom ?? .noPage }, browser: browser,
      onSplitFull: { [weak self] in self?.showToast(Self.cannotAddPane) }
    ) { [weak self] opened in
      guard let self else { return }
      self.model.commandBar = nil
      if !opened {
        self.browser?.focusPage()
      }
      if let newPane { self.commandBarClosed(onNewPane: newPane, opened: opened) }
    }
  }

  // MARK: The developer bar's URL

  private func header(in slot: PageHeaderSlot) -> PageHeaderView {
    switch slot {
    case .peek: peekToolbar
    case .pane(let index): index == 1 ? secondToolbar : toolbar
    }
  }

  /// The header whose URL Cmd+L edits: the one over the page the window acts
  /// on, while it's a developer bar with room for its URL.
  private var editableAddress: PageHeaderSlot? {
    let header = focusedToolbar
    guard PageHeaderState.content(model: model, slot: header.slot).isDeveloper, !header.isHiddenOrHasHiddenAncestor
    else { return nil }
    return header.isShown(header.host) ? header.slot : nil
  }

  func editAddress(in slot: PageHeaderSlot) {
    guard let browser, let tab = model.tab(inHeader: slot) else { return }
    model.commandBar?.cancel()
    model.addressEdit?.bar.cancel()
    let bar = CommandBarModel(
      mode: .addressBar, text: URLDisplay.editingText(for: tab),
      splitRoom: { [weak self] in self?.commandBarSplitRoom ?? .noPage }, browser: browser,
      onSplitFull: { [weak self] in self?.showToast(Self.cannotAddPane) }
    ) { [weak self] opened in
      guard let self else { return }
      self.model.addressEdit = nil
      // What took the keyboard from the field keeps it.
      if !opened, self.overlays.addressPanel?.field.lostKeyboard != true { self.browser?.focusPage() }
    }
    model.addressEdit = AddressEdit(bar: bar, slot: slot)
  }

  /// Puts the panel over the developer bar whose URL is edited, its field with
  /// the keyboard; or takes it away. The edit ends as its bar goes, as when its
  /// page leaves for a site that isn't in developer mode.
  private func followAddressEdit() {
    let edit = model.addressEdit
    if let edit, !PageHeaderState.content(model: model, slot: edit.slot).isDeveloper {
      ModelEffect.untracked { edit.bar.cancel() }
      return
    }
    guard overlays.addressPanel?.model !== edit?.bar else { return }
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      guard let edit else { return self.overlays.showAddressPanel(nil, over: nil) }
      let panel = DeveloperAddressPanelView(model: edit.bar)
      self.overlays.showAddressPanel(panel, over: self.header(in: edit.slot))
      self.rootViewController.view.layoutSubtreeIfNeeded()
      panel.field.takeKeyboard()
    }
  }

  /// Whether Option+Return in the command bar can split the shown page. A new
  /// tab page isn't one to keep beside another, a split's new pane's included.
  private var commandBarSplitRoom: CommandBarSplitRoom {
    guard shownRowTabID != ClairTabIDNone, model.activeTab?.isNewTabPage != true else { return .noPage }
    return model.shownSplit == nil ? .room : .full
  }

  /// The command bar of the split's new pane `tabID` closed: the pane goes too,
  /// unless a page was chosen for it.
  private func commandBarClosed(onNewPane tabID: TabID, opened: Bool) {
    let tab = model.allTabs.first { $0.tabID == tabID }
    guard SplitLogic.closesNewPane(tab, opened: opened) else { return }
    guard isHearingFromEngine else {
      browser?.close(tab: tabID)
      return
    }
    // The engine is still changing its tabs, as when another one became active,
    // and can close none meanwhile.
    DispatchQueue.main.async { [weak self] in self?.browser?.close(tab: tabID) }
  }

  /// Whether the command bar is open.
  var commandBarIsOpen: Bool { model.commandBar != nil }

  /// Whether the sidebar is hidden, for View › Hide Sidebar's title.
  var isSidebarHidden: Bool {
    model.sidebar.isHidden
  }

  func toggleSidebar() {
    model.sidebar.isHidden.toggle()
    model.sidebar.isRevealed = false
    // Hidden with no tab to show, it stays in, rather than being held out.
    model.sidebar.keptInSpace = model.sidebar.isHidden && model.showsNoTab ? model.shownSpaceID : nil
    preferences.rememberHidden(model.sidebar.isHidden)
  }

  func showQuitConfirmation() {
    guard let host = NativeLayer.current?.host else { return }
    QuitConfirmation.show(on: dialogs, host: host)
  }

  // MARK: Bookmarks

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

  /// Shows find holding `text`, and gives it the keyboard with `focus`.
  /// Chromium calls it to open find, for Cmd+F again, when it shows a tab
  /// whose find is open, and, without `focus`, when it gives a field that
  /// shows another text: the page's selection, or a find pasteboard another
  /// app changed. It searches that text itself.
  func showFind(text: String, focus: Bool) {
    // Its matches would scroll a page that's being captured.
    if isActivePageCaptured {
      browser?.stopFinding()
      return
    }
    if model.find == nil {
      // The view is made a turn later, in updateOverlays.
      model.find = FindState(text: text)
      findOpening = FindOpening(takesKeyboard: focus, searches: true)
    } else if let view = overlays.findView {
      // Cmd+F again, wherever the keyboard is: the field takes it with its
      // text selected, and keeps what the user typed, which is Chromium's
      // text too.
      if view.show(text, takesKeyboard: focus) {
        model.find?.text = text
      }
    } else if focus {
      findOpening.takesKeyboard = true
    } else {
      // A text Chromium gives before the view is made, such as the page's
      // selection on Cmd+F: the view opens with it and doesn't search it,
      // since Chromium has.
      model.find?.text = text
      findOpening.searches = false
    }
  }

  /// Whether the command bar is open with something the user did in it.
  var commandBarIsTouched: Bool {
    model.commandBar?.isTouched ?? false
  }

  /// Whether the find field has the keyboard, which Chromium keeps for the
  /// tab it leaves.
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
    model.statusModifiers = SystemInput.current.modifiers
  }

  /// A short confirmation, Clair's own or one Chromium shows as a toast: a
  /// notice as any other, in a small capsule.
  func showToast(_ message: String) {
    model.notice.show(Notice(text: message, look: .capsule, identifier: Self.toastID))
  }

  static let toastID = "clair.toast"

  func pageFullscreenDidChange(_ fullscreen: Bool) {
    model.isPageFullscreen = fullscreen
    updateTitleBarFill()
    // Esc ends page full screen only when it reaches the page, so the page
    // takes the keyboard from the sidebar or an overlay.
    if fullscreen {
      model.commandBar?.cancel()
      model.addressEdit?.bar.cancel()
      if model.find != nil {
        browser?.stopFinding()
      }
      browser?.focusPage()
    }
  }

  /// Chromium's exclusive-access notices, such as "To exit full screen,
  /// press [esc]", in the same popup as Copy URL's and for as long. Nil hides
  /// the notice only while it still shows, when its mode ends.
  func showExclusiveAccessNotice(_ text: String?) {
    model.exclusiveAccessNotice = text
    if let text {
      model.notice.show(Notice(text: text, identifier: Self.fullscreenNoticeID))
    } else if model.notice.notice?.identifier == Self.fullscreenNoticeID {
      model.notice.hide()
    }
  }

  /// Whether it still shows: its time may have passed, or another notice
  /// taken its place.
  var showsExclusiveAccessNotice: Bool {
    model.notice.isShown && model.notice.notice?.identifier == Self.fullscreenNoticeID
  }

  static let fullscreenNoticeID = "clair.fullscreenNotice"

  /// The page's zoom level alone. A further zoom updates the popup showing.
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
  /// header's, or the Peek's toolbar's, asked now.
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

  /// Whether the header of the page the window acts on shows above it: not
  /// while a page is in full screen.
  private var isToolbarShown: Bool {
    model.showsActiveHeader && !model.isPageFullscreen
  }

  func extensionActionsDidChange(_ actions: [any ClairExtensionAction]) {
    model.setExtensionActions(actions)
  }

  func showExtensionPopup(_ view: NSView, size: NSSize, extension extensionID: String, anchor: AnchorKind) {
    extensionPopup?.dismiss(notify: false)
    let anchorRect = self.anchor(for: anchor, indicator: [], extensionID: extensionID).rect
    let name = model.extensionActions.first { $0.extensionID == extensionID }?.name ?? ""
    // While the toolbar shows, every popup opens at the same place over it,
    // the focused pane's in a split, as in Arc; its tile still closes it.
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

  func browserDidClose() {
    // The pages belong to Chromium; let go of them and of the browser.
    model.spaces.removeListener(self)
    model.commandBar?.cancel()
    model.addressEdit?.bar.cancel()
    // The site-controls popover closes with its button: its anchor stays in
    // the window that's closing.
    model.siteControlsPopover = nil
    downloadsTip.close()
    closeExtensionPopup()
    dialogs.cancelAll()
    pageArea.card.show(page: nil)
    pageArea.secondCard.show(page: nil)
    pageArea.card.showStill(false, image: nil)
    removeSafetyNet()
    tabSwitcher.stop()
    pageArea.card.show(devTools: nil, layout: DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false))
    browser = nil
    // Another window may have taken the tab being captured.
    followPageCapture()
  }

  // MARK: WindowActions

  func plusMenuPress(_ press: IconButton.Press, on button: NSView) {
    plusMenuPresenter.press(press, on: button)
  }

  // The update banner.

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
    // A tab with a Peek shows with its Peek.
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

  // MARK: The media player

  func setMediaPlaying(_ playing: Bool, tab: TabID) {
    if playing { model.spaces.playMedia(tab: tab) } else { model.spaces.pauseMedia(tab: tab) }
  }

  func changeMediaTrack(toNext next: Bool, tab: TabID) {
    if next { model.spaces.nextMediaTrack(tab: tab) } else { model.spaces.previousMediaTrack(tab: tab) }
  }

  /// Another browser may hold a card's tab, another window's or the same
  /// window's for another profile: that one mutes it.
  func setMediaMuted(_ muted: Bool, tab: TabID) {
    let holder = model.mediaPlayers.tab(tab).flatMap { Self.controller(of: $0.browserID, spaces: model.spaces) }
    (holder ?? self).browser?.setMuted(muted, tab: tab)
  }

  /// Back to a card's tab, in this window whatever its Space: a tab another
  /// window holds comes here.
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
    // engine's.
    guard model.listsOwnTabsOnly else {
      browser?.move(tab: tab, to: index)
      return
    }
    // An incognito, guest or blank window's index counts its own tabs; the engine
    // counts the Space's, which its other windows' tabs share.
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

  func openNearestPage(_ direction: HistoryDirection, _ disposition: OpenDisposition) {
    historyMenu(direction)?.openNearest(disposition)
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

  func setContentBlocked(_ blocked: Bool, site: String) {
    model.contentBlocking.setExcluded(!blocked, site: site)
    browser?.reload()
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

  /// The sidebar's URL field and the toolbar's host open the command bar, also
  /// beside a developer bar.
  func editURL() {
    showCommandBar(mode: .currentTab, onNewPane: nil)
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

  func showSiteInfo() {
    browser?.showPageInfo(at: .siteInfo, indicator: [])
  }

  func toggleDevTools(_ panel: DevToolsPanel) {
    browser?.toggleDevTools(panel)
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

  func setToolbarShown(_ shown: Bool) {
    toolbarPreference.isOn = shown
    // Every window hears the change; this one needn't wait for it.
    refreshToolbarPreference()
  }

  func setFullURLShown(_ shown: Bool) {
    toolbarPreference.showsFullURL = shown
    refreshToolbarPreference()
  }

  // MARK: SpaceActions

  func showSpace(_ spaceID: SpaceID) {
    guard model.showsSpaces else { return }
    model.newSpaceForm = nil
    browser?.showSpace(spaceID)
  }

  func moveAllTabs(toSpace spaceID: SpaceID) {
    guard model.isBlank else { return }
    browser?.moveAllTabs(toSpace: spaceID)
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

  /// Reveals a hidden sidebar over the page for the New Space form, a
  /// Space's name field or an icon's picker, and leaves it hidden: it stays
  /// out while they're up (`BrowserWindowModel.sidebarHold`). Before any
  /// shows, so that the sidebar is in its panel when a field takes the
  /// keyboard.
  func revealSidebarForEditing() {
    if model.sidebar.isHidden, !model.sidebar.isRevealed {
      model.sidebar.isRevealed = true
    }
  }

  func beginNewSpace() {
    guard model.showsSpaces else { return }
    revealSidebarForEditing()
    model.spaceHeaderEdit = nil
    model.iconEdit = nil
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
    // A Space that lists no tab opens with none, and the command bar.
    browser?.showSpace(spaceID)
  }

  func beginRenamingSpace() {
    guard model.shownSpace != nil else { return }
    revealSidebarForEditing()
    model.newSpaceForm = nil
    model.iconEdit = nil
    model.spaceHeaderEdit = .renaming
  }

  func beginChangingSpaceIcon() {
    guard model.shownSpace != nil else { return }
    revealSidebarForEditing()
    model.newSpaceForm = nil
    model.iconEdit = nil
    model.spaceHeaderEdit = .icon
  }

  /// The Space's name field ended, and the icon picker closed.
  func endEditingSpaceHeader() {
    model.spaceHeaderEdit = nil
    returnKeyboardToPage()
  }

  /// Gives the page the keyboard once a field in the sidebar has ended its
  /// edit, unless something else has taken it: otherwise AppKit leaves it with the window, and keys go
  /// nowhere. It waits a turn, for the field to leave the window and for a
  /// click that ended the edit to put the keyboard where it goes, and then
  /// acts only while the window, or the sidebar's field that was being
  /// edited, still has it: a field elsewhere, such as find, keeps it.
  func returnKeyboardToPage() {
    let editing = (browserWindow.firstResponder as? NSTextView)?.delegate as? NSView
    let edited = editing.flatMap { $0.isDescendant(of: sidebar.view) ? $0 : nil }
    Task { @MainActor [weak self, weak edited] in
      guard let self else { return }
      let responder = self.browserWindow.firstResponder
      let isTheEditedField = edited != nil && (responder as? NSTextView)?.delegate === edited
      // A page's view Chromium has hidden for another's: a popover gives the
      // keyboard back to the view that had it as it opened, and the balloon
      // opens as another site's page starts to load, whose view is new.
      let isAHiddenPage =
        (responder as? NSView).map { $0.isDescendant(of: self.pageArea) && $0.isHiddenOrHasHiddenAncestor } ?? false
      guard responder === self.browserWindow || isTheEditedField || isAHiddenPage else { return }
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
    // The window follows its active tab; moving any other tab leaves it, and
    // says where the tab went.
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

  // MARK: Profiles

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

/// How a native window looks before its content is added: no title bar, a
/// full-size content view, and the incognito appearance.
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
