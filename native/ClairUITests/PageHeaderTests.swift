// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The page toolbar, a split's pane headers and the Peek's toolbar in AppKit
/// (migrate-window-to-appkit D11, D12): what each shows, where, what its
/// clicks and menus do, the frames bubbles hang from, and the Site Control
/// Center closing when its button goes away.
@MainActor
@Suite(.serialized)
struct PageHeaderTests {
  private let host = FakeHost()
  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  private let defaults: UserDefaults
  /// The windows of headers made on their own, kept until the tests end.
  private static var windows: [NSWindow] = []

  init() {
    defaults = UserDefaults(suiteName: "PageHeaderTests")!
    defaults.removePersistentDomain(forName: "PageHeaderTests")
    browser = FakeBrowser(host: host)
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), pinsPreferences: PinsPreferences(defaults: defaults),
      toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = controller
    settle()
  }

  private var model: BrowserWindowModel { controller.model }

  /// Lets observation updates run, and lays the window out.
  private func settle(_ seconds: TimeInterval = 0.05) {
    RunLoop.main.run(until: .now + seconds)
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

  /// A header of its own, `width` wide, in a window of its own, for the
  /// window's model.
  private func header(width: CGFloat, slot: PageHeaderSlot = .pane(0)) -> PageHeaderView {
    let header = PageHeaderView(model: model, slot: slot)
    header.actions = controller
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: width, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    Self.windows.append(window)
    header.frame = NSRect(x: 0, y: 0, width: width, height: ToolbarArrangement.height)
    window.contentView?.addSubview(header)
    settle()
    header.layoutSubtreeIfNeeded()
    return header
  }

  private func expectCentre(_ view: NSView, _ x: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(view.frame.midX - x) <= 0.5, "\(view.accessibilityIdentifier()) at \(view.frame.midX), not \(x)", sourceLocation: sourceLocation)
    #expect(view.frame.midY == ToolbarArrangement.height / 2, sourceLocation: sourceLocation)
    #expect(view.frame.height == Metrics.IconButton.toolbarHeight, sourceLocation: sourceLocation)
  }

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

  @Test func theFirstSlotShowsTheActiveTabsToolbar() {
    browser.addTab(title: "Example", url: "https://example.com/")
    let state = PageHeaderState(model: model, slot: .pane(0))
    #expect(state.content == .tab)
    #expect(state.hostText == "example.com" && !state.isPlaceholder)
    #expect(state.hasTab && state.isFocusedPane && !state.isOtherPane && state.paneTabID == nil)
    #expect(state.content.identifier == "clair.toolbar")
    #expect(state.content.label == "Toolbar")
    #expect(state.layoutContent.hasLink)
  }

  @Test func aNewTabPageShowsThePlaceholder() {
    browser.addTab(url: "chrome://newtab/")
    let state = PageHeaderState(model: model, slot: .pane(0))
    #expect(state.hostText == URLDisplay.placeholder)
    #expect(state.isPlaceholder)
    #expect(!state.layoutContent.hasLink)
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

  /// Each role's centre comes from the arrangement, and a role it leaves out
  /// has none.
  @Test func eachRoleHasItsCentre() throws {
    let content = ToolbarArrangement.Content(
      leadingCount: 3, hasNotSecure: true, hostWidth: 70, trailingFixedCount: 2, extensionCount: 2,
      indicatorCount: 1)
    let layout = ToolbarArrangement(width: 962, content: content)
    #expect(layout.centre(of: .leading(0)) == 21)
    #expect(layout.centre(of: .leading(2)) == 94.75)
    #expect(layout.centre(of: .leading(3)) == nil)
    #expect(layout.centre(of: .reload) == 132)
    #expect(layout.centre(of: .host) == 481)
    #expect(layout.centre(of: .link) == 436.5)
    // Before the link, 2 pt from it.
    #expect(layout.centre(of: .notSecure) == 417)
    #expect(layout.centre(of: .trailingFixed(0)) == 941)
    #expect(layout.centre(of: .trailingFixed(1)) == 905)
    #expect(layout.centre(of: .trailingFixed(2)) == nil)
    // The first pinned farthest from the site controls.
    #expect(layout.centre(of: .pinnedExtension(0)) == 833)
    #expect(layout.centre(of: .pinnedExtension(1)) == 869)
    #expect(layout.centre(of: .indicator(0)) == 797)
    #expect(layout.centre(of: .indicator(1)) == nil)
  }

  // MARK: Where the controls go

  @Test func theTabsToolbarAt962() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    let header = header(width: 962)
    expectCentre(header.sidebarToggle, 21)
    expectCentre(header.back, 57.75)
    expectCentre(header.forward, 94.75)
    expectCentre(header.reload, 132)
    expectCentre(header.split, 962 - 21)
    expectCentre(header.siteControls, 962 - 57)
    for button in [header.sidebarToggle, header.back, header.forward, header.reload, header.split, header.siteControls] {
      #expect(button.frame.width == 32)
    }
    #expect(abs(header.host.frame.midX - 481) <= 0.5)
    #expect(header.host.frame.height == ToolbarArrangement.hostHeight)
    // The link is 22 pt and reaches 1.5 pt over the host's room.
    let arrangement = ToolbarArrangement(width: 962, content: try #require(header.state).layoutContent)
    #expect(header.link.frame.size == CGSize(width: 22, height: 24))
    #expect(abs(header.link.frame.maxX - (arrangement.hostMinX + 1.5)) <= 0.5)
    #expect(header.close.isHidden && header.notSecure.isHidden)
  }

  /// As the header narrows, it hides what the arrangement leaves out: at
  /// 382 pt reload and the link, which go together, and the first pinned
  /// extension, the split button taking a slot; at 322 pt both extensions.
  @Test(arguments: [962, 382, 322] as [CGFloat])
  func narrowHeadersLeaveControlsOut(width: CGFloat) throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.extensionActionsDidChange([
      FakeExtensionAction(id: "one", name: "One"), FakeExtensionAction(id: "two", name: "Two"),
    ])
    let header = header(width: width)
    let arrangement = ToolbarArrangement(width: width, content: try #require(header.state).layoutContent)
    #expect(header.reload.isHidden == (arrangement.reload == nil))
    #expect(header.link.isHidden == (arrangement.link == nil))
    #expect(header.extensions.map(\.isHidden) == arrangement.extensions.map { $0 == nil })
    for (button, centre) in zip(header.extensions, arrangement.extensions) {
      if let centre { expectCentre(button, centre) }
    }
    switch width {
    case 962: #expect(!header.reload.isHidden && header.extensions.allSatisfy { !$0.isHidden })
    case 382: #expect(header.reload.isHidden && header.link.isHidden && header.extensions.map(\.isHidden) == [true, false])
    default: #expect(header.extensions.allSatisfy { $0.isHidden })
    }
  }

  /// A collapsed pane's header hides what only an expanded one shows, and
  /// shows it under the pointer.
  @Test func aCollapsedPaneHidesItsControls() {
    let (mail, _) = split()
    browser.change(current(mail).with(indicators: .camera))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    settle()
    let header = controller.toolbar
    for view in [header.reload, header.split, header.siteControls] as [NSView] { #expect(view.isHidden) }
    #expect(header.indicators.allSatisfy(\.1.isHidden) && header.indicators.count == 1)
    #expect(header.extensions.allSatisfy(\.isHidden) && header.extensions.count == 1)
    #expect(!header.close.isHidden && !header.link.isHidden && !header.back.isHidden)
    #expect(identifiers(header) == ["clair.hideSidebar", "clair.back", "clair.forward", "clair.urlField", "clair.copyURL", "clair.closePane"])
    model.hoveredPane = 0
    settle(0.3)
    for view in [header.reload, header.split, header.siteControls] as [NSView] { #expect(!view.isHidden) }
    #expect(!header.indicators[0].1.isHidden && !header.extensions[0].isHidden)
  }

  // MARK: Accessibility

  @Test func theToolbarIsAGroupOfItsControlsInOrder() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One", badge: "7")])
    let tab = browser.addTab(title: "Camera", url: "https://camera.example/")
    browser.change(tab.with(indicators: .camera, isNotSecure: true))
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
    #expect(header.host.accessibilityLabel() == "camera.example")
    #expect(header.indicators[0].1.accessibilityLabel() == "Camera")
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
  /// (split-view, D3), and a double-click there still acts as the title
  /// bar's.
  @Test func aBlankPressFocusesTheOtherPane() throws {
    let (mail, _) = split()
    let header = controller.toolbar
    var doubleClicks = 0
    header.onDoubleClick = { doubleClicks += 1 }
    let blank = NSPoint(x: header.forward.frame.maxX + 10, y: 16)
    #expect(header.hitTest(header.convert(blank, to: header.superview)) === header)
    header.mouseDown(with: try event(.leftMouseDown, at: blank, in: header, clickCount: 2))
    #expect(browser.commands.contains("activate \(mail.tabID)"))
    #expect(doubleClicks == 1)
  }

  /// The host opens the command bar on a click; a press that moves 5 pt or
  /// lasts 0.8 s doesn't (migrate-window-to-appkit D11).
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

  /// Copy URL and Hide Toolbar over a blank part, a disabled button and the
  /// host; nothing over an enabled button or the not-secure lock.
  @Test func theHeadersMenu() throws {
    let tab = browser.addTab(title: "Example", url: "http://example.com/")
    browser.change(tab.with(isNotSecure: true))
    settle()
    let header = controller.toolbar
    func titles(at point: NSPoint) throws -> [String]? {
      header.menu(for: try event(.rightMouseDown, at: point, in: header))?.items.map(\.title)
    }
    let blank = NSPoint(x: header.reload.frame.maxX + 30, y: 16)
    #expect(try titles(at: blank) == ["Copy URL", "", "Hide Toolbar"])
    #expect(try titles(at: NSPoint(x: header.host.frame.midX, y: 16)) == ["Copy URL", "", "Hide Toolbar"])
    #expect(!header.back.isEnabled)
    #expect(try titles(at: NSPoint(x: header.back.frame.midX, y: 16)) == ["Copy URL", "", "Hide Toolbar"])
    #expect(try titles(at: NSPoint(x: header.reload.frame.midX, y: 16)) == nil)
    #expect(try titles(at: NSPoint(x: header.notSecure.frame.midX, y: 16)) == nil)
    // The host has none of its own: the click goes on to the header.
    #expect(header.host.menu(for: try event(.rightMouseDown, at: .zero, in: header.host)) == nil)
  }

  // MARK: Control frames

  /// The frames the window pulls are the views' own, in its coordinates.
  @Test func thePulledFramesAreTheViews() throws {
    let tab = browser.addTab(title: "Example", url: "https://example.com/")
    browser.change(tab.with(indicators: .camera))
    controller.extensionActionsDidChange([FakeExtensionAction(id: "one", name: "One")])
    let header = controller.toolbar
    let frames = header.controlFrames()
    #expect(frames[.siteControls] == header.convert(header.siteControls.frame, to: nil))
    #expect(frames[.indicator(TabIndicators.camera.rawValue)] == header.convert(header.indicators[0].1.frame, to: nil))
    #expect(frames[.extensionAction("one")] == header.convert(header.extensions[0].frame, to: nil))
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
    #expect(anchor.rect == leading.convert(leading.siteControls.frame, to: nil))
  }

  // MARK: The Site Control Center (site-control-center, D12)

  /// Clicks the toolbar's site-controls button of `header`, and waits for
  /// the popover.
  private func openSiteControlCenter(from header: PageHeaderView) {
    header.siteControls.onClick()
    settle()
  }

  @Test func theToolbarsButtonPresentsIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(model.isSiteControlCenterOpen)
    #expect(model.siteControlCenterPlace == .pane(0))
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    #expect(controller.toolbar.siteControls.ignoresClicks)
    // Closed without its animation, which never ends on a CI runner whose screen
    // doesn't draw, so `popoverDidClose` comes at once.
    controller.toolbar.siteControlsAnchor.popover?.animates = false
    controller.toolbar.siteControlsAnchor.popover?.close()
    settle()
    #expect(!model.isSiteControlCenterOpen)
  }

  /// View › Hide Toolbar: it closes, and one click on the sidebar's button
  /// opens it there.
  @Test func hidingTheToolbarClosesIt() throws {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    controller.setToolbarShown(false)
    settle()
    settle()
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(!model.isSiteControlCenterOpen)
    let sidebarButton = try #require(
      Self.find("clair.siteControls", in: controller.sidebar.view) as? IconButtonView)
    sidebarButton.onClick()
    settle()
    #expect(model.isSiteControlCenterOpen && model.siteControlCenterPlace == .sidebar)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    model.isSiteControlCenterOpen = false
    settle()
  }

  @Test func pageFullScreenClosesIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    controller.pageFullscreenDidChange(true)
    settle()
    settle()
    #expect(controller.toolbar.isHidden)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(!model.isSiteControlCenterOpen)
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
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.secondToolbar)
    #expect(controller.secondToolbar.siteControlsAnchor.popover?.isShown == true)
    browser.activate(tab: mail.tabID)
    settle()
    settle()
    #expect(controller.secondToolbar.siteControlsAnchor.popover == nil)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(!model.isSiteControlCenterOpen)
  }

  /// The other pane's button focuses its pane and presents it at once: the
  /// header focused before never shows it.
  @Test func theOtherPanesButtonPresentsIt() {
    split()
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(model.shownSplit?.focusedIndex == 0)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    #expect(controller.secondToolbar.siteControlsAnchor.popover == nil)
    controller.toolbar.siteControlsAnchor.popover?.close()
    settle()
  }

  @Test func closingTheWindowClosesIt() {
    browser.addTab(title: "Example", url: "https://example.com/")
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    openSiteControlCenter(from: controller.toolbar)
    #expect(controller.toolbar.siteControlsAnchor.popover?.isShown == true)
    // Chromium tells the window it's closing, then closes it.
    browser.closeWindow()
    settle(0.8)
    #expect(controller.toolbar.siteControlsAnchor.popover == nil)
    #expect(!model.isSiteControlCenterOpen)
  }

  private static func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier { return view }
    for child in view.subviews { if let found = find(identifier, in: child) { return found } }
    return nil
  }
}

/// The not-secure lock, in the URL field and the toolbar (D11).
@MainActor
struct NotSecureMarkTests {
  @Test func itsSymbolIsAtTheLeadingEdgeOrInTheMiddle() {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let leading = NotSecureMark(text: "Leading")
    let centred = NotSecureMark(text: "Centred", placement: .centred)
    leading.frame = CGRect(origin: CGPoint(x: 10, y: 0), size: leading.size)
    centred.frame = CGRect(x: 10, y: 30, width: 16, height: 24)
    for mark in [leading, centred] {
      window.contentView?.addSubview(mark)
      // Laid out now, whether or not AppKit has a pass for a window that
      // never shows.
      mark.layout()
    }
    #expect(leading.accessibilityLabel() == "Leading")
    #expect(leading.accessibilityIdentifier() == "clair.notSecure")
    #expect(!centred.mouseDownCanMoveWindow)
    let drawn = { (mark: NSView) in mark.subviews[0].frame }
    // The URL field's: the image at the box's leading edge, its alignment
    // rectangle's inset before it, on the nearest pixel.
    #expect(drawn(leading).width > 0)
    #expect(drawn(leading).minX <= 0 && drawn(leading).minX >= -1)
    // The toolbar's: in the middle of 16 × 24, to within its alignment
    // rectangle's inset and a pixel.
    #expect(abs(drawn(centred).midX - 8) <= 1)
    #expect(abs(drawn(centred).midY - 12) <= 0.5)
  }
}
