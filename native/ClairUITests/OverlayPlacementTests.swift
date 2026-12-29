// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What shows over the page and the window, pinned to the root's layout
/// guides: find and the notice at the focused pane's top-trailing corner
/// below its header, the link status at its page's bottom-leading corner, the command bar a third of the way down,
/// centred on the window, or on the focused pane for its URL. Each follows the model with
/// nothing telling it.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct OverlayPlacementTests {
  let browser = FakeBrowser()
  let controller: BrowserWindowController
  let mail: FakeTab
  let docs: FakeTab

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.OverlayPlacement.\(UUID().uuidString)")!
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = true
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    controller.model.notice.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    mail = browser.addTab(title: "Mail", url: "https://mail.example/")
    controller.resize(to: NSSize(width: 1400, height: 900))
    settle()
  }

  var root: NSView { controller.rootViewController.view }
  var area: PageAreaView { controller.pageArea }
  var overlays: WindowOverlaysView { controller.overlays }

  /// A few turns of the run loop, for the model's effects, each followed by
  /// a layout.
  func settle(turns: Int = 3) {
    for _ in 0..<turns {
      runLoopTurn()
      root.layoutSubtreeIfNeeded()
    }
  }

  /// `view`'s frame in the root view.
  func frame(of view: NSView) -> CGRect {
    root.convert(view.bounds, from: view)
  }

  func makeSplit() {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    settle()
  }

  /// Opens find on the focused pane.
  func openFind() throws -> FindBarView {
    controller.showFind(text: "", focus: true)
    settle()
    return try #require(overlays.findView)
  }

  func near(_ a: CGFloat, _ b: CGFloat) -> Bool { nearly(a, b, in: root) }

  // MARK: Find and the notice

  /// Find, 10 pt inside the focused pane's top-trailing corner, below its
  /// header; in a split, the focused pane's, and the other's once it has
  /// the focus.
  @Test func findSitsInTheFocusedPanesCorner() throws {
    let find = try openFind()
    let card = area.card
    #expect(near(frame(of: find).maxX, frame(of: card).maxX - 10))
    #expect(near(frame(of: find).minY, frame(of: card.surface).minY + 10))
    #expect(frame(of: card.surface).minY > frame(of: card).minY, "No header above the page")
    makeSplit()
    let focused = controller.model.shownSplit?.focusedIndex == 1 ? area.secondCard : area.card
    #expect(near(frame(of: find).maxX, frame(of: focused).maxX - 10))
    browser.setActive(focused === area.card ? docs.tabID : mail.tabID)
    settle()
    let other = focused === area.card ? area.secondCard : area.card
    #expect(near(frame(of: find).maxX, frame(of: other).maxX - 10))
    #expect(near(frame(of: find).minY, frame(of: other.surface).minY + 10))
  }

  /// A moved divider moves find with its pane in the same layout, with
  /// nothing telling it.
  @Test func findFollowsItsPaneAsTheDividerMoves() throws {
    makeSplit()
    browser.setActive(mail.tabID)
    settle()
    let find = try openFind()
    let leading = area.card
    #expect(near(frame(of: find).maxX, frame(of: leading).maxX - 10))
    browser.setSplitRatio(0.3, of: mail.tabID)
    settle()
    #expect(near(frame(of: find).maxX, frame(of: leading).maxX - 10))
    controller.resize(to: NSSize(width: 1100, height: 800))
    #expect(near(frame(of: find).maxX, frame(of: leading).maxX - 10))
  }

  /// The notice, 8 pt below the focused pane's header and 9 pt in from its
  /// trailing edge, its margin around it; it follows the notice's state with
  /// nothing telling it. A short confirmation is there too, its text cut
  /// short in a pane too narrow for it.
  @Test func theNoticeSitsInTheFocusedPanesCorner() throws {
    let notice = overlays.noticeView
    #expect(notice.bubble == nil)
    #expect(notice.frame.size == .zero)
    controller.model.notice.show(Notice(text: "Copied Current URL", identifier: "clair.copiedURL"))
    settle()
    let bubble = try #require(notice.bubble)
    let card = area.card
    #expect(near(frame(of: bubble).maxX, frame(of: card).maxX - 9))
    #expect(near(frame(of: bubble).minY, frame(of: card.surface).minY + 8))
    #expect(overlays.subviews.last === notice, "The notice isn't above the other overlays")
    _ = try openFind()
    #expect(overlays.subviews.last === notice)
    controller.showToast(String(repeating: "A long confirmation that runs on ", count: 20))
    settle()
    let capsule = try #require(notice.capsule)
    #expect(near(frame(of: capsule).maxX, frame(of: card).maxX - 9))
    #expect(near(frame(of: capsule).minX, frame(of: card).minX + 9))
    #expect(near(frame(of: capsule).minY, frame(of: card.surface).minY + 8))
    #expect(capsule.label.frame.width < capsule.label.intrinsicContentSize.width, "The text isn't cut short")
  }

  // MARK: The link status

  /// The link status at the bottom-leading corner of the page holding the
  /// link, 8 pt in: the page area, a split's pane, the Peek. It follows the
  /// model's tab with nothing telling it. A long address is cut short at 528
  /// pt, or shows as far as the page's width less 8 pt each side.
  @Test func theLinkStatusFollowsThePageThatHoldsTheLink() throws {
    let capsule = CapsuleLabelView(text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    overlays.statusView = capsule
    settle()
    let cards = root.convert(area.cardGuide.frame, from: area)
    #expect(near(frame(of: capsule).minX, cards.minX + 8))
    #expect(near(frame(of: capsule).maxY, cards.maxY - 8))
    let short = capsule.text
    capsule.text = String(repeating: "https://a.long.example/", count: 60)
    settle()
    #expect(near(frame(of: capsule).width, 528))
    overlays.showsWholeStatus = true
    settle()
    #expect(near(frame(of: capsule).width, cards.width - 16))
    overlays.showsWholeStatus = false
    capsule.text = short
    makeSplit()
    controller.model.statusTabID = docs.tabID
    settle()
    let docsCard = controller.model.shownSplit?.index(of: docs.tabID) == 1 ? area.secondCard : area.card
    #expect(near(frame(of: capsule).minX, frame(of: docsCard).minX + 8))
    #expect(near(frame(of: capsule).maxY, frame(of: docsCard).maxY - 8))
    controller.model.statusTabID = mail.tabID
    settle()
    let mailCard = docsCard === area.card ? area.secondCard : area.card
    #expect(near(frame(of: capsule).minX, frame(of: mailCard).minX + 8))
    controller.resize(to: NSSize(width: 1000, height: 700))
    capsule.text = String(repeating: "https://a.long.example/", count: 30)
    settle()
    #expect(frame(of: mailCard).width < 528)
    #expect(near(frame(of: capsule).width, frame(of: mailCard).width - 16))
  }

  @Test func theLinkStatusShowsAtThePeeksCorner() throws {
    let capsule = CapsuleLabelView(text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    overlays.statusView = capsule
    let peek = try #require(browser.openPeek(of: mail.tabID, title: "Peek", url: "https://peek.example/"))
    controller.model.statusTabID = peek.tabID
    settle()
    let card = area.card.peek.card
    #expect(!card.isHidden)
    #expect(near(frame(of: capsule).minX, frame(of: card).minX + 8))
    #expect(near(frame(of: capsule).maxY, frame(of: card).maxY - 8))
  }

  // MARK: The command bar

  /// A third of the way down the window, 766 pt wide and centred on it, or,
  /// for the focused pane's URL while split, over that pane's middle, but 80 pt
  /// from the window's edges, and centred where there's no room for that; no
  /// wider than the window less 40 pt each side. New Tab's opened
  /// over the focused pane, as if to load the page there.
  @Test func theCommandBarIsCentredOnTheWindowOrTheFocusedPane() throws {
    controller.showCommandBar(mode: .newTab)
    settle()
    let bar = try #require(overlays.commandBarView)
    #expect(frame(of: bar).width == 766)
    #expect(near(frame(of: bar).midX, root.bounds.midX))
    #expect(abs(frame(of: bar).minY - root.bounds.height * 0.34) <= 1)
    #expect(frame(of: bar).height == 64)
    controller.model.commandBar?.cancel()
    settle()
    makeSplit()
    browser.setActive(docs.tabID)
    settle()
    controller.showCommandBar(mode: .newTab)
    settle()
    let newTab = try #require(overlays.commandBarView)
    #expect(near(frame(of: newTab).midX, root.bounds.midX), "New Tab's isn't centred on the window")
    controller.showCommandBar(mode: .currentTab)
    settle()
    let split = try #require(overlays.commandBarView)
    let focused = controller.model.shownSplit?.focusedIndex == 1 ? area.secondCard : area.card
    let pane = frame(of: focused)
    let expected = min(max(pane.midX - 383, 80), root.bounds.width - 80 - 766) + 383
    #expect(near(frame(of: split).midX, expected), "\(frame(of: split)) over \(pane)")
    controller.resize(to: NSSize(width: 2300, height: 1000))
    settle()
    let page = frame(of: focused.surface)
    #expect(near(frame(of: split).midX, frame(of: focused).midX), "\(frame(of: split)) over \(frame(of: focused))")
    #expect(abs(frame(of: split).minY - (page.midY - 168)) <= 1)
    controller.resize(to: NSSize(width: 900, height: 420))
    settle()
    #expect(frame(of: split).width == 766)
    #expect(near(frame(of: split).midX, 450))
    #expect(near(frame(of: split).minY, 80))
    controller.resize(to: NSSize(width: 500, height: 300))
    settle()
    #expect(frame(of: split).width == 420)
    #expect(near(frame(of: split).midX, 250))
    // Each command bar takes its constraints with it: four once stayed.
    controller.model.commandBar?.cancel()
    settle()
    let count = overlays.constraints.count
    for mode in [CommandBarMode.currentTab, .newTab] {
      controller.showCommandBar(mode: mode)
      settle()
      controller.model.commandBar?.cancel()
      settle()
    }
    #expect(overlays.constraints.count == count)
  }

  /// A press in the sidebar level with a new pane's command bar reaches the
  /// sidebar. The press closes the pane, and the closed command bar, left in the
  /// window until the next turn, was centred on the other pane, over the row,
  /// which lost the press.
  @Test func aPressThatClosesANewPaneReachesTheSidebar() throws {
    // On screen, so the press finds its window.
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    controller.resize(to: NSSize(width: 984, height: 630))
    controller.addSplitView()
    settle()
    let bar = frame(of: try #require(overlays.commandBarView))
    let sidebar = controller.sidebar.view
    let place = NSPoint(x: frame(of: sidebar).midX, y: bar.midY)
    #expect(!bar.contains(place))
    let press = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: root.convert(place, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: controller.browserWindow.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    overlays.pressBegan(press)
    #expect(controller.model.shownSplit == nil)
    root.layoutSubtreeIfNeeded()
    let hit = root.hitTest(root.convert(place, to: root.superview))
    #expect(hit?.isDescendant(of: sidebar) == true, "\(String(describing: hit)) takes the press")
  }

  // MARK: Soundness

  /// The root with every overlay, at the window's minimum size and a large
  /// one, in a single page and in a split, with no ambiguity or conflict.
  @Test func theRootLaysOutSoundlyWithEachOverlay() throws {
    let sizes = [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)]
    _ = try openFind()
    controller.model.notice.show(Notice(text: "Press |esc| to exit", identifier: "clair.fullscreenNotice"))
    overlays.statusView = CapsuleLabelView(
      text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    settle()
    expectSoundLayout(of: root, sizes: sizes)
    controller.showToast("Copied Link")
    settle()
    makeSplit()
    expectSoundLayout(of: root, sizes: sizes)
    controller.showCommandBar(mode: .currentTab)
    settle()
    #expect(overlays.commandBarView != nil)
    expectSoundLayout(of: root, sizes: sizes)
    browser.separateSplit(of: mail.tabID)
    settle()
    expectSoundLayout(of: root, sizes: sizes)
  }

  // MARK: Observation

  /// The link status shows Chromium's link once it's rested, and leaves
  /// after it.
  @Test func theLinkStatusFollowsTheModel() async {
    // That it waits to show is `StatusCapsuleTests.showsAfterResting`'s: here
    // the run loop's turns may take longer than the wait.
    controller.statusTextDidChange("https://a.example/", isLink: true, tab: mail.tabID)
    #expect(await wait(within: 5) { overlays.statusView?.text == "https://a.example/" })
    controller.statusTextDidChange(nil, isLink: false, tab: mail.tabID)
    // Fading out, or gone: the fade's end, which takes it out of the window,
    // waits on an animation an off-screen window may run late.
    #expect(await wait(within: 5) { (overlays.statusView?.alphaValue ?? 0) == 0 })
  }

  /// Waits, letting the main actor's tasks run, until `condition` holds or
  /// `timeout` passes, laying the window out as it goes. It counts its
  /// turns rather than the clock: while the whole suite runs, other suites'
  /// tests can hold the main actor for longer than the timeout, after which
  /// what this one waits for hasn't had its turn yet.
  func wait(within timeout: TimeInterval, until condition: () -> Bool) async -> Bool {
    for _ in 0..<Int(timeout / 0.02) {
      if condition() { return true }
      try? await Task.sleep(for: .milliseconds(20))
      root.layoutSubtreeIfNeeded()
    }
    return condition()
  }
}
