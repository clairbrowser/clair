// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What shows over the page and the window, pinned to the root's layout
/// guides (adopt-idiomatic-appkit-window D6, rule 3; tasks 7.1 and 7.4):
/// find and the notice at the focused pane's top-trailing corner below its
/// header, the toast at the page area's bottom, the link status at its
/// page's bottom-leading corner, the command bar a third of the way down,
/// centred on the window or the focused pane. Each follows the model with
/// nothing telling it.
@MainActor
@Suite(.serialized)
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
    controller.toastWait = { _ in try? await Task.sleep(for: .seconds(60)) }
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
      RunLoop.main.run(until: .now + 0.02)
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

  // MARK: Find and the notice (7.1)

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

  /// The notice, 8 pt inside the focused pane's top-trailing corner, below
  /// its header, its margin around it; it follows the notice's state with
  /// nothing telling it.
  @Test func theNoticeSitsInTheFocusedPanesCorner() throws {
    let notice = overlays.noticeView
    #expect(notice.bubble == nil)
    #expect(notice.frame.size == .zero)
    controller.model.notice.show(Notice(text: "Copied Current URL", identifier: "clair.copiedURL"))
    settle()
    let bubble = try #require(notice.bubble)
    let card = area.card
    #expect(near(frame(of: bubble).maxX, frame(of: card).maxX - 8))
    #expect(near(frame(of: bubble).minY, frame(of: card.surface).minY + 8))
    #expect(overlays.subviews.last === notice, "The notice isn't above the other overlays")
    _ = try openFind()
    #expect(overlays.subviews.last === notice)
  }

  // MARK: The toast and the link status (7.1)

  /// The toast, centred on the page area, 36 pt above its bottom, and no
  /// wider than it less 20 pt each side.
  @Test func theToastSitsAtThePageAreasBottom() throws {
    controller.showToast("Copied Link")
    settle()
    let toast = try #require(overlays.toastView)
    let cards = root.convert(area.cardGuide.frame, from: area)
    #expect(near(frame(of: toast).midX, cards.midX))
    #expect(near(frame(of: toast).maxY, cards.maxY - 36))
    controller.showToast(String(repeating: "A long toast that runs on ", count: 20))
    settle()
    #expect(frame(of: toast).width <= cards.width - 40 + 1)
    #expect(toast.label.frame.width < toast.label.intrinsicContentSize.width, "The text isn't cut short")
  }

  /// The link status at the bottom-leading corner of the page holding the
  /// link, 8 pt in, at most half its width: the page area, a split's pane,
  /// the Peek. It follows the model's tab with nothing telling it.
  @Test func theLinkStatusFollowsThePageThatHoldsTheLink() throws {
    let capsule = CapsuleLabelView(text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    overlays.statusView = capsule
    settle()
    let cards = root.convert(area.cardGuide.frame, from: area)
    #expect(near(frame(of: capsule).minX, cards.minX + 8))
    #expect(near(frame(of: capsule).maxY, cards.maxY - 8))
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
    capsule.text = String(repeating: "https://a.long.example/", count: 30)
    settle()
    #expect(frame(of: capsule).width <= frame(of: mailCard).width / 2 + 1)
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

  // MARK: The command bar (7.1)

  /// A third of the way down the window, 764 pt wide and centred on it, or
  /// on the focused pane while split, but inside the window; no wider than
  /// the window less 20 pt each side.
  @Test func theCommandBarIsCentredOnTheWindowOrTheFocusedPane() throws {
    controller.showCommandBar(mode: .newTab)
    settle()
    let bar = try #require(overlays.commandBarView)
    #expect(frame(of: bar).width == 764)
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
    let split = try #require(overlays.commandBarView)
    let focused = controller.model.shownSplit?.focusedIndex == 1 ? area.secondCard : area.card
    let pane = frame(of: focused)
    let expected = min(max(pane.midX - 382, 0), root.bounds.width - 764) + 382
    #expect(near(frame(of: split).midX, expected), "\(frame(of: split)) over \(pane)")
    #expect(frame(of: split).maxX <= root.bounds.maxX)
    controller.resize(to: NSSize(width: 500, height: 300))
    settle()
    #expect(frame(of: split).width == 460)
    #expect(frame(of: split).minX >= 0 && frame(of: split).maxX <= 500)
  }

  // MARK: Soundness (7.1, D12)

  /// The root with every overlay, at the window's minimum size and a large
  /// one, in a single page and in a split, with no ambiguity or conflict.
  @Test func theRootLaysOutSoundlyWithEachOverlay() throws {
    let sizes = [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)]
    _ = try openFind()
    controller.showToast("Copied Link")
    controller.model.notice.show(Notice(text: "Press |esc| to exit", identifier: "clair.fullscreenNotice"))
    overlays.statusView = CapsuleLabelView(
      text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    settle()
    expectSoundLayout(of: root, sizes: sizes)
    makeSplit()
    expectSoundLayout(of: root, sizes: sizes)
    controller.showCommandBar(mode: .newTab)
    settle()
    #expect(overlays.commandBarView != nil)
    expectSoundLayout(of: root, sizes: sizes)
    browser.separateSplit(of: mail.tabID)
    settle()
    expectSoundLayout(of: root, sizes: sizes)
  }

  // MARK: Observation (7.4)

  /// The toast shows the model's toast, and leaves with it.
  @Test func theToastFollowsTheModel() {
    controller.model.toast = Toast(message: "Copied Link")
    settle()
    #expect(overlays.toastView?.text == "Copied Link")
    controller.model.toast = Toast(message: "Image copied")
    settle()
    #expect(overlays.toastView?.text == "Image copied")
    controller.model.toast = nil
    settle()
    #expect(overlays.toastView == nil)
  }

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

  /// The notice's popup comes with the model's notice, and goes with it.
  @Test func theNoticeFollowsTheModel() async {
    controller.model.notice.show(Notice(text: "110%", identifier: "clair.zoomNotice"))
    settle()
    #expect(overlays.noticeView.bubble?.notice.text == "110%")
    controller.model.notice.show(Notice(text: "90%", identifier: "clair.zoomNotice"))
    settle()
    #expect(overlays.noticeView.bubble?.notice.text == "90%")
    controller.model.notice.hide()
    #expect(await wait(within: 5) { controller.model.notice.notice == nil }, "The state kept its notice")
    #expect(await wait(within: 5) { overlays.noticeView.bubble == nil }, "The popup stayed")
  }

  /// The command bar's rows follow its model's suggestions and selection.
  @Test func theSuggestionsFollowTheModel() throws {
    controller.showCommandBar(mode: .newTab)
    settle()
    let bar = try #require(overlays.commandBarView)
    #expect(bar.rows.allSatisfy { $0.isHidden })
    browser.autocomplete?.post([
      FakeSuggestion(id: 1, kind: .URL, contents: "example.com", destination: "https://example.com/"),
      FakeSuggestion(id: 2, kind: .search, contents: "example", destination: "https://search.example/?q=example"),
    ])
    settle()
    #expect(bar.rows.filter { !$0.isHidden }.count == 2)
    #expect(bar.rows[0].isAccessibilitySelected())
    let height: CGFloat = 64 + 1 + 4 + 2 * 50 + 8
    #expect(frame(of: bar).height == height)
    bar.model.moveSelection(by: 1)
    settle()
    #expect(bar.rows[1].isAccessibilitySelected() && !bar.rows[0].isAccessibilitySelected())
  }

  /// Find's count follows the model's result.
  @Test func findsCountFollowsTheModel() throws {
    controller.showFind(text: "clair", focus: true)
    settle()
    let find = try #require(overlays.findView)
    controller.findResultDidChange(FindResult(activeMatch: 2, matchCount: 3, finished: true))
    settle()
    #expect(find.result.text == controller.model.find?.resultText)
    #expect(find.result.text.isEmpty == false)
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

  /// Runs the run loop until `condition` holds or `timeout` passes.
  func run(within timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let end = Date.now + timeout
    while !condition() {
      guard Date.now < end else { return false }
      RunLoop.main.run(until: .now + 0.02)
      root.layoutSubtreeIfNeeded()
    }
    return true
  }
}
