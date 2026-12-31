// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The page toolbar, a split's pane headers and the Peek's toolbar in AppKit:
/// what each shows, in what order and alignment, what it leaves out as it
/// narrows, what its clicks and menus do, the frames bubbles hang from, and
/// the Site Control Center closing when its button goes away.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct PageHeaderTests {
  private let host = FakeHost()
  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  /// The windows of headers made on their own, kept until the tests end.
  private static var windows: [NSWindow] = []

  init() {
    // Each test's own preferences: the tests run side by side, and every
    // window reads the toolbar preference again when any defaults change, so
    // one test hiding the toolbar would hide another's.
    let defaults = UserDefaults(suiteName: "ClairUITests.PageHeader.\(UUID().uuidString)")!
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = true
    browser = FakeBrowser(host: host)
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, developerMode: .fake(defaults),
      preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), pinsPreferences: PinsPreferences(defaults: defaults),
      toolbarPreference: toolbar)
    browser.clairWindow = controller
    settle()
  }

  private var model: BrowserWindowModel { controller.model }

  /// Lets observation updates run, and lays the window out.
  private func settle() {
    runLoopTurn()
    controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  /// Two tabs split, the trailing one focused.
  @discardableResult
  private func split() -> (mail: FakeTab, docs: FakeTab) {
    let docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    let mail = browser.addTab(title: "Mail", url: "https://mail.example/")
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    settle()
    return (mail, docs)
  }

  /// The tab as the browser has it now: a split changes it.
  private func current(_ tab: FakeTab) -> FakeTab {
    browser.host.tab(tab.tabID) ?? tab
  }

  /// A header of its own, `width` wide and as tall as it makes itself, in
  /// a window of its own, for the window's model.
  private func header(width: CGFloat, slot: PageHeaderSlot = .pane(0)) -> HeaderUnderTest {
    let header = PageHeaderView(model: model, slot: slot)
    header.actions = controller
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 2400, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    let content = window.contentView!
    content.addSubview(constrained: header)
    let widthConstraint = header.widthAnchor.constraint(equalToConstant: width)
    NSLayoutConstraint.activate([
      header.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      header.topAnchor.constraint(equalTo: content.topAnchor),
      widthConstraint,
    ])
    settle()
    content.layoutSubtreeIfNeeded()
    return HeaderUnderTest(header: header, width: widthConstraint)
  }

  /// The header's height: its controls' and the insets above and below.
  static let height = Metrics.IconButton.toolbarHeight + 2 * Metrics.PageHeader.verticalInset

  private func event(
    _ type: NSEvent.EventType, at point: NSPoint, in view: NSView, clickCount: Int = 1, timestamp: TimeInterval = 0,
    modifiers: NSEvent.ModifierFlags = []
  ) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: view.convert(point, to: nil), modifierFlags: modifiers, timestamp: timestamp,
        windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: clickCount,
        pressure: 1))
  }

  private func identifiers(_ header: PageHeaderView) -> [String] {
    (header.accessibilityChildren() ?? []).compactMap { ($0 as? NSView)?.accessibilityIdentifier() }
  }

  // MARK: What each slot shows

  @Test func aNewTabPageShowsThePlaceholder() {
    browser.addTab(url: "chrome://newtab/")
    let state = PageHeaderState(model: model, slot: .pane(0))
    #expect(state.hostText == URLDisplay.placeholder)
    #expect(state.isPlaceholder)
  }

  /// The second card's slot outside a split: a tab's toolbar in a hidden
  /// card, which is never the focused pane's.
  @Test func theSecondSlotIsntTheFocusedPanesOutsideASplit() {
    browser.addTab(title: "Example", url: "https://example.com/")
    let state = PageHeaderState(model: model, slot: .pane(1))
    #expect(state.content == .tab)
    #expect(!state.isFocusedPane)
  }

  @Test func eachPaneReadsItsOwnTab() {
    let (mail, docs) = split()
    let leading = PageHeaderState(model: model, slot: .pane(0))
    let trailing = PageHeaderState(model: model, slot: .pane(1))
    #expect(leading.paneTabID == mail.tabID && leading.hostText == "mail.example")
    #expect(trailing.paneTabID == docs.tabID && trailing.hostText == "docs.example")
    #expect(leading.isOtherPane && !leading.isFocusedPane)
    #expect(!trailing.isOtherPane && trailing.isFocusedPane)
    #expect(leading.content == .pane(leading: true, toggle: true, expanded: false))
    #expect(trailing.content == .pane(leading: false, toggle: false, expanded: true))
    #expect(leading.content.identifier == "clair.paneToolbar.0")
    #expect(trailing.content.identifier == "clair.paneToolbar.1")
    #expect(leading.content.label == "Pane toolbar")
    // The pointer over the other pane expands its header.
    model.hoveredPane = 0
    #expect(PageHeaderState(model: model, slot: .pane(0)).content == .pane(leading: true, toggle: true, expanded: true))
  }

  /// The other pane's reload follows its own page, and is on whenever it has
  /// one; the focused pane's follows the window's timing.
  @Test func theOtherPanesReloadFollowsItsPage() {
    let (mail, _) = split()
    browser.change(current(mail).with(isLoading: true))
    let leading = PageHeaderState(model: model, slot: .pane(0))
    #expect(leading.isLoading)
    #expect(leading.canReload)
    let trailing = PageHeaderState(model: model, slot: .pane(1))
    #expect(trailing.isLoading == (model.reloadStop.mode.visible == .stop))
    #expect(trailing.canReload == model.reloadStop.mode.isEnabled)
  }

  @Test func thePeekSlotShowsThePeek() throws {
    let parent = browser.addTab(title: "Parent", url: "https://parent.example/")
    try #require(browser.openPeek(of: parent.tabID, title: "Peek", url: "https://peek.example/") != nil)
    settle()
    let state = PageHeaderState(model: model, slot: .peek)
    #expect(state.content == .peek)
    #expect(state.hostText == "peek.example")
    #expect(state.content.identifier == "clair.peekToolbar")
    #expect(state.content.label == "Peek toolbar")
    // The page's toolbar behind it shows the parent.
    #expect(PageHeaderState(model: model, slot: .pane(0)).hostText == "parent.example")
  }

  // MARK: The page's colour

  /// Gives the tab a page the engine can copy, with `color` at its top.
  private func showPage(of tab: FakeTab, color: NSColor) {
    browser.host.pageViews[tab.tabID] = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
    browser.host.previews[tab.tabID] = PageColorsTests.strip(width: 400, color: color, columns: 400)
  }

  /// The toolbar follows its page (page-toolbar spec, "The toolbar takes the
  /// page's colour", "The toolbar's colour fades", "Light and dark toolbars"
  /// and "What opens from a toolbar follows the window"): from the window
  /// reading the page it shows, with nothing telling the header.
  @Test func theToolbarTakesItsPagesColour() throws {
    let header = header(width: 600).header
    header.reducesMotion = { false }
    let line = NSView()
    header.line = line
    #expect(header.background == .grey && header.appearance == nil)
    let docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    showPage(of: docs, color: .black)
    settle()
    #expect(header.background == .page(.white))
    #expect(header.appearance?.name == .aqua)
    // Read once the window is on the screen.
    model.isWindowVisible = true
    settle()
    settle()
    #expect(header.background == .page(.black))
    #expect(header.appearance?.name == .darkAqua && line.appearance?.name == .darkAqua)
    #expect(header.back.effectiveAppearance.isDark)
    let menu = try #require(header.menu(for: try event(.rightMouseDown, at: NSPoint(x: 220, y: 16), in: header)))
    #expect(menu.appearance?.name == header.window?.effectiveAppearance.name)

    let mail = browser.addTab(title: "Mail", url: "https://mail.example/")
    showPage(of: mail, color: PageColorsTests.green)
    settle()
    settle()
    #expect(header.background == .page(PageColorsTests.greenPage))
    browser.addTab(url: "chrome://newtab/")
    settle()
    #expect(header.background == .newTabPage && header.appearance == nil)
  }

  /// A page's new colour fades in, and another tab's shows at once.
  @Test func theToolbarsColourFadesOnlyWithinATab() throws {
    model.isWindowVisible = true
    let header = header(width: 600).header
    header.reducesMotion = { false }
    header.window?.showOffScreen()
    defer { header.window?.orderOut(nil) }
    header.holdAnimations()
    func fades() -> Bool { header.layer?.animation(forKey: PageHeaderView.backgroundFadeKey) != nil }
    let docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    showPage(of: docs, color: .black)
    settle()
    model.pageColors.remember(PageColorsTests.greenPage, of: docs.tabID)
    settle()
    #expect(header.background == .page(PageColorsTests.greenPage) && fades())
    browser.addTab(title: "Mail", url: "https://mail.example/")
    settle()
    #expect(header.background == .page(.white) && !fades())
    header.reducesMotion = { true }
    model.pageColors.remember(.black, of: try #require(model.activeTab).tabID)
    settle()
    #expect(header.background == .page(.black) && !fades())
  }

  // MARK: Order and alignment

  /// The tab's toolbar in a wide card (`page-toolbar` delta, "Toolbar
  /// controls"): the toggle, back, forward and reload from the leading end,
  /// the site controls and the split button at the trailing end, each group
  /// evenly spaced alike, with the same margin from the card's edges, every
  /// control centred on the header's centre line, and the host centred on
  /// the card with its link icon before it.
  @Test func theTabsToolbarInAWideCard() {
    browser.addTab(title: "Example", url: "https://example.com/")
    let test = header(width: 962)
    let frames = test.frames
    #expect(test.header.frame.height == Self.height)
    let leading = ["toggle", "back", "forward", "reload"].map { frames[$0]! }
    let trailing = ["site", "split"].map { frames[$0]! }
    for frame in leading + trailing {
      #expect(frame.size == CGSize(width: 32, height: 24))
      #expect(frame.midY == Self.height / 2)
    }
    let gaps = zip(leading, leading.dropFirst()).map { $1.minX - $0.maxX } + [trailing[1].minX - trailing[0].maxX]
    #expect(Set(gaps) == [Metrics.PageHeader.spacing])
    #expect(leading[0].minX == Metrics.PageHeader.margin)
    #expect(962 - trailing[1].maxX == leading[0].minX)
    // Edges land on the screen's pixels, a point apart on some.
    let host = frames["host"]!
    #expect(abs(host.midX - 481) <= 1)
    #expect(host.height == Metrics.IconButton.toolbarHeight && host.midY == Self.height / 2)
    #expect(abs(host.width - test.wholeHostWidth) <= 1)
    // The link icon right before the host.
    #expect(abs(frames["link"]!.maxX - host.minX) <= 1)
    #expect(frames["link"]!.size == CGSize(width: Metrics.PageHeader.linkWidth, height: 24))
    #expect(frames["close"] == nil && frames["notSecure"] == nil && frames["hostNotSecure"] == nil)
  }

  /// From the trailing end: the split button, the site controls, the second
  /// and first pinned extensions and the screen-sharing indicator, evenly spaced,
  /// the split button as far from the card's edge as the toggle is from its
  /// leading edge (`page-toolbar` delta, "Trailing controls").
  @Test func theTrailingControlsInOrder() {
    let tab = browser.addTab(title: "Screen", url: "https://screen.example/")
    browser.change(tab.with(indicators: .screenCapture))
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let test = header(width: 962)
    let frames = test.frames
    let order = ["split", "site", "ext:two", "ext:one", "ind:screen sharing"].map { frames[$0]! }
    #expect(zip(order, order.dropFirst()).allSatisfy { $0.minX - $1.maxX == Metrics.PageHeader.spacing })
    #expect(962 - order[0].maxX == frames["toggle"]!.minX)
  }

  /// A page that isn't secure: the link icon, the lock and then the host,
  /// still centred.
  @Test func theLockGoesBetweenTheLinkIconAndTheHost() {
    let tab = browser.addTab(title: "Example", url: "http://example.com/")
    browser.change(tab.with(isNotSecure: true))
    let test = header(width: 962)
    let frames = test.frames
    let lock = frames["notSecure"]!
    #expect(abs(frames["link"]!.maxX + Metrics.PageHeader.notSecureGap - lock.minX) <= 1)
    #expect(abs(lock.maxX - frames["host"]!.minX) <= 1)
    #expect(abs(lock.midY - Self.height / 2) <= 1)
    #expect(abs(frames["host"]!.midX - 481) <= 1)
  }

  /// A Peek of `peek.example` over a new tab.
  @discardableResult
  private func openPeek() throws -> (parent: FakeTab, peek: FakeTab) {
    let parent = browser.addTab(title: "Parent", url: "https://parent.example/")
    let peek = try #require(browser.openPeek(of: parent.tabID, title: "Peek", url: "https://peek.example/"))
    settle()
    return (parent, peek)
  }

  /// The Peek's toolbar: back, forward, reload, the link icon and the host,
  /// at the same places from its leading edge as the tab's toolbar's back,
  /// forward and reload are from the toggle's, and the site controls at its
  /// trailing end.
  @Test func thePeeksToolbar() throws {
    try openPeek()
    let frames = header(width: 700, slot: .peek).frames
    #expect(Set(frames.keys) == ["back", "forward", "reload", "link", "host", "site"])
    #expect(frames["back"]!.minX == Metrics.PageHeader.margin)
    #expect(abs(frames["site"]!.maxX - (700 - Metrics.PageHeader.margin)) <= 1)
    #expect(abs(frames["host"]!.midX - 350) <= 1)
  }

  /// The pinned extensions before the Peek's site controls, in their order,
  /// which follow a pin while the Peek shows (`page-toolbar`, "Pinned
  /// extensions in a Peek").
  @Test func thePeeksToolbarShowsThePinnedExtensions() throws {
    try openPeek()
    let test = header(width: 700, slot: .peek)
    #expect(test.header.extensions.isEmpty)
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    test.resize(to: 700)
    test.expectWhole(test.step)
    let frames = test.frames
    let one = try #require(frames["ext:one"])
    let two = try #require(frames["ext:two"])
    let site = try #require(frames["site"])
    #expect(one.maxX < two.minX && two.maxX < site.minX)
    #expect(abs((two.minX - one.maxX) - (site.minX - two.maxX)) <= 1)
    // Its tile runs the action on the active tab, which the Peek is.
    test.header.extensions[0].onClick()
    #expect(browser.commands.last == "runExtension one \(AnchorKind.extensionAction.rawValue)")
    #expect(model.activeTabID == model.shownPeek?.peekID)
  }

  /// A narrowing Peek leaves its extensions out from the first, then its
  /// site controls once the host is gone, as the tab's toolbar does.
  @Test func aNarrowingPeeksToolbarLeavesItsExtensionsOut() throws {
    try openPeek()
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let test = header(width: 600, slot: .peek)
    let narrowing = test.walk(from: 600, to: 0)
    for step in narrowing { test.expectWhole(step) }
    #expect(test.order(ofLeaving: narrowing).filter(["ext:one", "ext:two", "site"].contains) == ["ext:one", "ext:two", "site"])
    let widening = test.walk(from: 0, to: 600)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
    #expect(widening.last!.names == narrowing.first!.names)
  }

  /// Where a header shows: a page's toolbar outside a split, a split's
  /// pane, or a Peek's.
  enum Place: CaseIterable, Sendable {
    case toolbar, leadingPane, trailingPane, peek
  }

  /// Sound from no room, and the narrowest pane, to a full window, in each
  /// of its places, holding everything it can: two pinned extensions, a
  /// page using the camera and the microphone that isn't secure, and a
  /// pane's header expanded.
  @Test(arguments: Place.allCases)
  func eachPlaceLaysOutSoundly(place: Place) throws {
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let slot: PageHeaderSlot
    switch place {
    case .toolbar, .peek:
      let tab = browser.addTab(title: "Camera", url: "http://camera.example/")
      var read = tab
      if place == .peek {
        read = try #require(browser.openPeek(of: tab.tabID, title: "Peek", url: "http://peek.example/"))
      }
      browser.change(current(read).with(indicators: [.camera, .microphone, .screenCapture], isNotSecure: true))
      slot = place == .peek ? .peek : .pane(0)
    case .leadingPane, .trailingPane:
      let (mail, docs) = split()
      let index = place == .leadingPane ? 0 : 1
      let read = index == 0 ? mail : docs
      browser.change(
        current(read).with(
          url: "http://camera.example/", indicators: [.camera, .microphone, .screenCapture], isNotSecure: true))
      // Expanded: the focused pane's header, or the other's under the pointer.
      model.hoveredPane = index
      slot = .pane(index)
    }
    settle()
    let state = PageHeaderState(model: model, slot: slot)
    #expect(state.showsNotSecure)
    #expect(state.content.showsExtensions && state.content.showsSiteControls && state.content.showsReload)
    if place != .peek {
      #expect(state.indicators == [.screenCapture])
      #expect(state.content.showsIndicators)
    }
    let header = PageHeaderView(model: model, slot: slot)
    expectSoundLayout(
      of: header,
      sizes: [1, 20, SplitLogic.minimumPageWidth, 2000].map { NSSize(width: $0, height: Self.height) })
  }

  // MARK: The developer bar

  /// The developer bar's controls from the leading end, with one extension
  /// pinned, and each group's in its place (`developer-mode`).
  private static let developerControls = [
    "info", "host", "copy", "capture", "console", "network", "inspect", "ext:one", "site", "split",
  ]

  /// "Toolbar on" and "off", "Navigation with the sidebar shown" and "…
  /// hidden": the bar shows the whole URL whatever the preferences, without
  /// the user name and password or a not-secure icon, and leads with the
  /// navigation only while the sidebar is hidden.
  @Test(arguments: [true, false], [true, false])
  func theDeveloperBarOverALocalPage(showsToolbar: Bool, isSidebarHidden: Bool) {
    model.showsToolbar = showsToolbar
    model.sidebar.isHidden = isSidebarHidden
    let tab = browser.addTab(title: "Shop", url: "http://user:secret@localhost:3000/docs?page=2")
    browser.change(tab.with(isNotSecure: true))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    let test = header(width: 962)
    #expect(model.showsPageHeader && test.header.accessibilityIdentifier() == "clair.developerBar")
    #expect(test.header.frame.height == 40)
    test.expectWhole(test.step)
    let frames = test.frames
    let order = (isSidebarHidden ? ["toggle", "back", "forward", "reload"] : []) + Self.developerControls
    #expect(frames.sorted { $0.value.minX < $1.value.minX }.map(\.key) == order)
    #expect(test.header.host.label.stringValue == "http://localhost:3000/docs?page=2")
    #expect(test.header.background == .developer && test.header.appearance == nil)
  }

  /// "Developer bars in a split": the developer pane's holds everything,
  /// focused or not, beside a regular header.
  @Test func theDeveloperBarInAPane() {
    let (mail, docs) = split()
    browser.change(current(mail).with(url: "http://localhost:3000/"))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    settle()
    #expect(PageHeaderState(model: model, slot: .pane(1)).content == .pane(leading: false, toggle: false, expanded: true))
    let test = header(width: 700)
    let whole = Set(["toggle", "back", "forward", "reload", "close"] + Self.developerControls)
    #expect(PageHeaderState(model: model, slot: .pane(0)).isOtherPane)
    #expect(test.step.names == whole)
    #expect(test.header.accessibilityIdentifier() == "clair.paneToolbar.0")
    // A click focuses the pane, and then acts on its tab.
    test.header.console.onClick()
    #expect(browser.commands.suffix(2) == ["activate \(mail.tabID)", "devTools \(DevToolsPanel.console.rawValue)"])
    browser.activate(tab: docs.tabID)
    settle()
    test.header.capture.onClick()
    #expect(browser.commands.suffix(2) == ["activate \(mail.tabID)", "capture \(mail.tabID)"])
    settle()
    #expect(!test.header.capture.isEnabled)
    browser.capture?.completion(.tabClosed)
    settle()
    #expect(test.header.capture.isEnabled)
    browser.activate(tab: docs.tabID)
    model.showsToolbar = false
    test.resize(to: 700)
    #expect(test.step.names == whole.subtracting(["toggle"]))
  }

  /// "The site info button", "Copying the URL" and "DevTools buttons".
  @Test func theDeveloperBarsButtons() {
    browser.addTab(title: "Shop", url: "http://localhost:3000/")
    let header = header(width: 962).header
    header.siteInfo.onClick()
    #expect(browser.commands.last == "pageInfo \(AnchorKind.siteInfo.rawValue) 0")
    for (button, panel) in [
      (header.console, DevToolsPanel.console), (header.network, .network), (header.inspect, .inspect),
    ] {
      button.onClick()
      #expect(browser.commands.last == "devTools \(panel.rawValue)")
    }
    let anchor = controller.anchorResolver.anchor(for: .siteInfo, indicator: [], extensionID: nil)
    let siteInfo = controller.toolbar.siteInfo
    #expect(anchor.rect == siteInfo.convert(siteInfo.bounds, to: nil) && anchor.edge == .bottom)
  }

  /// The bar comes and goes with the tab's address and with the setting, in
  /// the next layout pass, and the page starts at its bottom edge.
  @Test func theDeveloperBarFollowsTheModel() {
    controller.setToolbarShown(false)
    let tab = browser.addTab(title: "Page", url: "https://example.org/")
    settle()
    let header = controller.toolbar, surface = controller.pageArea.card.surface
    func pageTop() -> CGFloat {
      layOut(controller.toolbar)
      return surface.convert(surface.bounds, to: controller.pageArea.card).minY
    }
    #expect(header.isHidden && pageTop() == 0)
    browser.change(current(tab).with(url: "http://localhost:3000/"))
    #expect(pageTop() == 40 && !header.isHidden && header.isShown(header.console))
    model.developerMode.setOn(false, for: URL(string: "http://localhost:3000/"))
    #expect(pageTop() == 0 && header.isHidden)
    controller.setToolbarShown(true)
    #expect(pageTop() == 32 && header.isShown(header.link) && !header.isShown(header.console))
    model.developerMode.setOn(true, for: URL(string: "http://localhost:3000/"))
    #expect(pageTop() == 40 && header.isShown(header.console) && !header.isShown(header.link))
  }

  /// "Peeks have no developer bar": a Peek of a local page has its regular
  /// toolbar, while the preference is on, and the page under one keeps its
  /// developer bar.
  @Test func aPeekHasNoDeveloperBar() throws {
    let parent = browser.addTab(title: "Shop", url: "http://localhost:3000/")
    try #require(browser.openPeek(of: parent.tabID, title: "Peek", url: "http://localhost:4000/") != nil)
    settle()
    #expect(PageHeaderState(model: model, slot: .peek).content == .peek)
    #expect(PageHeaderState(model: model, slot: .peek).hostText == "localhost")
    #expect(PageHeaderState(model: model, slot: .pane(0)).content.isDeveloper)
    #expect(!controller.peekToolbar.isHidden && !controller.toolbar.isHidden)
    model.showsToolbar = false
    settle()
    #expect(controller.peekToolbar.isHidden && !controller.toolbar.isHidden)
    // Nothing hangs from the bar behind the Peek.
    #expect(!controller.anchorResolver.toolbarShown && model.bubblesInSidebar)
  }

  /// "The developer bar's menu": over a blank part and over the URL.
  @Test func theDeveloperBarsMenu() throws {
    browser.addTab(title: "Shop", url: "http://localhost:3000/")
    let header = header(width: 962).header
    for x in [header.host.frame.midX, header.host.frame.maxX + 40] {
      let menu = try #require(header.menu(for: try event(.rightMouseDown, at: NSPoint(x: x, y: 20), in: header)))
      #expect(menu.items.map(\.title) == ["Copy URL", "Turn Off Developer Mode for This Site"])
      if x > header.host.frame.maxX { menu.performActionForItem(at: 1) }
    }
    #expect(model.developerMode.offSites == ["localhost"])
  }

  /// "Turning developer mode off" and "From the toolbar": the button is the
  /// same view, but the Site Control Center closes with the bar, or the
  /// toolbar, it opened from. One opened from the sidebar stays.
  @Test func theSiteControlCenterClosesWithItsBar() {
    browser.addTab(title: "Shop", url: "http://localhost:3000/")
    settle()
    func change(from place: SiteControlsPopoverPlace, to isOn: Bool) {
      model.siteControlsClicked(at: place)
      settle()
      #expect(model.siteControlsPopover == .controlCenter)
      model.developerMode.setOn(isOn, for: model.activeTab?.url)
      settle()
      settle()
    }
    change(from: .pane(0), to: false)
    #expect(model.siteControlsPopover == nil)
    change(from: .pane(0), to: true)
    #expect(model.siteControlsPopover == nil)
    controller.setToolbarShown(false)
    settle()
    change(from: .sidebar, to: false)
    #expect(model.siteControlsPopover == .controlCenter && controller.toolbar.isHidden)
    model.siteControlsPopover = nil
    settle()
  }

  /// Sound from no room to a full window: alone, with the navigation, and in
  /// a pane, holding all it can.
  @Test(arguments: ["shown", "hidden", "pane"])
  func theDeveloperBarLaysOutSoundly(sidebar: String) {
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let tab = sidebar == "pane" ? split().mail : browser.addTab(title: "Shop")
    model.sidebar.isHidden = sidebar == "hidden"
    browser.change(current(tab).with(url: "http://localhost:3000/a/long/path?with=a&query", indicators: .screenCapture))
    settle()
    #expect(PageHeaderState(model: model, slot: .pane(0)).content.isDeveloper)
    expectSoundLayout(
      of: PageHeaderView(model: model, slot: .pane(0)),
      sizes: [1, 20, SplitLogic.minimumPageWidth, 2000].map { NSSize(width: $0, height: Metrics.DeveloperBar.height) })
  }

  /// "The developer bar in little room": the URL is cut first, at its end;
  /// then the extensions go, the farthest from the site controls first, copy
  /// link, capture, and the DevTools buttons together, all before the host is cut; and
  /// then the rest as in any pane's header. They come back in reverse.
  @Test(arguments: [false, true])
  func aNarrowingDeveloperBarLeavesControlsOutInOrder(inPane: Bool) throws {
    let tab = inPane ? split().mail : browser.addTab(title: "Shop")
    browser.change(current(tab).with(url: "http://localhost:3000/" + String(repeating: "path/", count: 60)))
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let test = header(width: 760)
    let narrowing = test.walk(from: 760, to: 0)
    for step in narrowing { test.expectWhole(step) }
    let first = narrowing[0]
    #expect(first.names.isSuperset(of: Self.developerControls + ["ext:two"]))
    #expect(try #require(first["host"]).width < test.header.host.label.intrinsicContentSize.width)
    let gone = test.order(ofLeaving: narrowing)
    #expect(Array(gone.prefix(7)) == ["ext:one", "ext:two", "copy", "capture", "console", "inspect", "network"])
    let leading = inPane ? ["info", "reload", "forward", "back", "toggle"] : ["info"]
    let trailing = ["site", "split"] + (inPane ? ["close"] : [])
    #expect(gone.filter(leading.contains) == leading && gone.filter(trailing.contains) == trailing)
    #expect(narrowing.last!.names.isEmpty)
    let widening = test.walk(from: 0, to: 760)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
    let back = test.order(ofReturning: widening)
    #expect(Array(back.suffix(7)) == ["console", "inspect", "network", "capture", "copy", "ext:two", "ext:one"])
    #expect(widening.last!.names == first.names)
  }

  // MARK: Narrowing

  /// The tab's toolbar with two extensions pinned, narrowed a point at a
  /// time and widened again (`page-toolbar` delta, "Toolbar in a narrow
  /// window"): reload and the link icon go first, together, as the leading
  /// group comes to the host; then the extension farther from the site
  /// controls, and the other; only then is the host cut, and it stays
  /// centred. Each comes back in the reverse order.
  @Test func aNarrowingToolbarLeavesControlsOutInOrder() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let test = header(width: 600)
    let narrowing = test.walk(from: 600, to: 0)
    for step in narrowing { test.expectWhole(step) }
    // Leading side first: reload and the link icon out, both extensions and
    // the host whole.
    #expect(
      narrowing.contains { step in
        step["reload"] == nil && step["link"] == nil && step["ext:one"] != nil && step["ext:two"] != nil
          && step.hostIsWhole
      })
    // One extension too many: the farther one out, the other kept, the host
    // centred.
    #expect(narrowing.contains { $0["ext:one"] == nil && $0["ext:two"] != nil && $0.hostIsWhole })
    let gone = test.order(ofLeaving: narrowing)
    #expect(Array(gone.prefix(3)) == ["reload+link", "ext:one", "ext:two"])
    let widening = test.walk(from: 0, to: 600)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
    let back = test.order(ofReturning: widening)
    for side in [["reload+link", "forward", "back", "toggle"], ["ext:one", "ext:two", "site", "split"]] {
      #expect(gone.filter(side.contains) == side)
      #expect(back.filter(side.contains) == side.reversed())
    }
    #expect(widening.last!.names == narrowing.first!.names)
  }

  /// The leading side, with the lock beside the host once reload is out,
  /// cuts the host, and the trailing side keeps its pinned extension while
  /// it has room (`page-toolbar` delta, "Toolbar in a narrow window":
  /// controls leave on the side that's too close). With screen sharing the
  /// only indicator, the trailing side is never the heavier one.
  @Test func theLeadingSideCutsTheHostAndTheTrailingKeepsItsExtension() throws {
    let tab = browser.addTab(title: "Example", url: "http://example.com/")
    browser.change(current(tab).with(isNotSecure: true))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    let test = header(width: 600)
    let narrowing = test.walk(from: 600, to: 0)
    for step in narrowing { test.expectWhole(step) }
    let cut = narrowing.filter { $0["host"] != nil && !$0.hostIsWhole }
    #expect(!cut.isEmpty)
    #expect(cut.contains { $0["ext:one"] != nil })
    #expect(cut.allSatisfy { $0["reload"] == nil })
    let widening = test.walk(from: 0, to: 600)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
  }

  /// A URL longer than the toolbar is cut and every control stays; only once
  /// the controls come to its host do they leave, in the same order as for
  /// the host alone, and each comes back (`page-toolbar`, "A long URL in the
  /// toolbar").
  @Test func aLongURLIsCutBeforeAnyControlLeaves() throws {
    model.prefersFullURL = true
    browser.addTab(title: "Example", url: "https://example.com/" + String(repeating: "path/", count: 80))
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let test = header(width: 700)
    let narrowing = test.walk(from: 700, to: 0)
    for step in narrowing { test.expectWhole(step) }
    let first = narrowing[0]
    #expect(first.names == ["toggle", "back", "forward", "reload", "link", "host", "ext:one", "ext:two", "site", "split"])
    // Cut, and filling the room between the two groups.
    let host = try #require(first["host"])
    #expect(host.width < test.header.host.label.intrinsicContentSize.width)
    #expect(host.width > first.wholeHostWidth + 50)
    #expect(Array(test.order(ofLeaving: narrowing).prefix(3)) == ["reload+link", "ext:one", "ext:two"])
    let widening = test.walk(from: 0, to: 700)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
    #expect(widening.last!.names == first.names)
  }

  /// A pinned extension the toolbar leaves out is in the Site Control
  /// Center, opened from the toolbar's button, and its tile runs it
  /// (`page-toolbar` delta, "Left-out extension").
  @Test func aLeftOutExtensionRunsFromTheSiteControlCenter() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let window = controller.browserWindow
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let header = controller.toolbar
    func button(_ id: String) -> NSView? { header.extensions.first { $0.extensionID == id } }
    // Narrows the window until the toolbar leaves out the first extension
    // and keeps the second.
    var width = window.frame.width
    while width > window.minSize.width {
      window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: width, height: window.frame.height)), display: false)
      window.layoutIfNeeded()
      if let one = button("one"), let two = button("two"), !header.isShown(one), header.isShown(two) { break }
      width -= 2
    }
    let one = try #require(button("one"))
    let two = try #require(button("two"))
    #expect(!header.isShown(one) && header.isShown(two))
    #expect(header.isShown(header.siteControls))
    header.siteControls.onClick()
    #expect(wait { header.siteControlsAnchor.popover?.isShown == true })
    let popover = try #require(header.siteControlsAnchor.popover)
    let content = try #require(popover.contentViewController?.view as? SiteControlCenterView)
    let tile = try #require(content.grid.tiles.first { $0.extensionID == "one" })
    tile.button.onClick()
    #expect(browser.commands.last == "runExtension one \(AnchorKind.siteControls.rawValue)")
    #expect(wait { header.siteControlsAnchor.popover == nil })
  }

  /// A pane's header narrowed to nothing (`split-view` delta, "Pane headers
  /// in a narrow pane"): once its host is cut to nothing and hidden, its
  /// buttons go from the host outwards, × last, each whole or not at all;
  /// widened again, they come back × first, the one nearest the host last,
  /// then the host, cut short until it has room, then what `page-toolbar`
  /// leaves out.
  @Test func aNarrowingPaneHeaderGoesToNothingAndBack() throws {
    let (mail, _) = split()
    browser.change(current(mail).with(indicators: .screenCapture))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    settle()
    // The leading pane, focused: everything shows.
    browser.activate(tab: mail.tabID)
    settle()
    let test = header(width: 600)
    let narrowing = test.walk(from: 600, to: 0)
    for step in narrowing { test.expectWhole(step) }
    #expect(narrowing.last!.names.isEmpty)
    let leadingCore = ["forward", "back", "toggle"]
    let trailingCore = ["ind:screen sharing", "site", "split", "close"]
    let core = leadingCore + trailingCore
    let gone = test.order(ofLeaving: narrowing)
    #expect(gone.filter(leadingCore.contains) == leadingCore)
    #expect(gone.filter(trailingCore.contains) == trailingCore)
    // What `page-toolbar` leaves out goes first, and the host hides before
    // the first of the rest goes, and doesn't show while one is out.
    let firstCore = try #require(gone.firstIndex { core.contains($0) })
    #expect(Set(gone[..<firstCore]) == ["reload+link", "ext:one"])
    for step in narrowing where step["host"] != nil {
      #expect(core.allSatisfy { step[$0] != nil }, "at \(step.width)")
    }
    let widening = test.walk(from: 0, to: 600)
    for step in widening { test.expectWhole(step) }
    test.expectEachChangesOnce(narrowing)
    test.expectEachChangesOnce(widening)
    let back = test.order(ofReturning: widening)
    #expect(back.filter(leadingCore.contains) == leadingCore.reversed())
    #expect(back.filter(trailingCore.contains) == trailingCore.reversed())
    for step in widening where step["host"] != nil {
      #expect(core.allSatisfy { step[$0] != nil }, "at \(step.width)")
    }
    // The host comes back before what `page-toolbar` leaves out, which
    // comes last.
    let lastCore = try #require(back.lastIndex { core.contains($0) })
    #expect(Set(back[(lastCore + 1)...]) == ["reload+link", "ext:one"])
    let hostBack = try #require(widening.firstIndex { $0["host"] != nil })
    let optionalBack = try #require(widening.firstIndex { $0["reload"] != nil || $0["ext:one"] != nil })
    #expect(hostBack < optionalBack)
    #expect(widening.last!.names == narrowing.first!.names)
  }

  /// A collapsed pane's header leaves out what only an expanded one shows,
  /// and shows it under the pointer.
  @Test func aCollapsedPaneLeavesOutItsControls() {
    let (mail, _) = split()
    browser.change(current(mail).with(indicators: .screenCapture))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    settle()
    let header = controller.toolbar
    for view in [header.reload, header.split, header.siteControls] as [NSView] { #expect(!header.isShown(view)) }
    #expect(!header.isShown(header.indicators[0].1) && !header.isShown(header.extensions[0]))
    #expect(header.isShown(header.close) && header.isShown(header.link) && header.isShown(header.back))
    #expect(identifiers(header) == ["clair.hideSidebar", "clair.back", "clair.forward", "clair.urlField", "clair.copyURL", "clair.closePane"])
    model.hoveredPane = 0
    runLoop(within: 2) { header.isShown(header.reload) && header.isShown(header.extensions[0]) }
    settle()
    for view in [header.reload, header.split, header.siteControls] as [NSView] { #expect(header.isShown(view)) }
    #expect(header.isShown(header.indicators[0].1) && header.isShown(header.extensions[0]))
  }

  // MARK: Following the model

  /// Lays the header's window out, as AppKit does before it draws, with
  /// nothing telling the header what changed.
  private func layOut(_ header: PageHeaderView) {
    header.window?.layoutIfNeeded()
  }

  /// Runs the run loop until `condition` holds, for what follows the model
  /// a turn later, or for at most two seconds.
  private func wait(until condition: () -> Bool) -> Bool {
    let deadline = Date.now + 2
    while !condition(), Date.now < deadline { RunLoop.main.run(until: .now + 0.01) }
    return condition()
  }

  @Test func theHostFollowsItsTab() {
    let tab = browser.addTab(title: "Example", url: "https://example.com/")
    settle()
    let header = controller.toolbar
    #expect(header.host.label.stringValue == "example.com")
    browser.change(current(tab).with(url: "https://other.example/path"))
    layOut(header)
    #expect(header.host.label.stringValue == "other.example")
    #expect(header.host.accessibilityLabel() == "other.example")
  }

  /// The full URL shows and goes with its preference, and only while the
  /// toolbar is on: a split's pane headers show without it too.
  @Test func theHostFollowsTheFullURLPreference() {
    let (mail, _) = split()
    browser.change(current(mail).with(url: "https://mail.example/inbox?page=2"))
    let header = controller.toolbar
    layOut(header)
    #expect(header.host.label.stringValue == "mail.example")
    model.prefersFullURL = true
    layOut(header)
    #expect(header.host.label.stringValue == "https://mail.example/inbox?page=2")
    #expect(header.host.accessibilityLabel() == "https://mail.example/inbox?page=2")
    model.showsToolbar = false
    layOut(header)
    #expect(header.host.label.stringValue == "mail.example")
  }

  /// The host's tooltip says the page's whole URL, whichever the toolbar
  /// shows, without a user name or password; the placeholder has none.
  @Test func theTooltipsURLIsWhole() {
    let tab = browser.addTab(title: "Example", url: "https://me:secret@www.example.com/docs?page=2")
    settle()
    for full in [false, true] {
      controller.setFullURLShown(full)
      #expect(PageHeaderState(model: model, slot: .pane(0)).fullURL == "https://www.example.com/docs?page=2")
    }
    browser.change(tab.with(url: "chrome://newtab/"))
    settle()
    #expect(PageHeaderState(model: model, slot: .pane(0)).fullURL == nil)
  }

  @Test func aPinnedExtensionComesAndGoes() {
    browser.addTab(title: "Example", url: "https://example.com/")
    settle()
    let header = controller.toolbar
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One", badge: "3")])
    layOut(header)
    #expect(header.extensions.map(\.extensionID) == ["one"])
    #expect(header.isShown(header.extensions[0]) && header.extensions[0].accessibilityValue() as? String == "3")
    controller.extensionActionsDidChange([])
    layOut(header)
    #expect(header.extensions.isEmpty)
    #expect(identifiers(header).filter { $0 == "clair.extensionAction" }.isEmpty)
  }

  /// The camera, the microphone and location have no indicator in the toolbar
  /// or a pane's header, and a bubble for one of them hangs from the site
  /// controls.
  @Test func theCameraMicrophoneAndLocationShowNoIndicator() {
    #expect(URLFieldView.indicatorSymbols.map(\.0) == [.screenCapture])
    let tab = browser.addTab(title: "Call", url: "https://call.example/")
    browser.change(current(tab).with(indicators: [.camera, .microphone, .location]))
    settle()
    let header = controller.toolbar
    layOut(header)
    #expect(header.indicators.allSatisfy { !header.isShown($0.1) })
    #expect(!identifiers(header).contains(""))
    let frames = header.controlFrames()
    #expect(!frames.keys.contains { if case .indicator = $0 { true } else { false } })
    let resolver = controller.anchorResolver
    let site = resolver.anchor(for: .siteControls, indicator: [], extensionID: nil)
    for indicator in [TabIndicators.camera, .microphone, .location] {
      let anchor = resolver.anchor(for: .indicator, indicator: indicator, extensionID: nil)
      #expect(anchor.rect == site.rect && anchor.edge == site.edge, "\(indicator.rawValue)")
    }
  }

  /// The focused pane's header shows all its controls, and the other's
  /// leaves them out, a turn after the focus moves: the fade's effect.
  @Test func theFocusedPaneExpandsItsHeader() {
    let (mail, _) = split()
    let leading = controller.toolbar
    let trailing = controller.secondToolbar
    #expect(!leading.isShown(leading.siteControls) && trailing.isShown(trailing.siteControls))
    browser.activate(tab: mail.tabID)
    #expect(wait { layOut(leading); return leading.isShown(leading.siteControls) })
    #expect(!trailing.isShown(trailing.siteControls))
  }

  /// With the toolbar off, the leading pane's header has no sidebar toggle;
  /// the sidebar keeps it.
  @Test func theToolbarPreferenceTakesTheToggle() {
    split()
    let leading = controller.toolbar
    #expect(leading.isShown(leading.sidebarToggle))
    model.showsToolbar = false
    layOut(leading)
    #expect(!leading.isShown(leading.sidebarToggle))
    model.showsToolbar = true
    layOut(leading)
    #expect(leading.isShown(leading.sidebarToggle))
  }

  // MARK: The fade

  /// Has a fade last so long that it's still under way as the test looks,
  /// however slow the machine, and returns the time it had and the motions'
  /// deadline, for the test to put back.
  private func lengthenFades() -> (CFTimeInterval, TimeInterval) {
    defer { (PageHeaderView.paneFade, WindowMotion.deadline) = (20, 60) }
    return (PageHeaderView.paneFade, WindowMotion.deadline)
  }

  /// The pointer over the other pane fades its controls in, and leaving
  /// fades them out: they keep their place until they're out.
  @Test func theOtherPanesControlsFade() {
    split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    let header = controller.toolbar
    header.reducesMotion = { false }
    let (fade, deadline) = lengthenFades()
    defer { (PageHeaderView.paneFade, WindowMotion.deadline) = (fade, deadline) }
    settle()
    #expect(!header.isShown(header.siteControls))
    model.hoveredPane = 0
    #expect(wait { header.isShown(header.siteControls) })
    model.hoveredPane = nil
    // Going: still in its place, fading, from the turn the fade starts.
    #expect(wait { !header.isShown(header.siteControls) })
    #expect(!header.siteControls.isHiddenOrHasHiddenAncestor)
    // Back and gone again, in the time it takes.
    (PageHeaderView.paneFade, WindowMotion.deadline) = (fade, deadline)
    model.hoveredPane = 0
    #expect(wait { header.isShown(header.siteControls) })
    model.hoveredPane = nil
    // Left out once the fade ends: its group hides what it leaves out.
    #expect(wait { header.siteControls.isHiddenOrHasHiddenAncestor })
  }

  /// The controls the other pane's header takes back only fade in. The bug:
  /// the split button, site controls and pinned extensions slid in from the
  /// leading edge of their group, where it had left them out.
  @Test func theOtherPanesControlsFadeInWhereTheyBelong() {
    split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    let header = controller.toolbar
    header.reducesMotion = { false }
    let (fade, deadline) = lengthenFades()
    defer { (PageHeaderView.paneFade, WindowMotion.deadline) = (fade, deadline) }
    settle()
    model.hoveredPane = 0
    #expect(wait { header.split.layer?.animation(forKey: "opacity") != nil })
    #expect(header.split.layer?.animation(forKey: "position") == nil)
  }

  /// Under Reduce Motion the controls go at once.
  @Test func reduceMotionLeavesThemOutAtOnce() {
    split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    let header = controller.toolbar
    header.reducesMotion = { true }
    model.hoveredPane = 0
    #expect(wait { layOut(header); return header.isShown(header.siteControls) })
    model.hoveredPane = nil
    #expect(wait { !header.isShown(header.siteControls) })
    layOut(header)
    // Left out: its group hides what it leaves out.
    #expect(header.siteControls.isHiddenOrHasHiddenAncestor)
  }

  /// The split ending while the controls fade out shows the tab's toolbar
  /// at once, its controls all in.
  @Test func aSplitEndingDuringTheFade() {
    let (mail, _) = split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    let header = controller.toolbar
    header.reducesMotion = { false }
    let (fade, deadline) = lengthenFades()
    defer { (PageHeaderView.paneFade, WindowMotion.deadline) = (fade, deadline) }
    model.hoveredPane = 0
    #expect(wait { header.isShown(header.siteControls) })
    model.hoveredPane = nil
    #expect(wait { !header.isShown(header.siteControls) })
    #expect(!header.siteControls.isHiddenOrHasHiddenAncestor)
    browser.separateSplit(of: mail.tabID)
    layOut(header)
    #expect(header.state?.content == .tab)
    #expect(header.isShown(header.siteControls) && header.isShown(header.split))
    // Reload is no longer faded, but in a window under 1,200 points wide,
    // as on a small screen, the pane's header had no room for it, and the
    // toolbar has it only once the page area is laid out a turn later.
    #expect(header.reload.alphaValue == 1)
    #expect(wait { header.isShown(header.reload) })
    #expect(!header.isShown(header.close))
  }

  // MARK: Accessibility

  @Test func theToolbarIsAGroupOfItsControlsInOrder() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One", badge: "7")])
    let tab = browser.addTab(title: "Screen", url: "https://screen.example/")
    browser.change(tab.with(indicators: .screenCapture, isNotSecure: true))
    settle()
    let header = controller.toolbar
    #expect(header.isAccessibilityElement())
    #expect(header.accessibilityRole() == .group)
    #expect(header.accessibilityIdentifier() == "clair.toolbar")
    #expect(header.accessibilityLabel() == "Toolbar")
    #expect(
      identifiers(header) == [
        "clair.hideSidebar", "clair.back", "clair.forward", "clair.reload", "clair.notSecure", "clair.urlField",
        "clair.copyURL", "", "clair.extensionAction", "clair.siteControls", "clair.splitButton",
      ])
    #expect(header.host.accessibilityRole() == .button)
    #expect(header.host.accessibilityLabel() == "screen.example")
    #expect(header.indicators[0].1.accessibilityLabel() == "Screen sharing")
    #expect(header.extensions[0].accessibilityValue() as? String == "7")
    #expect(header.notSecure.accessibilityLabel() == "Site is not secure")
  }

  // MARK: Clicks

  /// The other pane's controls focus it first; the focused pane's don't.
  @Test func clicksActOnTheirPane() {
    let (mail, docs) = split()
    browser.change(current(mail).with(canGoBack: true))
    browser.change(current(docs).with(canGoBack: true))
    settle()
    let leading = controller.toolbar
    let trailing = controller.secondToolbar
    trailing.back.onClick()
    #expect(browser.commands.suffix(1) == ["back"])
    leading.back.onClick()
    #expect(browser.commands.suffix(2) == ["activate \(mail.tabID)", "back"])
    settle()
    // Now the trailing pane is the other one: its reload reloads its page.
    trailing.reload.onClick()
    #expect(browser.commands.suffix(2) == ["activate \(docs.tabID)", "reload"])
    settle()
    // × closes its pane's tab, without focusing it first.
    let count = browser.commands.count
    leading.close.onClick()
    #expect(browser.commands[count...].first == "close \(mail.tabID)")
  }

  /// A click acts on its pane as the model has it now, also before the
  /// header has heard that the focus moved.
  @Test func aClickReadsThePaneAsItIsNow() {
    let (mail, docs) = split()
    browser.change(current(mail).with(canGoBack: true))
    browser.change(current(docs).with(canGoBack: true))
    settle()
    browser.activate(tab: mail.tabID)
    controller.secondToolbar.back.onClick()
    #expect(browser.commands.suffix(2) == ["activate \(docs.tabID)", "back"])
  }

  /// A press on a blank part of the other pane's header focuses that pane
  /// (split-view), and a double-click there still acts as the title
  /// bar's.
  @Test func aBlankPressFocusesTheOtherPane() throws {
    let (mail, _) = split()
    let header = controller.toolbar
    var doubleClicks = 0
    header.onDoubleClick = { doubleClicks += 1 }
    // Between forward and the link icon.
    let blank = NSPoint(x: header.forward.convert(header.forward.bounds, to: header).maxX + 10, y: 16)
    #expect(header.hitTest(header.convert(blank, to: header.superview)) === header)
    header.mouseDown(with: try event(.leftMouseDown, at: blank, in: header, clickCount: 2))
    #expect(browser.commands.contains("activate \(mail.tabID)"))
    #expect(doubleClicks == 1)
  }

  /// The host opens the command bar on a click; a press that moves 5 pt or
  /// lasts 0.8 s doesn't.
  @Test func theHostOpensTheCommandBar() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    settle()
    let host = controller.toolbar.host
    let middle = NSPoint(x: host.bounds.midX, y: host.bounds.midY)
    #expect(!host.acceptsFirstMouse(for: nil))
    // An enabled control, which the window server doesn't drag the window
    // from in the title bar, as it does from a plain view.
    #expect(!host.mouseDownCanMoveWindow)
    #expect(host.isEnabled)
    host.mouseDown(with: try event(.leftMouseDown, at: middle, in: host, timestamp: 1))
    host.mouseDragged(with: try event(.leftMouseDragged, at: NSPoint(x: middle.x + 5, y: middle.y), in: host, timestamp: 1.1))
    host.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: middle.x + 5, y: middle.y), in: host, timestamp: 1.2))
    #expect(model.commandBar == nil)
    host.mouseDown(with: try event(.leftMouseDown, at: middle, in: host, timestamp: 2))
    host.mouseUp(with: try event(.leftMouseUp, at: middle, in: host, timestamp: 2.8))
    #expect(model.commandBar == nil)
    host.mouseDown(with: try event(.leftMouseDown, at: middle, in: host, timestamp: 3))
    host.mouseDragged(with: try event(.leftMouseDragged, at: NSPoint(x: middle.x + 4, y: middle.y), in: host, timestamp: 3.1))
    host.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: middle.x + 4, y: middle.y), in: host, timestamp: 3.2))
    #expect(model.commandBar != nil)
  }

  // MARK: Menus

  /// Show Full URL changes the preference Settings shows, and turns into
  /// Hide Full URL.
  @Test func theHeadersMenuShowsAndHidesTheFullURL() throws {
    browser.addTab(title: "Example", url: "https://example.com/docs")
    settle()
    let header = controller.toolbar
    func choose(_ title: String) throws {
      let menu = try #require(header.menu(for: try event(.rightMouseDown, at: NSPoint(x: header.host.frame.midX, y: 16), in: header)))
      menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == title }))
      layOut(header)
    }
    try choose("Show Full URL")
    #expect(controller.toolbarPreference.showsFullURL)
    #expect(header.host.label.stringValue == "https://example.com/docs")
    try choose("Hide Full URL")
    #expect(!controller.toolbarPreference.showsFullURL)
    #expect(header.host.label.stringValue == "example.com")
  }

  /// Copy URL, Show Full URL and Hide Toolbar over a blank part, a disabled button and the
  /// host; nothing over an enabled button or the not-secure lock.
  @Test func theHeadersMenu() throws {
    let tab = browser.addTab(title: "Example", url: "http://example.com/")
    browser.change(tab.with(isNotSecure: true))
    settle()
    let header = controller.toolbar
    func titles(at point: NSPoint) throws -> [String]? {
      header.menu(for: try event(.rightMouseDown, at: point, in: header))?.items.map(\.title)
    }
    func middle(_ view: NSView) -> NSPoint {
      let frame = view.convert(view.bounds, to: header)
      return NSPoint(x: frame.midX, y: frame.midY)
    }
    let blank = NSPoint(x: header.reload.convert(header.reload.bounds, to: header).maxX + 30, y: 16)
    #expect(try titles(at: blank) == ["Copy URL", "", "Show Full URL", "Hide Toolbar"])
    #expect(try titles(at: middle(header.host)) == ["Copy URL", "", "Show Full URL", "Hide Toolbar"])
    #expect(!header.back.isEnabled)
    #expect(try titles(at: middle(header.back)) == ["Copy URL", "", "Show Full URL", "Hide Toolbar"])
    #expect(try titles(at: middle(header.reload)) == nil)
    #expect(header.isShown(header.notSecure))
    #expect(try titles(at: middle(header.notSecure)) == nil)
    // The host has none of its own: the click goes on to the header.
    #expect(header.host.menu(for: try event(.rightMouseDown, at: .zero, in: header.host)) == nil)
  }

  // MARK: Control frames

  /// The frames the window pulls are the views' own, in its coordinates.
  @Test func thePulledFramesAreTheViews() throws {
    let tab = browser.addTab(title: "Example", url: "https://example.com/")
    browser.change(tab.with(indicators: .screenCapture))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    let header = controller.toolbar
    let frames = header.controlFrames()
    func inWindow(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }
    #expect(frames[.siteControls] == inWindow(header.siteControls))
    #expect(frames[.indicator(TabIndicators.screenCapture.rawValue)] == inWindow(header.indicators[0].1))
    #expect(frames[.extensionAction("one")] == inWindow(header.extensions[0]))
    #expect(frames.count == 3)
    #expect(controller.anchorResolver.toolbarControls == frames)
  }

  /// After the pointer has been over the other pane and that pane is then
  /// focused, bubbles hang from its header, not the one focused before.
  @Test func theAnchorFollowsTheFocusedPane() {
    let (mail, _) = split()
    model.hoveredPane = 0
    settle()
    model.hoveredPane = nil
    browser.activate(tab: mail.tabID)
    let anchor = controller.anchor(for: .siteControls, indicator: [], extensionID: nil)
    let leading = controller.toolbar
    #expect(anchor.rect == leading.siteControls.convert(leading.siteControls.bounds, to: nil))
  }

  /// The resolver's card, whose corner extension popups open by, is the
  /// focused pane's where the window shows it (`extensions`, "A popup
  /// from the trailing pane").
  @Test func theAnchorsCardIsTheFocusedPanes() {
    let (mail, _) = split()
    func inWindow(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }
    #expect(controller.anchorResolver.card == inWindow(controller.pageArea.secondCard))
    #expect(abs(controller.anchorResolver.card.maxX - inWindow(controller.secondToolbar).maxX) <= 1)
    browser.activate(tab: mail.tabID)
    settle()
    #expect(controller.anchorResolver.card == inWindow(controller.pageArea.card))
  }

  /// While a Peek shows, bubbles hang from its toolbar, and extension
  /// popups from its card's corner, not the toolbar's behind it
  /// (`browser-window`, "Chromium bubbles over a Peek"; `extensions`,
  /// "Extension popups over a Peek").
  @Test func theAnchorsFollowThePeek() throws {
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    let (parent, _) = try openPeek()
    func inWindow(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }
    let header = controller.peekToolbar
    let resolver = controller.anchorResolver
    #expect(resolver.toolbarControls == header.controlFrames())
    #expect(resolver.anchor(for: .siteControls, indicator: [], extensionID: nil).rect == inWindow(header.siteControls))
    #expect(
      resolver.anchor(for: .extensionAction, indicator: [], extensionID: "one").rect == inWindow(header.extensions[0]))
    // Screen sharing has no icon there: its bubble hangs from the site
    // controls.
    #expect(
      resolver.anchor(for: .indicator, indicator: .screenCapture, extensionID: nil).rect
        == inWindow(header.siteControls))
    #expect(resolver.card == inWindow(controller.pageArea.card.peek.card))
    #expect(abs(resolver.card.maxX - inWindow(header).maxX) <= 1 && abs(resolver.card.maxY - inWindow(header).maxY) <= 1)
    browser.closePeek(of: parent.tabID)
    settle()
    #expect(controller.anchorResolver.toolbarControls == controller.toolbar.controlFrames())
    #expect(controller.anchorResolver.card == inWindow(controller.pageArea.card))
  }

  /// A Peek from the trailing pane of a split: its own toolbar anchors, in
  /// the card that shows it.
  @Test func theAnchorsFollowAPeekInASplit() throws {
    let (_, docs) = split()
    try #require(browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/") != nil)
    settle()
    let card = controller.pageArea.secondCard.peek.card
    #expect(controller.peekToolbar.isDescendant(of: card))
    #expect(controller.anchorResolver.card == card.convert(card.bounds, to: nil))
    #expect(controller.anchorResolver.toolbarControls == controller.peekToolbar.controlFrames())
  }

  // MARK: The Site Control Center (site-control-center)

  /// Clicks the toolbar's site-controls button of `header`, and waits for
  /// the popover.
  private func openSiteControlCenter(from header: PageHeaderView) {
    header.siteControls.onClick()
    settle()
  }

  @Test func theToolbarsButtonPresentsIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(model.siteControlsPopover == .controlCenter)
    #expect(model.siteControlsPopoverPlace == .pane(0))
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    #expect(controller.toolbar.siteControls.ignoresClicks)
    controller.toolbar.siteControlsAnchor.popover?.close()
    // After the popover's closing animation.
    runLoop(within: 2) { model.siteControlsPopover == nil }
    settle()
    #expect(model.siteControlsPopover == nil)
  }

  /// Quick clicks, which count as a double click, reach the button with the
  /// popover open: each did nothing, and the popover stayed.
  @Test func quickClicksOpenAndCloseIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    for isOpen in [true, false, true, false] {
      openSiteControlCenter(from: controller.toolbar)
      #expect((model.siteControlsPopover == .controlCenter) == isOpen)
      #expect((controller.toolbar.siteControlsAnchor.popover != nil) == isOpen)
    }
  }

  /// View › Hide Toolbar: it closes, and one click on the sidebar's button
  /// opens it there.
  @Test func hidingTheToolbarClosesIt() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    controller.setToolbarShown(false)
    settle()
    settle()
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(model.siteControlsPopover == nil)
    let sidebarButton = try #require(
      Self.find("clair.siteControls", in: controller.sidebar.view) as? IconButton)
    sidebarButton.onClick()
    settle()
    #expect(model.siteControlsPopover == .controlCenter && model.siteControlsPopoverPlace == .sidebar)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    model.siteControlsPopover = nil
    settle()
  }

  @Test func pageFullScreenClosesIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    controller.pageFullscreenDidChange(true)
    settle()
    settle()
    #expect(controller.toolbar.isHidden)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(model.siteControlsPopover == nil)
    controller.pageFullscreenDidChange(false)
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    controller.toolbar.siteControlsAnchor.popover?.close()
    settle()
  }

  /// The other pane takes the focus: it closes, and doesn't open beside the
  /// other pane's button.
  @Test func thePaneLosingTheFocusClosesIt() {
    let (mail, _) = split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.secondToolbar)
    #expect(controller.secondToolbar.siteControlsAnchor.popover?.isShown == true)
    browser.activate(tab: mail.tabID)
    settle()
    settle()
    #expect(controller.secondToolbar.siteControlsAnchor.popover == nil)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(model.siteControlsPopover == nil)
  }

  /// The other pane's button focuses its pane and presents it at once: the
  /// header focused before never shows it.
  @Test func theOtherPanesButtonPresentsIt() {
    split()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(model.shownSplit?.focusedIndex == 0)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    #expect(controller.secondToolbar.siteControlsAnchor.popover == nil)
    controller.toolbar.siteControlsAnchor.popover?.close()
    settle()
  }

  /// The Peek's button presents it, and the toolbar's behind it never does.
  /// It goes with the Peek, closed, expanded or left for another tab, and
  /// the toolbar's button then opens it with one click.
  @Test(arguments: ["close", "expand", "leave"])
  func itGoesWithThePeek(how: String) throws {
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    let (parent, _) = try openPeek()
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let peek = controller.peekToolbar
    openSiteControlCenter(from: peek)
    #expect(model.siteControlsPopover == .controlCenter && model.siteControlsPopoverPlace == .peek)
    #expect(peek.siteControlsAnchor.popover?.isShown == true)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    switch how {
    case "close": browser.closePeek(of: parent.tabID)
    case "expand": browser.expandPeek(of: parent.tabID)
    default: browser.activate(tab: other.tabID)
    }
    settle()
    settle()
    #expect(model.shownPeek == nil)
    #expect(peek.siteControlsAnchor.popover == nil)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(model.siteControlsPopover == nil)
    openSiteControlCenter(from: controller.toolbar)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    controller.toolbar.siteControlsAnchor.popover?.close()
    settle()
  }

  @Test func closingTheWindowClosesIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    // Chromium tells the window it's closing, then closes it.
    browser.closeWindow()
    runLoop(within: 2) { controller.toolbar.siteControlsAnchor.popover == nil && model.siteControlsPopover == nil }
    settle()
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(model.siteControlsPopover == nil)
  }

  private static func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier { return view }
    for child in view.subviews { if let found = find(identifier, in: child) { return found } }
    return nil
  }
}

/// The not-secure lock, in the URL field and the toolbar.
@MainActor
struct NotSecureMarkTests {
  @Test func itsSymbolIsAtTheLeadingEdgeOrInTheMiddle() {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let leading = NotSecureMark(text: "Leading")
    let centred = NotSecureMark(text: "Centred", placement: .centred)
    // The URL field sets its frame; the toolbar's is placed by constraints.
    leading.frame = CGRect(origin: CGPoint(x: 10, y: 0), size: leading.size)
    window.contentView?.addSubview(leading)
    window.contentView?.addSubview(constrained: centred)
    NSLayoutConstraint.activate([
      centred.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 10),
      centred.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 30),
      centred.widthAnchor.constraint(equalToConstant: 16), centred.heightAnchor.constraint(equalToConstant: 24),
    ])
    window.contentView?.layoutSubtreeIfNeeded()
    #expect(leading.accessibilityLabel() == "Leading")
    #expect(leading.accessibilityIdentifier() == "clair.notSecure")
    #expect(!centred.mouseDownCanMoveWindow)
    #expect(leading.intrinsicContentSize == leading.size && leading.size.width > 0)
    let symbol = { (mark: NSView) in mark.subviews[0] }
    // The URL field's: the symbol's alignment rectangle at the box's leading
    // edge.
    // Edges land on the screen's pixels, a point apart on some.
    #expect(abs(symbol(leading).alignmentRect(forFrame: symbol(leading).frame).minX) <= 1)
    // The toolbar's: in the middle of 16 × 24.
    let middle = symbol(centred).alignmentRect(forFrame: symbol(centred).frame)
    #expect(abs(middle.midX - 8) <= 1)
    #expect(abs(middle.midY - 12) <= 1)
  }
}

/// A page header laid out at a width, and what it shows there.
@MainActor
struct HeaderUnderTest {
  let header: PageHeaderView
  let width: NSLayoutConstraint

  /// What the header shows at one width: each control's frame in it, by
  /// name, and the host's width.
  struct Step {
    let width: CGFloat
    let frames: [String: CGRect]
    let wholeHostWidth: CGFloat

    subscript(name: String) -> CGRect? { frames[name] }
    var names: Set<String> { Set(frames.keys) }
    /// The host shows with its whole text.
    var hostIsWhole: Bool { frames["host"].map { $0.width >= wholeHostWidth - 1 } ?? false }
  }

  /// Each control by the name the steps give it.
  var controls: [(String, NSView)] {
    var controls: [(String, NSView)] = [
      ("toggle", header.sidebarToggle), ("back", header.back), ("forward", header.forward),
      ("reload", header.reload), ("notSecure", header.notSecure), ("link", header.link),
      ("hostNotSecure", header.hostNotSecure), ("host", header.host), ("info", header.siteInfo),
      ("copy", header.developerLink), ("capture", header.capture), ("console", header.console), ("network", header.network),
      ("inspect", header.inspect),
    ]
    controls += header.indicators.map { ("ind:\($0.1.help.lowercased())", $0.1) }
    controls += header.extensions.map { ("ext:\($0.extensionID)", $0) }
    controls += [("site", header.siteControls), ("split", header.split), ("close", header.close)]
    return controls
  }

  /// The host's width with its background's padding and its whole text, or a
  /// full URL's up to the end of the host.
  var wholeHostWidth: CGFloat { header.host.wholeWidth }

  /// Resizes the header and lays its window out, as AppKit does before it
  /// draws: again while what a pass did asks for another.
  func resize(to width: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
    self.width.constant = width
    header.window?.layoutIfNeeded()
    var pending: [NSView] = [header]
    var unsettled: [String] = []
    while let view = pending.popLast() {
      if view.needsLayout || view.needsUpdateConstraints { unsettled.append("\(type(of: view))") }
      pending += view.subviews
    }
    #expect(unsettled.isEmpty, "not settled at \(width): \(unsettled)", sourceLocation: sourceLocation)
  }

  var step: Step {
    var frames: [String: CGRect] = [:]
    for (name, view) in controls where header.isShown(view) {
      frames[name] = view.convert(view.bounds, to: header)
    }
    return Step(width: width.constant, frames: frames, wholeHostWidth: wholeHostWidth)
  }

  var frames: [String: CGRect] { step.frames }

  /// Resizes the header a point at a time from `start` to `end`, and what
  /// it shows at each width.
  func walk(from start: CGFloat, to end: CGFloat) -> [Step] {
    stride(from: start, through: end, by: start < end ? 1 : -1).map { width in
      resize(to: width)
      return step
    }
  }

  /// The names in the order they left the header, reload with the link
  /// icon as one when they leave together; those that leave at the same
  /// width, on the two sides of the host, by name.
  func order(ofLeaving steps: [Step]) -> [String] {
    changes(in: steps) { $0.names.subtracting($1.names) }
  }

  /// Each control leaves, or comes back, at most once over `steps`: none
  /// flips between two widths.
  func expectEachChangesOnce(_ steps: [Step], sourceLocation: SourceLocation = #_sourceLocation) {
    for changes in [order(ofLeaving: steps), order(ofReturning: steps)] {
      let twice = Dictionary(grouping: changes, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
      #expect(twice.isEmpty, "\(twice) changed more than once", sourceLocation: sourceLocation)
    }
  }

  /// The names in the order they came back.
  func order(ofReturning steps: [Step]) -> [String] {
    changes(in: steps) { $1.names.subtracting($0.names) }
  }

  private func changes(in steps: [Step], _ change: (Step, Step) -> Set<String>) -> [String] {
    var order: [String] = []
    for (before, after) in zip(steps, steps.dropFirst()) {
      var names = change(before, after).subtracting(["host", "notSecure", "hostNotSecure"])
      if names.isSuperset(of: ["reload", "link"]) {
        names.subtract(["reload", "link"])
        names.insert("reload+link")
      }
      order += names.sorted()
    }
    return order
  }

  /// At `step`, each control shows whole, inside the header, centred on
  /// its centre line and clear of the others, the host centred on it, with
  /// no ambiguous layout; and the host is cut only where the side that
  /// reaches it has nothing `page-toolbar` leaves out left.
  func expectWhole(_ step: Step, sourceLocation: SourceLocation = #_sourceLocation) {
    let at = "at \(step.width)"
    let shown = controls.filter { step[$0.0] != nil }
    for (name, view) in shown {
      let frame = step[name]!
      #expect(frame.minX >= -0.5 && frame.maxX <= step.width + 0.5, "\(name) past the edge \(at)", sourceLocation: sourceLocation)
      #expect(abs(frame.midY - header.bounds.midY) <= 1, "\(name) off the centre line \(at)", sourceLocation: sourceLocation)
      if view !== header.host {
        #expect(abs(frame.width - view.intrinsicContentSize.width) <= 1, "\(name) cut \(at)", sourceLocation: sourceLocation)
      }
    }
    for (index, (name, _)) in shown.enumerated() {
      for (other, _) in shown[(index + 1)...] {
        let overlap = step[name]!.intersection(step[other]!)
        #expect(overlap.width < 1, "\(name) over \(other) \(at)", sourceLocation: sourceLocation)
      }
    }
    // The margins hold whenever a control shows beside them.
    let leadingNames = ["toggle", "back", "forward", "reload", "notSecure", "link", "hostNotSecure", "info"]
    let optionalNames = step.names.filter { $0.hasPrefix("ext:") } + ["copy", "capture", "console", "network", "inspect"]
    let trailingNames = step.names.filter { $0.hasPrefix("ind:") } + optionalNames + ["site", "split", "close"]
    let margin = Metrics.PageHeader.margin
    if let first = leadingNames.compactMap({ step[$0] }).map(\.minX).min() {
      #expect(abs(first - margin) <= 1, "the leading margin gave way \(at)", sourceLocation: sourceLocation)
    }
    if let last = trailingNames.compactMap({ step[$0] }).map(\.maxX).max() {
      #expect(abs(step.width - margin - last) <= 1, "the trailing margin gave way \(at)", sourceLocation: sourceLocation)
    }
    if header.state?.content.isDeveloper == true {
      // The URL right after the controls before it, and its host whole while
      // anything that leaves before it shows.
      if let host = step["host"] {
        let end = leadingNames.compactMap { step[$0]?.maxX }.max() ?? 0
        #expect(abs(host.minX - end) <= 1, "the URL away from its button \(at)", sourceLocation: sourceLocation)
        // The controls before it side by side, not spread over the bar's room.
        let count = CGFloat(leadingNames.filter { step[$0] != nil }.count)
        let width = count * PageHeaderView.buttonSize.width + (count - 1) * Metrics.PageHeader.spacing
        #expect(abs(end - margin - width) <= 1, "the controls before the URL apart \(at)", sourceLocation: sourceLocation)
        let shows = optionalNames.contains { step[$0] != nil }
        #expect(step.hostIsWhole || !shows, "the host cut before the controls went \(at)", sourceLocation: sourceLocation)
      }
    } else if let host = step["host"] {
      #expect(abs(host.midX - step.width / 2) <= 1, "the host off the centre \(at)", sourceLocation: sourceLocation)
      if !step.hostIsWhole {
        // The least room each side's controls need, as the header lays
        // them out: reload with the link icon stretches to the host.
        let spacing = Metrics.PageHeader.spacing
        func need(_ names: [String]) -> CGFloat {
          let frames = names.compactMap { step[$0] }
          var total = margin + frames.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(0, frames.count - 1))
          if step["notSecure"] != nil, step["link"] != nil { total -= spacing - Metrics.PageHeader.notSecureGap }
          return total
        }
        let leadingCuts = host.minX - need(leadingNames) < 1
        let trailingCuts = step.width - host.maxX - need(trailingNames) < 1
        #expect(leadingCuts || trailingCuts, "the host cut with room \(at)", sourceLocation: sourceLocation)
        if leadingCuts {
          #expect(step["reload"] == nil, "the host cut before reload went \(at)", sourceLocation: sourceLocation)
        }
        if trailingCuts {
          #expect(!step.names.contains { $0.hasPrefix("ext:") }, "the host cut before the extensions went \(at)", sourceLocation: sourceLocation)
        }
      }
    }
    var pending: [NSView] = [header]
    while let view = pending.popLast() {
      #expect(!view.hasAmbiguousLayout, "\(type(of: view)) is ambiguous \(at)", sourceLocation: sourceLocation)
      pending += view.subviews.filter { !$0.translatesAutoresizingMaskIntoConstraints }
    }
  }
}
