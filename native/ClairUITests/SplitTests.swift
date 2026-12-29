// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Split view's rules.
struct SplitLogicTests {
  let area = CGRect(x: 10, y: 0, width: 1010, height: 700)

  @Test func thePanesShareTheAreaBesideTheGap() {
    let panes = SplitLogic.paneFrames(in: area, ratio: 0.5)
    #expect(panes[0] == CGRect(x: 10, y: 0, width: 500, height: 700))
    #expect(panes[1] == CGRect(x: 520, y: 0, width: 500, height: 700))
    #expect(SplitLogic.dividerFrame(in: area, ratio: 0.5) == CGRect(x: 510, y: 0, width: 10, height: 700))
    let uneven = SplitLogic.paneFrames(in: area, ratio: 0.3)
    #expect(uneven[0].width == 300 && uneven[1].width == 700)
  }

  /// Each page keeps its least width, taken from the wider pane, and the
  /// panes are equal where two such pages don't fit.
  @Test(arguments: [
    (width: 610.0, ratio: 0.3, leading: 210.0), (610, 0.8, 390), (430, 0.3, 210), (429, 0.3, 210), (310, 0.8, 150),
  ])
  func aNarrowAreaTakesFromTheWiderPane(width: Double, ratio: Double, leading: Double) {
    let panes = SplitLogic.paneFrames(in: CGRect(x: 0, y: 0, width: width, height: 700), ratio: ratio)
    #expect(panes[0].width == leading && panes[1].maxX == width)
  }

  /// Beside the docked sidebar a drag is still the sidebar's.
  @Test func theSidebarsBandTakesNoDrop() {
    #expect(SplitLogic.belongsToSidebar(CGPoint(x: 49, y: 10), in: area, sidebarIsDocked: true))
    #expect(!SplitLogic.belongsToSidebar(CGPoint(x: 50, y: 10), in: area, sidebarIsDocked: true))
    #expect(!SplitLogic.belongsToSidebar(CGPoint(x: 11, y: 10), in: area, sidebarIsDocked: false))
  }

  @Test func onlyTheSamePanesTheOtherWayRoundAreASwap() {
    #expect(SplitLogic.isSwap(from: [1, 2], to: [2, 1]))
    #expect(!SplitLogic.isSwap(from: [1, 2], to: [2, 3]))
    #expect(!SplitLogic.isSwap(from: [], to: [2, 1]) && !SplitLogic.isSwap(from: [1, 2], to: []))
  }

  @Test func theDividerKeepsEachPageWideEnough() {
    // 1000 pt beside the gap: each page at least 210 pt.
    #expect(SplitLogic.ratio(forDividerAt: 0, width: 1010, current: 0.5) == 0.21)
    #expect(SplitLogic.ratio(forDividerAt: 1010, width: 1010, current: 0.5) == 0.79)
    #expect(SplitLogic.ratio(forDividerAt: 305, width: 1010, current: 0.5) == 0.3)
    // Too narrow for two such pages: the ratio holds.
    #expect(SplitLogic.ratio(forDividerAt: 100, width: 400, current: 0.4) == 0.4)
  }

  @Test func theDividerSnapsToEqualPanesNearTheCentre() {
    #expect(SplitLogic.snappedRatio(forDividerAt: 516, width: 1010, current: 0.4) == 0.5)
    #expect(SplitLogic.snappedRatio(forDividerAt: 600, width: 1010, current: 0.5) != 0.5)
  }

  @Test func theSingleMenuListsTodaysOtherUnsplitTabs() {
    let mail = FakeTab(id: 1, title: "Mail")
    let news = FakeTab(id: 2, title: "News", splitPartnerID: 3, isLeadingPane: true)
    let docs = FakeTab(id: 3, title: "Docs", splitPartnerID: 2)
    let plan = FakeTab(id: 4, title: "Plan")
    let menu = SplitLogic.singlePageMenu(shown: 1, today: [mail, news, docs, plan])
    #expect(menu == [.heading("Split with Tab"), .tab(4, title: "Plan"), .separator, .newTab])
    #expect(SplitLogic.splitWithTabSubmenu(for: 4, today: [mail, plan]) == [.tab(1, title: "Mail"), .separator, .newTab])
  }

  @Test func aPanesMenuMovesTheOtherWay() {
    #expect(
      SplitLogic.paneMenu(isLeading: true) == [
        .moveLeft(isEnabled: false), .moveRight(isEnabled: true), .separator, .separateTabs, .closeThisTab,
      ])
    #expect(SplitLogic.paneMenu(isLeading: false).prefix(2) == [.moveLeft(isEnabled: true), .moveRight(isEnabled: false)])
  }

  @Test func aDropLandsOnTheHalfOrThePaneUnderIt() {
    let bounds = CGRect(x: 0, y: 0, width: 1010, height: 700)
    #expect(SplitLogic.dropZone(at: CGPoint(x: 100, y: 10), in: bounds, split: nil) == .half(.leading))
    #expect(SplitLogic.dropZone(at: CGPoint(x: 900, y: 10), in: bounds, split: nil) == .half(.trailing))
    let split = ShownSplit(leadingID: 1, trailingID: 2, ratio: 0.3, focusedIndex: 0)
    #expect(SplitLogic.dropZone(at: CGPoint(x: 400, y: 10), in: bounds, split: split) == .pane(1))
    #expect(SplitLogic.dropZone(at: CGPoint(x: 200, y: 10), in: bounds, split: split) == .pane(0))
    #expect(SplitLogic.dropZone(at: CGPoint(x: 2000, y: 10), in: bounds, split: split) == nil)
    // Where the divider is now, dragged from the split's ratio.
    #expect(SplitLogic.dropZone(at: CGPoint(x: 400, y: 10), in: bounds, split: split, dividerMidX: 600) == .pane(0))
  }

  @Test func shownTabsAndSplitRowsMakeNoDropZone() {
    let shown = FakeTab(id: 1, title: "Shown")
    let other = FakeTab(id: 2, title: "Other")
    let paired = FakeTab(id: 3, title: "Paired", splitPartnerID: 4)
    #expect(SplitLogic.acceptsDrop(of: other, shown: nil, activeTabID: 1))
    #expect(!SplitLogic.acceptsDrop(of: shown, shown: nil, activeTabID: 1))
    #expect(!SplitLogic.acceptsDrop(of: paired, shown: nil, activeTabID: 1))
    let split = ShownSplit(leadingID: 1, trailingID: 5, ratio: 0.5, focusedIndex: 0)
    #expect(!SplitLogic.acceptsDrop(of: shown, shown: split, activeTabID: 1))
    #expect(SplitLogic.acceptsDrop(of: other, shown: split, activeTabID: 1))
    // A closed pin opens first, unless it's a pinned split's, which is a
    // split row.
    #expect(SplitLogic.acceptsDrop(of: nil, shown: nil, activeTabID: 1))
    #expect(!SplitLogic.acceptsDrop(of: nil, isPinnedSplit: true, shown: nil, activeTabID: 1))
  }

  @Test func theLinkStatusNamesWhatAClickDoes() {
    let url = "https://example.com/"
    #expect(SplitLogic.linkStatus(url: url, modifiers: [], opensPeekOnShiftClick: true, inPeek: false) == url)
    #expect(
      SplitLogic.linkStatus(url: url, modifiers: .option, opensPeekOnShiftClick: true, inPeek: false)
        == "Open https://example.com/ in Split View")
    #expect(
      SplitLogic.linkStatus(url: url, modifiers: .shift, opensPeekOnShiftClick: true, inPeek: false)
        == "Open https://example.com/ in Peek")
    #expect(SplitLogic.linkStatus(url: url, modifiers: .shift, opensPeekOnShiftClick: false, inPeek: false) == url)
    // In a Peek, Option+click splits its tab, and Shift+click opens a tab.
    #expect(
      SplitLogic.linkStatus(url: url, modifiers: .option, opensPeekOnShiftClick: true, inPeek: true)
        == "Open \(url) in Split View")
    #expect(SplitLogic.linkStatus(url: url, modifiers: .shift, opensPeekOnShiftClick: true, inPeek: true) == url)
    #expect(SplitLogic.linkStatus(url: url, modifiers: [.option, .command], opensPeekOnShiftClick: true, inPeek: false) == url)
  }

  /// A split's pane headers show with the toolbar off, where Hide Toolbar
  /// and Show Full URL would do nothing.
  @Test(arguments: [true, false])
  func theHeadersMenuOffersHideToolbarOnlyWhileItsOn(showsToolbar: Bool) {
    func titles(canCopy: Bool) -> [String?] {
      PageHeaderView.menuItems(
        canCopy: canCopy, showsToolbar: showsToolbar, showsFullURL: false, copy: {}, setFullURL: { _ in }, hide: {}
      ).map(\.title)
    }
    #expect(titles(canCopy: true) == (showsToolbar ? ["Copy URL", nil, "Show Full URL", "Hide Toolbar"] : ["Copy URL"]))
    #expect(titles(canCopy: false) == (showsToolbar ? ["Show Full URL", "Hide Toolbar"] : []))
  }

  @Test func paneHeadersExpandWhileFocusedOrHovered() {
    let leading = PageHeaderContent.pane(leading: true, toggle: true, expanded: false)
    #expect(leading.showsSidebarToggle && !leading.showsReload && !leading.showsSplitButton && leading.showsClose)
    #expect(!leading.showsSiteControls && !leading.showsExtensions && !leading.showsIndicators)
    // With the toolbar off, the sidebar keeps the toggle.
    let untoggled = PageHeaderContent.pane(leading: true, toggle: false, expanded: false)
    #expect(!untoggled.showsSidebarToggle)
    let trailing = PageHeaderContent.pane(leading: false, toggle: false, expanded: true)
    #expect(!trailing.showsSidebarToggle && trailing.showsReload && trailing.showsSplitButton)
    #expect(trailing.showsSiteControls && trailing.showsClose)
    #expect(trailing.identifier == "clair.paneToolbar.1")
    #expect(PageHeaderContent.tab.showsSplitButton && !PageHeaderContent.tab.showsClose)
    #expect(!PageHeaderContent.peek.showsSplitButton)
  }
}

/// One row for a split, its tabs in pane order.
struct SplitRowListTests {
  @Test func aSplitsTrailingPaneFoldsIntoItsRow() {
    let mail = FakeTab(id: 1, title: "Mail")
    let news = FakeTab(id: 2, title: "News", splitPartnerID: 3, isLeadingPane: true)
    let docs = FakeTab(id: 3, title: "Docs", splitPartnerID: 2)
    let tabs: [any ClairTab] = [mail, news, docs]
    #expect(TabListLogic.rows(tabs).map(\.title) == ["Mail", "News"])
    #expect(TabListLogic.highlightedRow(activeTabID: 3, in: tabs) == 2)
    #expect(TabListLogic.rowFamily(2, in: tabs) == [2, 3])
    #expect(SplitLogic.shownSplit(activeTabID: 3, in: tabs) == ShownSplit(leadingID: 2, trailingID: 3, ratio: 0.5, focusedIndex: 1))
    #expect(SplitLogic.shownSplit(activeTabID: 1, in: tabs) == nil)
  }

  /// Hovered, a selected Today split's chips each have a ×, and one that
  /// isn't selected has one × at its end instead, which closes both its
  /// pages, as Arc's.
  @MainActor
  @Test(arguments: [true, false])
  func aTodaySplitsButtonFollowsTheSelection(selected: Bool) throws {
    let w = PinWindow(suite: "aTodaySplitsButtonFollowsTheSelection\(selected)")
    let docs = w.browser.addTab(title: "Docs")
    let news = w.browser.addTab(title: "News")
    w.browser.split(tab: news.tabID, with: docs.tabID, side: .trailing)
    if !selected { _ = w.browser.addTab(title: "Mail") }
    let tab = try #require(w.host.tab(news.tabID))
    guard
      case .split(let content) = SplitRows.today(
        tab, model: w.model, highlighted: w.model.highlightedTab, moveTargets: [], actions: w.controller)
    else {
      Issue.record("The split isn't a row of chips")
      return
    }
    #expect(content.button == (selected ? nil : .closeSplit))
    #expect((content.onChipClose != nil) == selected)
    guard !selected else { return }
    content.onButton()
    #expect(w.host.tab(news.tabID) == nil && w.host.tab(docs.tabID) == nil)
  }
}

/// The fake engine's splits, which the window tests rely on.
@MainActor
struct FakeSplitTests {
  let browser = FakeBrowser()
  let window = RecordingWindow()
  let mail: FakeTab
  let news: FakeTab
  let docs: FakeTab

  init() {
    browser.clairWindow = window
    docs = browser.addTab(title: "Docs")
    news = browser.addTab(title: "News")
    mail = browser.addTab(title: "Mail")
  }

  private func tab(_ tab: FakeTab) -> FakeTab { browser.host.tab(tab.tabID)! }

  @Test func closingAPaneLeavesTheOtherAlone() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    browser.close(tab: docs.tabID)
    #expect(!browser.tabs.contains { $0.tabID == docs.tabID })
    #expect(tab(mail).splitPartnerID == ClairTabIDNone)
    #expect(browser.activeTabID == mail.tabID)
  }

  @Test func aPeekOpensInSplitWithItsParent() {
    let peek = browser.openPeek(of: mail.tabID, title: "Peek")!
    browser.openPeekInSplit(of: mail.tabID)
    #expect(tab(mail).splitPartnerID == peek.tabID)
    #expect(tab(peek).peekParentID == ClairTabIDNone)
    #expect(browser.activeTabID == peek.tabID)
  }

  @Test func showingASplitFocusesThePaneFocusedLast() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    browser.activate(tab: news.tabID)
    browser.showSplit(of: mail.tabID)
    #expect(browser.activeTabID == docs.tabID)
  }

  /// A split with a pinned tab's page holds a copy, the page staying alone
  /// with its pin; a closed pin's copy opens at its pinned URL, and the pin
  /// stays closed.
  @Test func aSplitWithAPinsPageHoldsACopy() throws {
    let host = browser.host
    let plan = host.addPin(url: "https://plan.example/", title: "Plan")
    browser.openPin(plan)
    let page = try #require(host.boundTab(of: plan))
    browser.split(tab: page.tabID, with: news.tabID, side: .trailing)
    let copy = try #require(host.tab(tab(news).splitPartnerID))
    #expect(copy.tabID != page.tabID && copy.pinID == nil && copy.isLeadingPane)
    #expect(copy.urlText == "https://plan.example/")
    #expect(host.boundTab(of: plan)?.splitPartnerID == ClairTabIDNone)
    let calendar = host.addPin(url: "https://cal.example/", title: "Calendar")
    let closedCopy = try #require(host.tab(browser.openCopy(ofPin: calendar)))
    #expect(closedCopy.urlText == "https://cal.example/" && closedCopy.pinID == nil)
    #expect(host.boundTab(of: calendar) == nil)
  }

  /// Duplicate copies a Today split's pages as the row below it, and a closed
  /// pinned split's pinned URLs as the first row, leaving it closed.
  @Test func duplicatingASplitCopiesItsPages() throws {
    let host = browser.host
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    browser.duplicateSplit(of: mail.tabID)
    let rows = TabListLogic.rows(browser.tabs).map(\.tabID)
    let splitRow = try #require(rows.firstIndex(of: mail.tabID))
    let lead = try #require(host.tab(rows[splitRow + 1]))
    let trail = try #require(host.tab(lead.splitPartnerID))
    #expect(lead.title == "Mail" && lead.isLeadingPane && trail.title == "Docs")
    // Shown, the copy of the pane focused last focused.
    #expect(browser.activeTabID == trail.tabID)
    let pins = host.addSplit(("https://plan.example/", "Plan"), ("https://cal.example/", "Calendar"))
    let splitID = try #require(host.pinRecord(pins[0])?.splitID)
    browser.duplicatePinnedSplit(splitID)
    let firstRow = try #require(TabListLogic.rows(browser.tabs).first)
    let first = try #require(host.tab(firstRow.tabID))
    #expect(first.urlText == "https://plan.example/" && first.isLeadingPane)
    #expect(host.tab(first.splitPartnerID)?.urlText == "https://cal.example/")
    #expect(pins.allSatisfy { host.boundTab(of: $0) == nil })
  }
}

/// Pinned and favorited splits in the fake store.
@MainActor
struct FakePinnedSplitTests {
  let host = FakeHost()

  @Test func aPinnedSplitIsOneItem() {
    host.addPin(url: "https://mail.example/", title: "Mail")
    host.addSplit(("https://news.example/", "News"), ("https://docs.example/", "Docs"), ratio: 0.4)
    let items = host.pinnedItems(inSpace: FakeHost.homeID)
    #expect(items.count == 2)
    let split = items[1].split
    #expect(split?.pins.map(\.title) == ["News", "Docs"])
    #expect(abs((split?.ratio ?? 0) - 0.4) < 0.001)
    #expect(split?.pins.allSatisfy { $0.pinnedSplitID == split?.pinnedSplitID } == true)
    let rows = PinsLogic.pinnedRows(items, collapsed: false, highlighted: ClairTabIDNone)
    #expect(rows.count == 2)
    if case .split = rows[1] {} else { Issue.record("The split isn't one row") }
  }
}

/// Records each width a view takes, from its frame's notifications.
@MainActor
private final class WidthRecorder: NSObject {
  var widths: Set<CGFloat> = []
  @objc func changed(_ note: Notification) {
    if let view = note.object as? NSView { widths.insert(view.frame.width) }
  }
}

/// Every width `view` takes while `body` runs.
@MainActor
func widths(of view: NSView, during body: () -> Void) -> Set<CGFloat> {
  let recorder = WidthRecorder()
  view.postsFrameChangedNotifications = true
  NotificationCenter.default.addObserver(
    recorder, selector: #selector(WidthRecorder.changed(_:)), name: NSView.frameDidChangeNotification, object: view)
  body()
  NotificationCenter.default.removeObserver(recorder)
  return recorder.widths
}

/// The window's split view.
@MainActor
struct SplitWindowTests {
  let browser = FakeBrowser()
  let controller: BrowserWindowController
  let mail: FakeTab
  let docs: FakeTab

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.Split.\(UUID().uuidString)")!
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults))
    browser.clairWindow = controller
    docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    mail = browser.addTab(title: "Mail", url: "https://mail.example/")
  }

  /// A turn of the run loop, for the model's effects, then a layout.
  private func settle() {
    for _ in 0..<3 {
      runLoopTurn()
      controller.rootViewController.view.layoutSubtreeIfNeeded()
    }
  }

  @Test func eachPaneShowsItsPage() {
    let root = controller.pageArea
    settle()
    #expect(root.secondCard.isHiddenOrHasHiddenAncestor)
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    #expect(controller.model.shownSplit == ShownSplit(leadingID: mail.tabID, trailingID: docs.tabID, ratio: 0.5, focusedIndex: 1))
    #expect(root.card.pageView === browser.pageView(for: mail.tabID))
    #expect(root.secondCard.pageView === browser.pageView(for: docs.tabID))
    #expect(root.focusedCard === root.secondCard)
    // Swapped: the pages change cards.
    browser.swapSplit(of: docs.tabID)
    #expect(root.card.pageView === browser.pageView(for: docs.tabID))
    #expect(root.secondCard.pageView === browser.pageView(for: mail.tabID))
    // Separated: the focused tab alone.
    browser.separateSplit(of: docs.tabID)
    #expect(controller.model.shownSplit == nil)
    #expect(root.card.pageView === browser.pageView(for: docs.tabID))
    #expect(root.secondCard.pageView == nil)
  }

  /// Regression: a pinned tab's page became a Today split's pane, its row
  /// was highlighted with the split's, and selecting it showed the split.
  @Test func aSplitFromAPinnedTabLeavesThePinsRowAndPageAlone() throws {
    let model = controller.model
    controller.pin(tab: mail.tabID)
    let pinID = try #require(model.pin(ofTab: mail.tabID)?.pinID)
    browser.activate(tab: mail.tabID)
    // As Option+click in its page does.
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    let split = try #require(model.shownSplit)
    #expect(split.leadingID != mail.tabID && split.trailingID == docs.tabID)
    #expect(model.activePin == nil)
    controller.openPin(pinID)
    #expect(model.activeTabID == mail.tabID && model.shownSplit == nil)
    #expect(model.activePin?.pinID == pinID)
  }

  /// A pin dropped on the page, on a pane or on a row, and its Split with Tab
  /// ›, each split a copy of its page in the Today tab's place, the pin
  /// keeping its page, unsplit.
  @Test func eachWayOfSplittingAPinSplitsACopy() throws {
    let host = browser.host
    let news = browser.addTab(title: "News", url: "https://news.example/")
    controller.pin(tab: mail.tabID)
    let pinID = try #require(controller.model.pin(ofTab: mail.tabID)?.pinID)
    func expectACopy(beside tabID: TabID, at row: Int, leading: Bool) throws {
      let copy = try #require(host.tab(host.tab(tabID)?.splitPartnerID ?? ClairTabIDNone))
      #expect(copy.pinID == nil && copy.urlText == "https://mail.example/" && copy.isLeadingPane == leading)
      #expect(TabListLogic.rows(browser.tabs).firstIndex { $0.tabID == tabID || $0.tabID == copy.tabID } == row)
      #expect(host.boundTab(of: pinID)?.tabID == mail.tabID)
      #expect(host.tab(mail.tabID)?.splitPartnerID == ClairTabIDNone)
    }
    // On the page's trailing half, which shows News, first in Today.
    browser.activate(tab: news.tabID)
    controller.pageArea.pageDrop.onDrop?(.pin(pinID), .half(.trailing))
    try expectACopy(beside: news.tabID, at: 0, leading: false)
    // On the trailing pane: the copy there takes another copy's place.
    controller.pageArea.pageDrop.onDrop?(.pin(pinID), .pane(1))
    try expectACopy(beside: news.tabID, at: 0, leading: false)
    // On Docs's row, leading.
    browser.separateSplit(of: news.tabID)
    let docsRow = try #require(TabListLogic.rows(browser.tabs).firstIndex { $0.tabID == docs.tabID })
    controller.drop(.pin(pinID), on: .split(onto: .tab(docs.tabID), side: .leading))
    try expectACopy(beside: docs.tabID, at: docsRow, leading: true)
    // Its Split with Tab › News.
    browser.separateSplit(of: docs.tabID)
    let newsRow = try #require(TabListLogic.rows(browser.tabs).firstIndex { $0.tabID == news.tabID })
    let item = try #require(
      controller.splitWithTabItems(tab: nil, pin: pinID).first { $0.title == "News" })
    guard case .icon(_, _, let run) = item else {
      Issue.record("News isn't an item with its favicon")
      return
    }
    run()
    try expectACopy(beside: news.tabID, at: newsRow, leading: true)
  }

  @Test func addSplitViewWhileSplitSaysItCant() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    controller.addSplitView()
    #expect(controller.model.notice.notice?.text == "Cannot Add New Pane")
  }

  @Test func addSplitViewOpensTheCommandBarOnTheNewPane() {
    controller.addSplitView()
    let split = controller.model.shownSplit
    #expect(split?.leadingID == mail.tabID)
    #expect(split?.focusedIndex == 1)
    #expect(controller.model.commandBar != nil)
  }

  @Test func aTabsMenuSplitsItWithTheChosenTab() {
    let items = controller.splitWithTabItems(tab: docs.tabID, pin: nil)
    #expect(items.compactMap(\.title) == ["Mail", "New Tab"])
    guard case .icon(_, _, let run) = items[0] else {
      Issue.record("Mail isn't an item with its favicon")
      return
    }
    run()
    #expect(browser.host.tab(docs.tabID)?.splitPartnerID == mail.tabID)
    #expect(browser.host.tab(docs.tabID)?.isLeadingPane == true)
    #expect(browser.activeTabID == mail.tabID)
  }

  @Test func theMenuBarItemsFollowTheSplit() {
    let menu = SplitMenu()
    menu.currentController = { [controller] in controller }
    let tabs = TabsMenu()
    tabs.currentController = { [controller] in controller }
    let main = NSMenu()
    let viewItem = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
    viewItem.tag = PinsMenu.viewMenuTag
    viewItem.submenu = NSMenu(title: "View")
    main.addItem(viewItem)
    #expect(menu.install(in: main))
    let view = main.items[0].submenu!
    #expect(view.items.map(\.title) == ["Add Split View", "Close Split Pane", "Separate Tabs", ""])
    let close = menu.items[.closeSplitPane]!
    #expect(close.keyEquivalent == "-" && close.keyEquivalentModifierMask == [.control, .shift])
    #expect(!menu.validateMenuItem(close))
    #expect(tabs.validateMenuItem(tabs.items[.splitWithTab]!))
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    #expect(menu.validateMenuItem(close))
    #expect(!tabs.validateMenuItem(tabs.items[.splitWithTab]!))
    // Close Split Pane closes the focused pane.
    menu.choose(close)
    #expect(!browser.tabs.contains { $0.tabID == docs.tabID })
    #expect(controller.model.shownSplit == nil)
  }

  /// Switching between a split and a single tab resized pages to the other
  /// layout's width, the one arriving before the panes changed or the one
  /// leaving after, so each page a switch showed or brought back drew at
  /// the wrong width and laid out again: Wikipedia visibly so. A page keeps
  /// the width of its own layout through every switch.
  @Test func aSwitchBetweenASplitAndATabResizesNoPage() throws {
    let news = browser.addTab(title: "News", url: "https://news.example/")
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    controller.resize(to: NSSize(width: 1400, height: 900))
    settle()
    let mailPage = try #require(browser.pageView(for: mail.tabID))
    let newsPage = try #require(browser.pageView(for: news.tabID))
    let half = mailPage.frame.width
    browser.show(tab: news.tabID)
    settle()
    let whole = newsPage.frame.width
    #expect(half < whole / 2)
    let switches = {
      for _ in 0..<2 {
        self.browser.show(tab: self.mail.tabID)
        self.settle()
        self.browser.show(tab: news.tabID)
        self.settle()
      }
    }
    var newsWidths: Set<CGFloat> = []
    let mailWidths = widths(of: mailPage) { newsWidths = widths(of: newsPage, during: switches) }
    #expect(mailWidths.subtracting([half]).isEmpty, "\(mailWidths) but \(half)")
    #expect(newsWidths.subtracting([whole]).isEmpty, "\(newsWidths) but \(whole)")
    #expect(mailPage.frame.width == half && newsPage.frame.width == whole)
  }

  /// The divider's position for its centre at `x` in the panes: the
  /// divider takes no room, and the gap is centred on it.
  private func position(centredAt x: CGFloat) -> CGFloat { x }

  @Test func theDividerSnapsToEqualPanesAsItMoves() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    controller.resize(to: NSSize(width: 1400, height: 900))
    settle()
    let panes = controller.panes
    let width = panes.panesView.bounds.width
    panes.dragDivider(to: position(centredAt: width / 2 - 150))
    #expect(controller.model.liveSplitRatio != 0.5)
    // Within the snap distance: equal panes, which the engine keeps.
    panes.dragDivider(to: position(centredAt: width / 2 + 12))
    #expect(controller.model.liveSplitRatio == 0.5)
    #expect(browser.host.tab(mail.tabID)?.splitRatio == 0.5)
    // The grabber rests faint until the pointer is over it.
    #expect(panes.panesView.grabberAlpha == PanesSplitView.restingAlpha)
  }

  /// Double-clicking the divider centres it; the second click doesn't drag
  /// it back to the pointer.
  @Test func doubleClickingTheDividerCentresIt() throws {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    controller.resize(to: NSSize(width: 1400, height: 900))
    settle()
    let panes = controller.panes
    let divider = panes.panesView
    panes.dragDivider(to: position(centredAt: divider.bounds.width / 2 - 150))
    #expect((browser.host.tab(mail.tabID)?.splitRatio ?? 0.5) < 0.45)
    let rect = divider.dividerRect
    let point = divider.convert(CGPoint(x: rect.midX, y: rect.midY), to: nil)
    // The second press of a double-click; the first is a press like any.
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
        eventNumber: 0, clickCount: 2, pressure: 1))
    divider.mouseDown(with: event)
    #expect(browser.host.tab(mail.tabID)?.splitRatio == 0.5)
    #expect(controller.model.liveSplitRatio == 0.5)
    settle()
    let leading = try #require(divider.arrangedSubviews.first).frame.width
    #expect(leading == PanesViewController.position(of: 0.5, width: divider.bounds.width))
  }

  @Test func aDraggedRatioBelongsToItsSplit() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    guard let split = controller.model.shownSplit else {
      Issue.record("No split")
      return
    }
    controller.model.liveSplitPanes = split.paneIDs
    controller.model.liveSplitRatio = 0.3
    #expect(controller.model.liveRatio(of: split) == 0.3)
    let other = ShownSplit(leadingID: 90, trailingID: 91, ratio: 0.6, focusedIndex: 0)
    #expect(controller.model.liveRatio(of: other) == nil)
    // Another split shown, or none: the dragged ratio goes.
    browser.separateSplit(of: docs.tabID)
    controller.settleSplitRatio()
    #expect(controller.model.liveSplitRatio == nil)
  }

  @Test func theTrailingPanesPageFillsTheWindowInPageFullScreen() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    let root = controller.pageArea
    controller.resize(to: NSSize(width: 1400, height: 900))
    controller.model.isPageFullscreen = true
    settle()
    #expect(controller.model.shownSplit?.focusedIndex == 1)
    #expect(root.focusedCard === root.secondCard)
    #expect(!root.secondCard.isHiddenOrHasHiddenAncestor && root.card.isHiddenOrHasHiddenAncestor)
    #expect(root.convert(root.secondCard.bounds, from: root.secondCard) == root.paneArea)
    #expect(root.paneArea == root.bounds)
    #expect(root.secondCard.pageView === browser.pageView(for: docs.tabID))
  }

  @Test func pinCommandsActOnTheFocusedPane() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    // The row stays highlighted on its leading pane.
    #expect(controller.model.highlightedTab == mail.tabID)
    #expect(controller.model.commandTab == docs.tabID)
  }

  @Test func aDraggedSplitShowsBothIcons() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    #expect(controller.model.icons(of: .tab(mail.tabID)).count == 2)
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    #expect(controller.model.icons(of: .tab(other.tabID)).count == 1)
  }

  @Test func theSplitButtonsMenuHasAHeadingAndItsTabs() {
    var chosen: SplitLogic.MenuEntry?
    let entries = SplitLogic.singlePageMenu(shown: docs.tabID, today: browser.tabs)
    // Its menu opens on the press, but VoiceOver reads it as a button.
    let button = SplitButtonView()
    button.makeMenu = { NSMenu() }
    #expect(button.accessibilityRole() == .button)
    let menu = SplitButtonView.menu(entries, icon: { _ in nil }) { chosen = $0 }
    #expect(menu.items.map(\.title) == ["Split with Tab", "Mail", "", "New Tab"])
    #expect(menu.items[0].isSectionHeader)
    // A page without a favicon shows the blank square.
    #expect(menu.items[1].image === HistoryMenuBuilder.placeholderIcon)
    if #available(macOS 27, *) {
      #expect(menu.items[1].preferredImageVisibility == .visible)
    }
    let mailItem = menu.items[1]
    _ = (mailItem.target as? NSObject)?.perform(mailItem.action, with: mailItem)
    #expect(chosen == .tab(mail.tabID, title: "Mail"))
    let pane = SplitButtonView.menu(SplitLogic.paneMenu(isLeading: true), icon: { _ in nil }) { _ in }
    #expect(!pane.items[0].isEnabled && pane.items[1].isEnabled)
  }

  @Test func theLinkStatusLaysTheWindowOutWhenItsWordsChange() {
    let root = controller.overlays
    let capsule = CapsuleLabelView(
      text: "https://docs.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    root.statusView = capsule
    controller.resize(to: NSSize(width: 1000, height: 700))
    let narrow = capsule.frame.width
    // Option's words make it wider, at the same height, in the next pass.
    capsule.text = "Option-click to open in split view: https://docs.example/"
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    #expect(capsule.frame.width > narrow)
    #expect(capsule.frame.height == 27)
  }
}
