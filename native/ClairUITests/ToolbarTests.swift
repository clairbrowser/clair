// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The toolbar preference and where the controls show.
@MainActor
struct ToolbarPreferenceTests {
  private let defaults: UserDefaults = {
    let name = "ClairUITests.Toolbar.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }()

  private func makeWindow() -> BrowserWindowController {
    let browser = FakeBrowser()
    browser.addTab(title: "Tab", url: "https://example.com/", at: 0, activate: true)
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = controller
    return controller
  }

  @Test func aChangeReachesEveryWindow() {
    let first = makeWindow()
    let second = makeWindow()
    #expect(first.model.showsPageHeader && second.model.showsPageHeader)
    ToolbarPreference(defaults: defaults).isOn = false
    #expect(!first.model.showsPageHeader && !second.model.showsPageHeader)
    #expect(first.model.sidebarShowsURLField && second.model.sidebarShowsURLField)
    // A window opened afterwards starts without it too.
    #expect(!makeWindow().model.showsPageHeader)
    ToolbarPreference(defaults: defaults).isOn = true
    #expect(first.model.showsPageHeader && second.model.showsPageHeader)
  }

  /// Off until turned on, as in Arc. The key is a stored format.
  @Test func theFullURLReachesEveryWindow() {
    let first = makeWindow()
    let second = makeWindow()
    #expect(!first.model.showsFullURL && !second.model.showsFullURL)
    defaults.set(true, forKey: "ClairShowsFullURLInToolbar")
    #expect(first.model.showsFullURL && second.model.showsFullURL)
    #expect(makeWindow().model.showsFullURL)
  }

  @Test(arguments: [true, false])
  func onePaneFollowsThePreference(showsToolbar: Bool) {
    let policy = PageHeaderPolicy(showsToolbar: showsToolbar, paneCount: 1)
    #expect(policy.panesShowHeader == showsToolbar)
    #expect(policy.sidebarShowsURLField == !showsToolbar)
    #expect(policy.sidebarShowsNavigation == !showsToolbar)
    #expect(policy.togglePane == (showsToolbar ? 0 : nil))
  }

  /// Split view: every pane shows its header whatever the setting. With the
  /// toolbar off, the sidebar keeps its toggle, URL field and pinned
  /// extensions, as in Arc, and only back, forward and reload leave it.
  @Test(arguments: [true, false])
  func twoPanesAlwaysShowHeaders(showsToolbar: Bool) {
    let policy = PageHeaderPolicy(showsToolbar: showsToolbar, paneCount: 2)
    #expect(policy.panesShowHeader)
    #expect(policy.sidebarShowsURLField == !showsToolbar)
    #expect(!policy.sidebarShowsNavigation)
    #expect(policy.togglePane == (showsToolbar ? 0 : nil))
  }

  /// One developer mode page (developer-mode, "Navigation with the sidebar
  /// shown", "… hidden" and "The revealed sidebar beside developer mode
  /// pages"): the bar shows whatever the preference, and the navigation is in
  /// the sidebar's top row while the sidebar is shown, and in the bar while
  /// it's hidden. A hidden sidebar's top row is what it is over any page.
  @Test(arguments: [true, false], [true, false])
  func aDeveloperPageHasTheBar(showsToolbar: Bool, isSidebarHidden: Bool) {
    let policy = PageHeaderPolicy(
      showsToolbar: showsToolbar, paneCount: 1, isDeveloperPage: true, isSidebarHidden: isSidebarHidden)
    #expect(policy.panesShowHeader && policy.peekShowsToolbar == showsToolbar)
    #expect(policy.sidebarShowsURLField == !showsToolbar)
    #expect(policy.sidebarShowsButtons == (!isSidebarHidden || !showsToolbar))
    #expect(policy.sidebarShowsNavigation == policy.sidebarShowsButtons)
    #expect(policy.developerBarShowsNavigation == isSidebarHidden)
    #expect(policy.togglePane == (isSidebarHidden ? 0 : nil))
  }

  /// In a split the developer pane's bar keeps the navigation, and the rest is
  /// as in any split.
  @Test(arguments: [true, false])
  func aSplitIsTheSameWithADeveloperPage(showsToolbar: Bool) {
    let policy = PageHeaderPolicy(showsToolbar: showsToolbar, paneCount: 2, isDeveloperPage: true)
    #expect(policy == PageHeaderPolicy(showsToolbar: showsToolbar, paneCount: 2))
    #expect(policy.developerBarShowsNavigation && policy.sidebarShowsButtons == !showsToolbar)
  }

  @Test func theModelFollowsThePolicy() {
    let toolbarOff = ToolbarPreference(defaults: UserDefaults(suiteName: "ToolbarTests.off")!)
    toolbarOff.isOn = false
    let browser = FakeBrowser()
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces,
      preferences: SidebarPreferences(defaults: UserDefaults(suiteName: "ToolbarTests")!),
      toolbarPreference: toolbarOff)
    browser.clairWindow = controller
    let mail = browser.addTab(title: "Mail")
    let news = browser.addTab(title: "News")
    let model = controller.model
    #expect(!model.showsPageHeader && model.sidebarShowsURLField)
    // A split shows both panes' headers.
    browser.makeSplit(mail.tabID, with: news.tabID)
    #expect(model.paneCount == 2)
    #expect(model.showsPageHeader && model.sidebarShowsURLField && !model.sidebarShowsNavigation)
    // Bubbles attach to the controls the user used last.
    #expect(!model.bubblesInSidebar)
    model.usedSidebarControls = true
    #expect(model.bubblesInSidebar)
  }
}

/// What each page header holds.
struct PageHeaderContentTests {
  @Test func aPeekHasExtensionsAndSiteControlsButNoToggleIndicatorsOrSplitButton() {
    let peek = PageHeaderContent.peek
    #expect(peek.showsExtensions && peek.showsSiteControls)
    #expect(!peek.showsSidebarToggle)
    #expect(!peek.showsIndicators)
    #expect(!peek.showsSplitButton && !peek.showsClose)
    #expect(peek.showsReload)
    #expect(peek.identifier == "clair.peekToolbar")
  }
}

/// Where bubbles attach while the toolbar shows.
@MainActor
struct ToolbarAnchorTests {
  let sidebarSite = CGRect(x: 20, y: 700, width: 24, height: 24)
  let toolbarSite = CGRect(x: 1160, y: 758, width: 32, height: 32)
  let toolbarScreen = CGRect(x: 1052, y: 758, width: 32, height: 32)
  let toolbarPinned = CGRect(x: 1124, y: 760, width: 32, height: 28)
  let downloads = CGRect(x: 8, y: 9, width: 32, height: 32)
  let card = CGRect(x: 228, y: 10, width: 962, height: 780)

  func resolver(sidebarInPlace: Bool, toolbarShown: Bool, prefersSidebar: Bool = false) -> AnchorResolver {
    AnchorResolver(
      sidebarInPlace: sidebarInPlace,
      controls: [.siteControls: sidebarSite, .downloads: downloads],
      card: card, toolbarShown: toolbarShown,
      toolbarControls: [
        .siteControls: toolbarSite,
        .indicator(TabIndicators.screenCapture.rawValue): toolbarScreen,
        .extensionAction("pinned"): toolbarPinned,
      ],
      prefersSidebar: prefersSidebar)
  }

  /// A split with the toolbar off shows the controls in the sidebar and the
  /// pane headers: bubbles attach where the user clicked, while the sidebar
  /// is in place.
  @Test func theSidebarWinsWhenUsedLast() {
    let used = resolver(sidebarInPlace: true, toolbarShown: true, prefersSidebar: true)
    #expect(used.anchorsInSidebar)
    #expect(used.anchor(for: .siteControls, indicator: [], extensionID: nil).rect == sidebarSite)
    let revealed = resolver(sidebarInPlace: false, toolbarShown: true, prefersSidebar: true)
    #expect(!revealed.anchorsInSidebar)
    #expect(revealed.anchor(for: .siteControls, indicator: [], extensionID: nil).rect == toolbarSite)
  }

  /// With the sidebar shown, hidden, or revealed (never in place): below the
  /// toolbar's control.
  @Test(arguments: [true, false])
  func theToolbarsControlsWin(sidebarInPlace: Bool) {
    let resolver = resolver(sidebarInPlace: sidebarInPlace, toolbarShown: true)
    let site = resolver.anchor(for: .siteControls, indicator: [], extensionID: nil)
    #expect(site.rect == toolbarSite)
    #expect(site.edge == .bottom)
    #expect(resolver.anchor(for: .indicator, indicator: .screenCapture, extensionID: nil).rect == toolbarScreen)
    // The camera, the microphone and location have none: the site controls.
    for indicator in [TabIndicators.camera, .microphone, .location] {
      #expect(resolver.anchor(for: .indicator, indicator: indicator, extensionID: nil).rect == toolbarSite)
    }
    #expect(resolver.anchor(for: .extensionAction, indicator: [], extensionID: "pinned").rect == toolbarPinned)
    // A left-out extension falls back to the site controls.
    #expect(resolver.anchor(for: .extensionAction, indicator: [], extensionID: "other").rect == toolbarSite)
  }

  /// Page info opened from the developer bar hangs from its "i", and from the
  /// site controls where there's no bar.
  @Test func pageInfoHangsFromTheSiteInfoButton() {
    var resolver = resolver(sidebarInPlace: true, toolbarShown: true)
    #expect(resolver.anchor(for: .siteInfo, indicator: [], extensionID: nil).rect == toolbarSite)
    let siteInfo = CGRect(x: 233, y: 758, width: 32, height: 24)
    resolver.toolbarControls[.siteInfo] = siteInfo
    #expect(resolver.anchor(for: .siteInfo, indicator: [], extensionID: nil).rect == siteInfo)
    #expect(resolver.anchor(for: .siteControls, indicator: [], extensionID: nil).rect == toolbarSite)
  }

  @Test func downloadsStayInTheSidebar() {
    let anchor = resolver(sidebarInPlace: true, toolbarShown: true).anchor(
      for: .downloads, indicator: [], extensionID: nil)
    #expect(anchor.rect == downloads)
    #expect(anchor.edge == .trailing)
  }

  /// Page full screen: the controller says the toolbar isn't shown, and
  /// bubbles fall back to the card's corner.
  @Test func pageFullscreenFallsBack() {
    let anchor = resolver(sidebarInPlace: false, toolbarShown: false).anchor(
      for: .siteControls, indicator: [], extensionID: nil)
    #expect(anchor.edge == .bottom)
    #expect(anchor.rect.origin == CGPoint(x: card.minX + AnchorResolver.fallbackInset, y: card.maxY))
  }

  @Test func toolbarOffKeepsTodaysResults() {
    let anchor = resolver(sidebarInPlace: true, toolbarShown: false).anchor(
      for: .siteControls, indicator: [], extensionID: nil)
    #expect(anchor.rect == sidebarSite)
    #expect(anchor.edge == .trailing)
  }

  /// The controller hands the toolbar's state to the resolver.
  @Test func theWindowResolvesWithItsToolbar() {
    let defaults = UserDefaults(suiteName: "ClairUITests.ToolbarAnchor.\(UUID().uuidString)")!
    let browser = FakeBrowser()
    browser.addTab(title: "Tab", url: "https://example.com/", at: 0, activate: true)
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      toolbarPreference: ToolbarPreference(defaults: defaults))
    #expect(controller.anchorResolver.toolbarShown)
    controller.pageFullscreenDidChange(true)
    #expect(!controller.anchorResolver.toolbarShown)
    controller.pageFullscreenDidChange(false)
    controller.setToolbarShown(false)
    #expect(!controller.anchorResolver.toolbarShown)
    #expect(!ToolbarPreference(defaults: defaults).isOn)
  }
}

/// Extension popups over the toolbar.
@MainActor
struct ToolbarPopupPlacementTests {
  let size = NSSize(width: 273, height: 406)
  let visible = NSRect(x: 0, y: 0, width: 1512, height: 944)

  @Test func theTopTrailingCornerIsAtTheGivenPlace() {
    let frame = ExtensionPopupWindow.frame(size: size, topTrailing: NSPoint(x: 910, y: 904), visible: visible)
    #expect(frame.maxX == 910)
    #expect(frame.maxY == 904)
    #expect(frame.size == size)
  }

  @Test func aWindowNearTheScreensEdgeKeepsItOnScreen() {
    // The window's card starts near the leading edge, so the corner leaves
    // too little room for the popup's width; and near the bottom.
    let frame = ExtensionPopupWindow.frame(size: size, topTrailing: NSPoint(x: 100, y: 200), visible: visible)
    #expect(frame.minX == visible.minX + ExtensionPopupWindow.screenMargin)
    #expect(frame.minY == visible.minY + ExtensionPopupWindow.screenMargin)
    #expect(visible.contains(frame))
  }

  /// A page that resizes itself keeps the popup's top-trailing corner over
  /// the toolbar, and its top-leading corner beside a sidebar button.
  @Test func resizingKeepsThePlacementsCorner() {
    let frame = NSRect(x: 852, y: 500, width: 320, height: 200)
    let size = NSSize(width: 264, height: 177)
    let toolbar = ExtensionPopupWindow.resized(frame, to: size, placement: .topTrailing(.zero))
    #expect(toolbar.maxX == frame.maxX && toolbar.maxY == frame.maxY && toolbar.size == size)
    let beside = ExtensionPopupWindow.resized(frame, to: size, placement: .besideAnchor)
    #expect(beside.minX == frame.minX && beside.maxY == frame.maxY && beside.size == size)
  }
}

/// View › Hide Toolbar.
@MainActor
struct ToolbarMenuTests {
  private let defaults: UserDefaults = {
    let name = "ClairUITests.ToolbarMenu.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }()

  /// Chromium's View menu once Hide Sidebar is in it.
  private func mainMenu() -> (NSMenu, NSMenu) {
    let main = NSMenu()
    let view = NSMenu(title: "View")
    let sidebar = NSMenuItem(title: "Hide Sidebar", action: SidebarMenuTarget.action, keyEquivalent: "s")
    sidebar.tag = MainMenuTitles.hideSidebarTag
    view.addItem(sidebar)
    view.addItem(.separator())
    view.addItem(NSMenuItem(title: "Collapse Pinned Tabs", action: nil, keyEquivalent: ""))
    main.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = NSMenu(title: "File")
    main.addItem(withTitle: "View", action: nil, keyEquivalent: "").submenu = view
    return (main, view)
  }

  @Test func addedOnceAfterHideSidebar() throws {
    let (main, view) = mainMenu()
    let target = ToolbarMenuTarget(preference: ToolbarPreference(defaults: defaults))
    let item = try #require(MainMenuTitles.addToolbarItem(to: main, target: target))
    #expect(view.items.firstIndex(of: item) == 1)
    #expect(item.keyEquivalent == "d")
    #expect(item.keyEquivalentModifierMask == [.command, .shift])
    #expect(item.target === target)
    #expect(MainMenuTitles.addToolbarItem(to: main, target: target) === item)
    #expect(view.items.filter { $0.action == ToolbarMenuTarget.action }.count == 1)
  }

  @Test func itsTitleFollowsThePreference() throws {
    let (main, _) = mainMenu()
    let preference = ToolbarPreference(defaults: defaults)
    let target = ToolbarMenuTarget(preference: preference)
    let item = try #require(MainMenuTitles.addToolbarItem(to: main, target: target))
    #expect(target.validateMenuItem(item))
    #expect(item.title == "Hide Toolbar")
    NSApplication.shared.sendAction(ToolbarMenuTarget.action, to: target, from: item)
    #expect(!preference.isOn)
    #expect(target.validateMenuItem(item))
    #expect(item.title == "Show Toolbar")
    NSApplication.shared.sendAction(ToolbarMenuTarget.action, to: target, from: item)
    #expect(preference.isOn)
  }

  @Test func aMenuWithoutHideSidebarGetsNothing() {
    let main = NSMenu()
    main.addItem(withTitle: "View", action: nil, keyEquivalent: "").submenu = NSMenu(title: "View")
    let target = ToolbarMenuTarget(preference: ToolbarPreference(defaults: defaults))
    #expect(MainMenuTitles.addToolbarItem(to: main, target: target) == nil)
  }
}

/// View › Hide Sidebar, which ClairUI makes and titles.
@MainActor
struct SidebarMenuTests {
  private final class Window: SidebarToggling {
    var isSidebarHidden = false
    func toggleSidebar() { isSidebarHidden.toggle() }
  }

  /// Chromium's menu bar, with its View menu found by `IDC_VIEW_MENU` and
  /// titled in French, as Chromium's titles follow its language.
  private func mainMenu(viewItems: [NSMenuItem] = []) -> (NSMenu, NSMenu) {
    let main = NSMenu()
    main.addItem(withTitle: "Fichier", action: nil, keyEquivalent: "").submenu = NSMenu(title: "Fichier")
    let view = NSMenu(title: "Présentation")
    for item in viewItems {
      view.addItem(item)
    }
    view.addItem(NSMenuItem(title: "Toujours afficher la barre de favoris", action: nil, keyEquivalent: ""))
    let viewItem = main.addItem(withTitle: "Présentation", action: nil, keyEquivalent: "")
    viewItem.tag = PinsMenu.viewMenuTag
    viewItem.submenu = view
    return (main, view)
  }

  @Test func addedOnceAtTheTopOfTheViewMenu() throws {
    let (main, view) = mainMenu()
    let target = SidebarMenuTarget()
    let item = try #require(MainMenuTitles.addSidebarItem(to: main, target: target))
    #expect(view.items.firstIndex(of: item) == 0)
    #expect(view.items[1].isSeparatorItem)
    #expect(item.title == "Hide Sidebar")
    #expect(item.keyEquivalent == "s")
    #expect(item.keyEquivalentModifierMask == .command)
    #expect(item.tag == kClairHideSidebarTag)
    #expect(item.action == SidebarMenuTarget.action)
    #expect(item.target === target)
    #expect(MainMenuTitles.addSidebarItem(to: main, target: target) === item)
    #expect(view.items.count == 3)
  }

  /// An older engine has added its own item: it stays as it is.
  @Test func theEnginesItemIsLeftAlone() throws {
    let engineTarget = NSObject()
    let engineItem = NSMenuItem(title: "Hide Sidebar", action: NSSelectorFromString("toggleSidebar:"), keyEquivalent: "s")
    engineItem.tag = MainMenuTitles.hideSidebarTag
    engineItem.target = engineTarget
    let (main, view) = mainMenu(viewItems: [engineItem, .separator()])
    let item = try #require(MainMenuTitles.addSidebarItem(to: main, target: SidebarMenuTarget()))
    #expect(item === engineItem)
    #expect(item.target === engineTarget)
    #expect(view.items.count == 3)
    #expect(view.items.filter { $0.tag == kClairHideSidebarTag }.count == 1)
  }

  @Test func aMenuBarWithoutAViewMenuGetsNothing() {
    let main = NSMenu()
    main.addItem(withTitle: "View", action: nil, keyEquivalent: "").submenu = NSMenu(title: "View")
    #expect(MainMenuTitles.addSidebarItem(to: main, target: SidebarMenuTarget()) == nil)
    #expect(MainMenuTitles.addSidebarItem(to: nil, target: SidebarMenuTarget()) == nil)
  }

  @Test func itsTitleFollowsTheWindowsSidebar() throws {
    let (main, _) = mainMenu()
    let window = Window()
    let target = SidebarMenuTarget()
    target.currentWindow = { window }
    let item = try #require(MainMenuTitles.addSidebarItem(to: main, target: target))
    #expect(target.validateMenuItem(item))
    #expect(item.title == "Hide Sidebar")
    NSApplication.shared.sendAction(SidebarMenuTarget.action, to: target, from: item)
    #expect(window.isSidebarHidden)
    #expect(target.validateMenuItem(item))
    #expect(item.title == "Show Sidebar")
    NSApplication.shared.sendAction(SidebarMenuTarget.action, to: target, from: item)
    #expect(!window.isSidebarHidden)
    #expect(target.validateMenuItem(item))
    #expect(item.title == "Hide Sidebar")
  }

  /// With no browser window key, as with Settings in front, the item is off.
  @Test func itIsOffWithoutABrowserWindow() throws {
    let (main, _) = mainMenu()
    let target = SidebarMenuTarget()
    target.currentWindow = { nil }
    let item = try #require(MainMenuTitles.addSidebarItem(to: main, target: target))
    #expect(!target.validateMenuItem(item))
    #expect(item.title == "Hide Sidebar")
    NSApplication.shared.sendAction(SidebarMenuTarget.action, to: target, from: item)
  }
}

/// Settings › General's "Location bar" row.
@MainActor
struct LocationBarPickerTests {
  private let defaults: UserDefaults = {
    let name = "ClairUITests.LocationBar.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }()

  @Test func choosingWritesThePreference() {
    let preference = ToolbarPreference(defaults: defaults)
    let binding = Binding(get: { preference.isOn }, set: { preference.isOn = $0 })
    let picker = LocationBarPicker(showsToolbar: binding)
    picker.choose(.sidebar)
    #expect(!ToolbarPreference(defaults: defaults).isOn)
    #expect(LocationBarPicker.options(showsToolbar: preference.isOn).map(\.isChosen) == [false, true])
    picker.choose(.toolbar)
    #expect(ToolbarPreference(defaults: defaults).isOn)
  }
}

/// Every toolbar button but the link is Arc's 32 × 24, and the sidebar's stay
/// square: the buttons as the window shows them.
@MainActor struct ToolbarButtonSizeTests {
  private func window(showsToolbar: Bool) -> BrowserWindowController {
    let name = "ClairUITests.ToolbarButtonSize.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    let preference = ToolbarPreference(defaults: defaults)
    preference.isOn = showsToolbar
    let browser = FakeBrowser()
    browser.addTab(title: "Tab", url: "https://example.com/", at: 0, activate: true)
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      toolbarPreference: preference)
    browser.clairWindow = controller
    runLoopTurn()
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    return controller
  }

  private func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier && !view.isHidden { return view }
    for child in view.subviews { if let found = find(identifier, in: child) { return found } }
    return nil
  }

  @Test func sidebarButtonsStaySquare() throws {
    let sidebar = window(showsToolbar: false).sidebar.view
    #expect(try #require(find("clair.reload", in: sidebar)).frame.size == CGSize(width: 32, height: 32))
    #expect(try #require(find("clair.back", in: sidebar)).frame.size == CGSize(width: 32, height: 32))
    #expect(URLFieldView.buttonSize == 28)
  }
}
