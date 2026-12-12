// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The tab list's rules for Peeks (add-peek design D4).
@MainActor
struct PeekTabListTests {
  /// Three tabs, the second with a Peek right after it, as Chromium orders
  /// them.
  let tabs: [any ClairTab] = [
    FakeTab(id: 1, title: "One"),
    FakeTab(id: 2, title: "Two", peekID: 4),
    FakeTab(id: 4, title: "Peek", peekParentID: 2),
    FakeTab(id: 3, title: "Three"),
  ]

  @Test func aPeekIsNeverARow() {
    #expect(TabListLogic.rows(tabs).map(\.tabID) == [1, 2, 3])
  }

  @Test func theParentsRowIsHighlightedWhileItsPeekIsActive() {
    #expect(TabListLogic.highlightedRow(activeTabID: 4, in: tabs) == 2)
    #expect(TabListLogic.highlightedRow(activeTabID: 2, in: tabs) == 2)
    #expect(TabListLogic.highlightedRow(activeTabID: 3, in: tabs) == 3)
  }

  @Test func aClickOnTheRowTargetsThePeek() {
    #expect(TabListLogic.tabToActivate(forRow: 2, in: tabs) == 4)
    #expect(TabListLogic.tabToActivate(forRow: 1, in: tabs) == 1)
  }

  @Test func theRowShowsItsPeeksFavicon() {
    #expect(TabListLogic.peek(ofRow: 2, in: tabs)?.title == "Peek")
    #expect(TabListLogic.peek(ofRow: 1, in: tabs) == nil)
  }

  @Test func theCardShowsThePeekOverItsParent() {
    let shown = TabListLogic.ShownPeek(parentID: 2, peekID: 4)
    #expect(TabListLogic.shownPeek(activeTabID: 4, in: tabs) == shown)
    // The parent, made active some other way, shows with its Peek.
    #expect(TabListLogic.shownPeek(activeTabID: 2, in: tabs) == shown)
    #expect(TabListLogic.shownPeek(activeTabID: 1, in: tabs) == nil)
    // A closing Peek has left its parent's peekID: the parent shows alone.
    let closing: [any ClairTab] = [FakeTab(id: 2), FakeTab(id: 4, peekParentID: 2)]
    #expect(TabListLogic.shownPeek(activeTabID: 2, in: closing) == nil)
    // A Peek whose parent has gone shows on its own.
    let orphan: [any ClairTab] = [FakeTab(id: 4, peekParentID: 9)]
    #expect(TabListLogic.shownPeek(activeTabID: 4, in: orphan) == nil)
  }

  @Test func draggingARowCountsPeeksInTheTabStripIndex() {
    // Rows [1, 2(+4), 3]: the third row above the first lands at index 0.
    #expect(TabListLogic.stripIndex(movingRow: 2, toRow: 0, in: tabs) == 0)
    // The first row below the second lands after 2 and its Peek.
    #expect(TabListLogic.stripIndex(movingRow: 0, toRow: 1, in: tabs) == 2)
    // The tab with the Peek to the end: after 1 and 3.
    #expect(TabListLogic.stripIndex(movingRow: 1, toRow: 2, in: tabs) == 2)
    #expect(TabListLogic.stripIndex(movingRow: 5, toRow: 0, in: tabs) == nil)
  }
}

/// The Peek's geometry (add-peek design D4).
struct PeekLayoutTests {
  let card = CGRect(x: 0, y: 0, width: 1723, height: 1030)

  @Test func thePeekMatchesArcsAtArcsCard() {
    let peek = PeekLayout.peekFrame(in: card)
    #expect(peek.size == CGSize(width: 1386, height: 1026))
    #expect(peek.minY == 2)
    #expect(abs(peek.midX - card.midX) <= 0.5)
  }

  @Test func thePeekKeepsItsProportionsAsTheCardResizes() {
    let peek = PeekLayout.peekFrame(in: CGRect(x: 0, y: 0, width: 1000, height: 600))
    #expect(peek.width == 804)
    #expect(peek.height == 596)
    #expect(peek.minX == 98)
  }

  @Test func theParentShrinksNinePointsPerSide() {
    #expect(PeekLayout.parentFrame(in: card) == CGRect(x: 9, y: 9, width: 1705, height: 1012))
    let transform = PeekLayout.parentTransform(size: card.size, anchor: .zero)
    let corner = CGPoint(x: 0, y: 0).applying(CATransform3DGetAffineTransform(transform))
    let far = CGPoint(x: card.width, y: card.height).applying(CATransform3DGetAffineTransform(transform))
    #expect(abs(corner.x - 9) < 0.001 && abs(corner.y - 9) < 0.001)
    #expect(abs(far.x - (card.width - 9)) < 0.001 && abs(far.y - (card.height - 9)) < 0.001)
  }

  @Test func theParentTransformAllowsForTheAnchor() {
    // About the centre, the same page lands in the same place.
    let transform = PeekLayout.parentTransform(size: card.size, anchor: CGPoint(x: 0.5, y: 0.5))
    let centre = CGPoint(x: card.midX, y: card.midY)
    let corner = CGPoint(x: 0, y: 0)
    let affine = CATransform3DGetAffineTransform(transform)
    // Applied about the anchor: p' = c + M(p - c).
    func apply(_ point: CGPoint) -> CGPoint {
      let moved = CGPoint(x: point.x - centre.x, y: point.y - centre.y).applying(affine)
      return CGPoint(x: moved.x + centre.x, y: moved.y + centre.y)
    }
    #expect(abs(apply(corner).x - 9) < 0.001 && abs(apply(corner).y - 9) < 0.001)
  }

  /// Confirm grows over the Peek once the room beside the buttons is less
  /// than its 110 points: in a card about 1258 points wide or less.
  @Test func confirmGrowsOverThePeekInANarrowCard() {
    #expect(!PeekLayout.confirmGrowsTowardPeek(inWidth: 1723))
    #expect(!PeekLayout.confirmGrowsTowardPeek(inWidth: 1260))
    #expect(PeekLayout.confirmGrowsTowardPeek(inWidth: 1255))
    #expect(PeekLayout.confirmGrowsTowardPeek(inWidth: 262))
    // A pill wider than Arc's room, as a longer language makes it, needs
    // more room beside the buttons; a narrower one still takes Arc's.
    #expect(PeekLayout.confirmGrowsTowardPeek(inWidth: 1723, confirm: 200))
    #expect(!PeekLayout.confirmGrowsTowardPeek(inWidth: 1723, confirm: 150))
    #expect(PeekLayout.confirmGrowsTowardPeek(inWidth: 1255, confirm: 60))
  }

  @Test func theButtonsSitBesideTheTopTrailingCorner() {
    let peek = PeekLayout.peekFrame(in: card)
    let buttons = PeekLayout.buttonFrames(beside: peek)
    #expect(buttons.count == 2)
    #expect(buttons[0] == CGRect(x: peek.maxX + 13, y: peek.minY + 7.5, width: 34.5, height: 33.5))
    #expect(buttons[1].minY - buttons[0].minY == 43.5)
  }

  @Test func theGrowTransformShrinksTowardThePoint() {
    let point = CGPoint(x: 100, y: 200)
    let position = CGPoint(x: 168, y: 2)
    let transform = CATransform3DGetAffineTransform(
      PeekLayout.growTransform(from: point, position: position, scale: 0))
    // Every point of the layer collapses onto `point`, about its position.
    for corner in [CGPoint(x: 168, y: 2), CGPoint(x: 1554, y: 1028)] {
      let moved = CGPoint(x: corner.x - position.x, y: corner.y - position.y).applying(transform)
      #expect(abs(moved.x + position.x - point.x) < 0.001)
      #expect(abs(moved.y + position.y - point.y) < 0.001)
    }
  }
}

/// A window with a Peek, through the calls Chromium makes (add-peek design D4).
@MainActor
struct PeekWindowTests {
  let browser = FakeBrowser()
  let controller: BrowserWindowController

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.Peek.\(UUID().uuidString)")!
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults))
    browser.clairWindow = controller
  }

  /// Three tabs, the middle one active, with a Peek opened from it.
  private func openPeek() -> (parent: FakeTab, peek: FakeTab) {
    browser.addTab(title: "Three", url: "https://three.example/")
    let parent = browser.addTab(title: "Two", url: "https://two.example/")
    browser.addTab(title: "One", url: "https://one.example/", activate: false)
    let peek = browser.openPeek(of: parent.tabID, title: "Peek", url: "https://peek.example/")!
    return (parent, peek)
  }

  @Test func aPeekShowsOverItsParent() {
    let (parent, peek) = openPeek()
    #expect(controller.model.activeTabID == peek.tabID)
    #expect(TabListLogic.rows(controller.model.tabs).map(\.title) == ["One", "Two", "Three"])
    #expect(TabListLogic.highlightedRow(activeTabID: controller.model.activeTabID, in: controller.model.tabs)
      == parent.tabID)
    let card = controller.pageArea.card
    #expect(card.isPeeking)
    #expect(card.pageView === browser.pageView(for: peek.tabID))
    #expect(card.parentPageView === browser.pageView(for: parent.tabID))
    #expect(controller.pageContainerView === card.peek.surface)
    // Its card casts its shadow.
    controller.resize(to: NSSize(width: 1200, height: 800))
    #expect(card.peek.card.layer?.shadowOpacity == PeekLayout.shadowOpacity)
    #expect(card.peek.card.layer?.shadowPath != nil)
    // The URL field shows the Peek's page.
    #expect(URLDisplay.text(for: controller.model.activeTab) == "peek.example")
  }

  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<100 where !condition() {
      await Task.yield()
    }
  }

  /// The Peek is centred on the card, Arc's share of its width, 2 points
  /// from its top and bottom, and the buttons sit 13 points after its
  /// trailing edge, 7.5 points below its top and 43.5 apart, in a window with
  /// room for Confirm beside them and in one without, where the column grows
  /// toward the Peek and keeps its place (migrate-window-to-appkit D15).
  @Test func theButtonsSitBesideThePeeksCornerOnEitherSide() async throws {
    _ = openPeek()
    let root = controller.pageArea
    let card = root.card
    let controls = try #require(card.peekControls)
    for (width, towardPeek) in [(1920.0, false), (900.0, true)] {
      controller.resize(to: NSSize(width: width, height: 1000))
      await settle { controls.growsTowardPeek == towardPeek }
      controls.layoutSubtreeIfNeeded()
      #expect(controls.growsTowardPeek == towardPeek)
      let peek = card.peek
      // Over the card, which the Peek's view covers outside a split.
      #expect(root.convert(peek.bounds, from: peek) == root.convert(card.bounds, from: card))
      // Auto Layout puts each edge on the backing's pixels: half a point
      // on a 2x display, a whole point on a 1x one.
      let pixel = 1 / max(1, controller.browserWindow.backingScaleFactor)
      let frame = peek.card.frame
      #expect(abs(frame.midX - peek.bounds.midX) <= pixel, "at \(width) pt")
      #expect(abs(frame.width - peek.bounds.width * PeekLayout.widthFraction) <= 2 * pixel, "at \(width) pt")
      #expect(abs(frame.minY - PeekLayout.verticalInset) <= pixel)
      #expect(abs(frame.maxY - (peek.bounds.maxY - PeekLayout.verticalInset)) <= pixel)
      let buttons = [controls.close, controls.expand, controls.split].map { $0.convert($0.bounds, to: peek) }
      for (index, button) in buttons.enumerated() {
        #expect(abs(button.minX - (frame.maxX + PeekLayout.buttonGap)) <= pixel, "at \(width) pt")
        let top = frame.minY + PeekLayout.buttonTop + CGFloat(index) * PeekLayout.buttonPitch
        #expect(abs(button.minY - top) <= pixel, "at \(width) pt")
        #expect(nearly(button.width, PeekLayout.buttonSize.width, in: controls))
        #expect(nearly(button.height, PeekLayout.buttonSize.height, in: controls))
      }
      #expect(controls.superview === peek && peek.subviews.last === controls)
    }
  }

  /// At the window's smallest size the Peek narrows, so its buttons stay
  /// beside it and in the window (`browser-window`, "Window contents follow
  /// the window's size").
  @Test func theButtonsStayInTheSmallestWindow() async throws {
    _ = openPeek()
    let root = controller.rootViewController.view
    let controls = try #require(controller.pageArea.card.peekControls)
    controller.resize(to: NSSize(width: 500, height: 300))
    await settle { controls.growsTowardPeek }
    root.layoutSubtreeIfNeeded()
    let peek = controller.pageArea.card.peek
    let card = root.convert(peek.card.bounds, from: peek.card)
    for button in [controls.close, controls.expand] {
      let frame = root.convert(button.bounds, from: button)
      #expect(frame.maxX <= root.bounds.maxX, "\(button.accessibilityIdentifier()) ends at \(frame.maxX)")
      #expect(frame.minX >= card.maxX + PeekLayout.buttonGap - 0.5)
    }
    #expect(card.width < peek.bounds.width * PeekLayout.widthFraction)
    expectSoundLayout(of: root, sizes: [NSSize(width: 500, height: 300)])
  }

  /// A press between or beside the buttons goes to the parent page's click
  /// catcher, which closes the Peek, and one on the Peek to its page, as
  /// migrate-window-to-appkit D15 measured; in a split the Peek covers the
  /// other pane, and a press beside it goes to that pane.
  @Test func pressesBesideThePeekGoWhereTheyDid() async throws {
    let (parent, _) = openPeek()
    controller.resize(to: NSSize(width: 1600, height: 900))
    let root = controller.rootViewController.view
    let frame = try #require(root.superview)
    let card = controller.pageArea.card
    let controls = try #require(card.peekControls)
    func hit(_ point: CGPoint, in view: NSView) -> NSView? {
      root.hitTest(frame.convert(point, from: view))
    }
    let close = controls.close
    #expect(hit(CGPoint(x: close.bounds.midX, y: close.bounds.midY), in: close) === close)
    // Between Close and Expand, and beside the column: the parent's catcher.
    let between = CGPoint(x: close.bounds.midX, y: close.bounds.maxY + 4)
    #expect(hit(between, in: close) === card.peekClickCatcher)
    #expect(hit(CGPoint(x: close.bounds.maxX + 20, y: close.bounds.midY), in: close) === card.peekClickCatcher)
    // On the Peek: its page.
    let peekPage = card.pageView
    let peek = card.peek.card
    #expect(hit(CGPoint(x: peek.bounds.midX, y: peek.bounds.midY), in: peek) === peekPage)
    // In a split, the Peek of the leading pane over the trailing one.
    controller.closePeek()
    let other = browser.addTab(title: "Other", url: "https://other.example/", activate: false)
    browser.split(tab: parent.tabID, with: other.tabID, side: .trailing)
    controller.activate(tab: parent.tabID)
    browser.openPeek(of: parent.tabID, title: "Peek", url: "https://peek.example/")
    await settle { controller.pageArea.secondCard.frame.width > 0 && controller.pageArea.card.isPeeking }
    root.layoutSubtreeIfNeeded()
    let pane = controller.pageArea.secondCard
    let paneFrame = root.convert(pane.bounds, from: pane)
    let peekFrame = root.convert(peek.bounds, from: peek)
    #expect(peekFrame.maxX > paneFrame.minX, "The leading pane's Peek doesn't reach over the trailing pane")
    #expect(hit(CGPoint(x: peek.bounds.maxX - 10, y: peek.bounds.midY), in: peek) === card.pageView)
    // Below the Peek, over the trailing pane: the leading pane's catcher,
    // which covers its own card only, isn't there; the trailing pane is.
    let below = root.hitTest(frame.convert(CGPoint(x: paneFrame.midX, y: paneFrame.maxY - 1), from: root))
    #expect(below?.isDescendant(of: pane) == true)
  }

  @Test func closeShowsConfirmWhileThePageKeptEscAndGrowsTowardThePeekWithoutRoom() async throws {
    _ = openPeek()
    let root = controller.pageArea
    let controls = try #require(root.card.peekControls)
    let close = controls.close
    controller.model.peekConfirm.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    #expect(close.accessibilityLabel() == "Close Peek")
    #expect(close.help == "Close" && close.shortcut == ["⌘", "W"] && close.showsTooltip)
    for (width, towardPeek) in [(1920.0, false), (900.0, true)] {
      controller.resize(to: NSSize(width: width, height: 1000))
      await settle { controls.growsTowardPeek == towardPeek }
      let disc = close.frame
      browser.keepEscape(for: 5)
      await settle { close.isConfirming }
      #expect(close.accessibilityLabel() == "Confirm close Peek")
      #expect(!close.showsTooltip)
      // The pill grows from the × without moving the column: from its
      // leading edge beside the Peek, from its trailing edge over it.
      #expect(nearly(close.frame.width, close.confirmWidth, in: close) && close.confirmWidth > PeekLayout.buttonSize.width)
      #expect(close.frame.height == disc.height && close.frame.minY == disc.minY)
      #expect(towardPeek ? close.frame.maxX == disc.maxX : close.frame.minX == disc.minX, "at \(width) pt")
      #expect(controls.expand.frame.minX == disc.minX)
      controller.model.peekConfirm.hide()
      await settle { !close.isConfirming }
      #expect(close.accessibilityLabel() == "Close Peek")
      #expect(close.showsTooltip)
      #expect(close.frame == disc)
    }
  }

  /// A hidden view leaves the accessibility tree (migrate-window-to-appkit
  /// D10), as the runtime suite needs `clair.peekSplit` to.
  @Test func openInSplitViewIsGoneInASplit() async throws {
    let docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    let mail = browser.addTab(title: "Mail", url: "https://mail.example/")
    let single = try #require(controller.pageArea.card.peekControls)
    browser.openPeek(of: mail.tabID, title: "Peek", url: "https://peek.example/")
    await settle { single.window != nil }
    #expect(!single.split.isHidden)
    controller.closePeek()
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/")
    let root = controller.pageArea
    let peeking = try #require([root.card, root.secondCard].first { $0.isPeeking })
    let controls = try #require(peeking.peekControls)
    #expect(controls === single)
    await settle { controls.split.isHidden }
    #expect(controls.split.isHidden)
    root.layoutSubtreeIfNeeded()
    // The column closes up: as tall as Close and Expand.
    #expect(nearly(controls.frame.height, PeekLayout.buttonPitch + PeekLayout.buttonSize.height, in: controls))
    expectSoundLayout(
      of: controller.rootViewController, sizes: [NSSize(width: 500, height: 300), NSSize(width: 1600, height: 1000)])
  }

  @Test func theParentPageStaysPutWhenAPeekOpensAndCloses() {
    // Moving a page's view blanks it for a frame, so the parent's stays where
    // it is, in the page holder, and only shrinks.
    browser.addTab(title: "Two", url: "https://two.example/")
    let parent = browser.tabs[0]
    let page = browser.pageView(for: parent.tabID)
    let holder = page?.superview
    #expect(holder != nil)
    browser.openPeek(of: parent.tabID, url: "https://peek.example/")
    #expect(page?.superview === holder)
    controller.closePeek()
    #expect(page?.superview === holder)
  }

  @Test func confirmGrowsOverThePeekOnlyWithoutRoomBesideIt() {
    _ = openPeek()
    controller.resize(to: NSSize(width: 1920, height: 1050))
    #expect(!controller.model.peekConfirm.growsTowardPeek)
    controller.resize(to: NSSize(width: 900, height: 700))
    #expect(controller.model.peekConfirm.growsTowardPeek)
  }

  @Test func selectingTheParentsRowShowsThePeekAgain() {
    let (parent, peek) = openPeek()
    let other = browser.tabs[0].tabID
    controller.activate(tab: other)
    #expect(!controller.pageArea.card.isPeeking)
    controller.activate(tab: parent.tabID)
    #expect(browser.commands.last == "activate \(peek.tabID)")
    #expect(controller.pageArea.card.isPeeking)
  }

  @Test func thePeekClosesAsSoonAsItsParentIsActive() {
    // The engine drops the closing Peek from its parent's peekID, activates
    // the parent, then closes the Peek once its page has unloaded; the card
    // doesn't wait.
    let (parent, peek) = openPeek()
    browser.beginClosingPeek(of: parent.tabID)
    browser.setActive(parent.tabID)
    #expect(controller.model.tabs.contains { $0.tabID == peek.tabID })
    #expect(!controller.pageArea.card.isPeeking)
  }

  @Test func theParentComingBackAnyOtherWayShowsItsPeek() {
    // As when the tab next to it closes: the card shows the pair at once,
    // before the engine activates the Peek, so it doesn't close and reopen.
    let (parent, peek) = openPeek()
    let card = controller.pageArea.card
    let other = browser.tabs[0].tabID
    browser.setActive(other)
    #expect(!card.isPeeking)
    browser.setActive(parent.tabID)
    #expect(card.isPeeking)
    #expect(card.pageView === browser.pageView(for: peek.tabID))
    #expect(card.parentPageView === browser.pageView(for: parent.tabID))
  }

  @Test func closeTabsBelowAParentKeepsItsPeek() {
    let (parent, peek) = openPeek()
    #expect(TabListLogic.tabsBelow(parent.tabID, in: controller.model.tabs) == [browser.tabs.last!.tabID])
    controller.closeTabs(below: parent.tabID)
    #expect(controller.model.tabs.contains { $0.tabID == peek.tabID })
    #expect(controller.model.tabs.last?.tabID == peek.tabID)
  }

  @Test func draggingAParentTakesItsPeekAlong() {
    let (parent, peek) = openPeek()
    // Rows [One, Two(+Peek), Three]: Two to the top.
    let index = TabListLogic.stripIndex(movingRow: 1, toRow: 0, in: controller.model.tabs)!
    controller.move(tab: parent.tabID, to: index)
    #expect(controller.model.tabs.prefix(2).map(\.tabID) == [parent.tabID, peek.tabID])
    #expect(TabListLogic.rows(controller.model.tabs).map(\.title) == ["Two", "One", "Three"])
  }

  @Test func closeAndExpandNameTheParent() {
    let (parent, peek) = openPeek()
    controller.closePeek()
    #expect(browser.commands.last == "closePeek \(parent.tabID)")
    #expect(!controller.pageArea.card.isPeeking)
    #expect(controller.model.activeTabID == parent.tabID)
    #expect(!controller.model.tabs.contains { $0.tabID == peek.tabID })
    #expect(controller.pageContainerView === controller.pageArea.card.activeContainer)
    #expect(controller.pageContainerView !== controller.pageArea.card.peek.surface)
  }

  @Test func expandingGivesThePeekARowBelowItsParent() {
    let (parent, peek) = openPeek()
    controller.expandPeek()
    #expect(browser.commands.last == "expandPeek \(parent.tabID)")
    let rows = TabListLogic.rows(controller.model.tabs)
    let parentRow = rows.firstIndex { $0.tabID == parent.tabID }!
    #expect(rows[parentRow + 1].tabID == peek.tabID)
    #expect(controller.model.activeTabID == peek.tabID)
    let card = controller.pageArea.card
    #expect(!card.isPeeking)
    #expect(card.pageView === browser.pageView(for: peek.tabID))
  }

  @Test func copyLinkOnTheRowUsesTheParentsPage() {
    let (parent, _) = openPeek()
    NSPasteboard.general.clearContents()
    controller.copyLink(of: parent.tabID)
    #expect(NSPasteboard.general.string(forType: .string) == "https://two.example/")
  }

  @Test func confirmShowsWhileThePageKeptEsc() async {
    _ = openPeek()
    var waited: [TimeInterval] = []
    let (elapsed, done) = AsyncStream.makeStream(of: Void.self)
    controller.model.peekConfirm.wait = { duration in
      waited.append(duration)
      for await _ in elapsed { return }
    }
    browser.keepEscape(for: 1)
    #expect(controller.model.peekConfirm.isShowing)
    // Confirm stays until its time is up, then goes.
    await Task.yield()
    #expect(controller.model.peekConfirm.isShowing)
    done.yield()
    for _ in 0..<100 where controller.model.peekConfirm.isShowing {
      await Task.yield()
    }
    #expect(waited == [1])
    #expect(!controller.model.peekConfirm.isShowing)
  }

  @Test func switchingAwayHidesConfirm() {
    _ = openPeek()
    browser.keepEscape(for: 5)
    controller.activate(tab: browser.tabs[0].tabID)
    #expect(!controller.model.peekConfirm.isShowing)
  }
}

/// Peek's buttons on their own (migrate-window-to-appkit D15).
@MainActor
struct PeekControlsViewTests {
  final class Log: PeekActions {
    var calls: [String] = []
    func closePeek() { calls.append("close") }
    func expandPeek() { calls.append("expand") }
    func openPeekInSplit() { calls.append("split") }
  }

  let log = Log()
  let confirm = PeekConfirmState()
  let controls: PeekControlsView
  let window: NSWindow

  init() {
    controls = PeekControlsView(confirm: confirm, model: nil, actions: log)
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let content = FlippedView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
    window.contentView = content
    // As the card places it beside a Peek with room for Confirm.
    controls.frame = CGRect(x: 20, y: 20, width: 128, height: 120.5)
    content.addSubview(controls)
    controls.layoutSubtreeIfNeeded()
  }

  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<100 where !condition() {
      await Task.yield()
    }
  }

  /// A click at `point` in the controls, as the window would deliver it:
  /// the button tracks the press until the release, which waits in the
  /// queue.
  private func click(_ button: PeekButtonView, at point: CGPoint) throws {
    let location = controls.convert(point, to: nil)
    func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    NSApp.postEvent(try mouse(.leftMouseUp), atStart: false)
    button.mouseDown(with: try mouse(.leftMouseDown))
  }

  /// Each button's place in the controls.
  private func frame(of button: NSView) -> CGRect { button.convert(button.bounds, to: controls) }

  /// Whether a laid-out frame is `expected` within a backing pixel at each
  /// edge: Auto Layout rounds a half point on a 1x display.
  private func sameFrame(_ frame: CGRect, _ expected: CGRect) -> Bool {
    [(frame.minX, expected.minX), (frame.minY, expected.minY), (frame.maxX, expected.maxX), (frame.maxY, expected.maxY)]
      .allSatisfy { nearly($0.0, $0.1, in: controls) }
  }

  /// A stack of discs one pitch apart, at the column's leading edge, as tall
  /// as its buttons (adopt-idiomatic-appkit-window D6).
  @Test func theButtonsAreAColumnOfDiscs() {
    let size = PeekLayout.buttonSize
    #expect(sameFrame(frame(of: controls.close), CGRect(origin: .zero, size: size)))
    #expect(sameFrame(frame(of: controls.expand), CGRect(x: 0, y: 43.5, width: size.width, height: size.height)))
    #expect(sameFrame(frame(of: controls.split), CGRect(x: 0, y: 87, width: size.width, height: size.height)))
    #expect(nearly(controls.fittingSize.height, 120.5, in: controls))
    #expect(controls.accessibilityChildren()?.count == 3)
  }

  /// Sound as narrow as a disc and as wide as the room beside a Peek. A
  /// split's two buttons are checked in the window
  /// (`openInSplitViewIsGoneInASplit`).
  @Test func theColumnHasASoundLayout() {
    let column = PeekControlsView(confirm: PeekConfirmState(), model: nil, actions: nil)
    expectSoundLayout(of: column, sizes: [NSSize(width: 34.5, height: 120.5), NSSize(width: 400, height: 120.5)])
  }

  @Test func eachButtonHasItsIdentifierLabelAndTooltip() {
    let close = controls.close, expand = controls.expand, split = controls.split
    #expect(close.accessibilityIdentifier() == "clair.peekClose")
    #expect(close.accessibilityLabel() == "Close Peek")
    #expect(close.help == "Close" && close.shortcut == ["⌘", "W"])
    #expect(expand.accessibilityIdentifier() == "clair.peekExpand")
    #expect(expand.accessibilityLabel() == "Expand Peek into a tab")
    #expect(expand.help == "Expand" && expand.shortcut == ["⌘", "O"])
    #expect(split.accessibilityIdentifier() == "clair.peekSplit")
    #expect(split.accessibilityLabel() == "Open Peek in Split View")
    #expect(split.help == "Open in Split View" && split.shortcut.isEmpty)
    for button in [close, expand, split] as [PeekButtonView] {
      #expect(button.accessibilityRole() == .button)
      #expect(button.showsTooltip)
    }
  }

  @Test func eachButtonDoesItsAction() throws {
    // Off the screen's edge, in front, so the buttons track their presses.
    window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    for button in [controls.close, controls.expand, controls.split] as [PeekButtonView] {
      let frame = frame(of: button)
      try click(button, at: CGPoint(x: frame.midX, y: frame.midY))
    }
    #expect(log.calls == ["close", "expand", "split"])
    for button in [controls.close, controls.expand, controls.split] as [PeekButtonView] {
      #expect(button.accessibilityPerformPress())
    }
    #expect(log.calls == ["close", "expand", "split", "close", "expand", "split"])
  }

  /// Only the discs take clicks: one between or beside them, or in a disc's
  /// corner, goes to what's under the column (migrate-window-to-appkit D15).
  @Test func onlyTheDiscsTakeClicks() {
    func hit(_ x: CGFloat, _ y: CGFloat) -> NSView? {
      controls.hitTest(controls.convert(CGPoint(x: x, y: y), to: controls.superview))
    }
    #expect(hit(17, 17) === controls.close)
    #expect(hit(17, 60) === controls.expand)
    #expect(hit(17, 104) === controls.split)
    #expect(hit(17, 38) == nil)
    #expect(hit(1, 1) == nil)
    #expect(hit(80, 17) == nil)
  }

  /// Confirm has no tooltip, and while the pointer is on it no control under
  /// it shows one either, such as a split's pane header's button.
  @Test func noTooltipShowsOverConfirm() async throws {
    let center = TooltipCenter.shared
    // A control under Close, such as a split's pane header's button.
    let pane = NSView()
    window.contentView?.addSubview(pane)
    defer { center.pointer(isOver: false, pane, tooltip: nil) }
    confirm.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    confirm.show(for: 5)
    await settle { controls.close.isConfirming }
    center.pointer(isOver: true, pane, tooltip: Tooltip(text: "Pane"), delay: .milliseconds(1))
    for _ in 0..<200 where center.current == nil {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(center.current?.text == "Pane")
    let close = controls.close
    close.hover.mouseEntered(with: try #require(NSEvent.enterExitEvent(
      with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
      context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)))
    #expect(close.hover.isHovered)
    #expect(center.current == nil)
    // The pane keeps the pointer, and its tooltip stays away.
    center.pointer(isOver: true, pane, tooltip: Tooltip(text: "Pane"), delay: .milliseconds(1))
    try await Task.sleep(for: .milliseconds(50))
    #expect(center.current == nil)
    // Off the pill, over the pane still, the pane's tooltip comes back.
    close.hover.mouseExited(with: try #require(NSEvent.enterExitEvent(
      with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
      context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)))
    for _ in 0..<200 where center.current == nil {
      try await Task.sleep(for: .milliseconds(5))
    }
    #expect(center.current?.text == "Pane")
    #expect(center.owner?.text == "Pane")
  }

  @Test func confirmIsAPillThatTakesClicksAcrossIt() async throws {
    confirm.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    confirm.show(for: 5)
    await settle { controls.close.isConfirming }
    let close = controls.close
    #expect(sameFrame(frame(of: close), CGRect(x: 0, y: 0, width: close.confirmWidth, height: PeekLayout.buttonSize.height)))
    // The × (16.5 pt) and "Confirm" (51 pt on a 2× screen), 5 pt apart, 12
    // pt from each end.
    let text = try #require(close.face.confirmLabel).intrinsicContentSize.width
    let glyph = try #require(
      NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold))
    ).alignmentRect.width
    #expect(close.confirmWidth == 2 * 12 + glyph + 5 + text)
    if window.backingScaleFactor == 2 {
      #expect(close.confirmWidth == 96.5)
    }
    #expect(controls.hitTest(controls.convert(CGPoint(x: 80, y: 17), to: controls.superview)) === close)
    #expect(close.accessibilityLabel() == "Confirm close Peek")
    #expect(!close.showsTooltip)
    try click(close, at: CGPoint(x: 80, y: 17))
    #expect(log.calls == ["close"])
    // "Confirm" after the ×, in the middle of the pill's height.
    let label = try #require(close.face.confirmLabel)
    #expect(nearly(label.alignmentRect(forFrame: label.frame).minX, 12 + glyph + 5, in: controls))
    #expect(abs(label.frame.midY - close.face.bounds.midY) <= 0.5)
    confirm.growsTowardPeek = true
    await settle { controls.growsTowardPeek }
    #expect(nearly(frame(of: close).maxX, controls.bounds.maxX, in: controls))
    #expect(nearly(frame(of: close).width, close.confirmWidth, in: controls))
    #expect(nearly(frame(of: controls.expand).maxX, controls.bounds.maxX, in: controls))
    confirm.hide()
    await settle { !close.isConfirming }
    #expect(sameFrame(frame(of: close), CGRect(x: controls.bounds.maxX - 34.5, y: 0, width: 34.5, height: 33.5)))
    #expect(close.showsTooltip)
  }
}
