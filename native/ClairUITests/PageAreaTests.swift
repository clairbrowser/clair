// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// A pane's card on its own: the page's surface, the header, the infobars and
/// DevTools, by constraints, with the engine's views placed by hand and never
/// constrained.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct PaneCardTests {
  let card = PageCardView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
  let page = NSView()

  /// The constraints anywhere in the card that name `view`, but for those
  /// AppKit makes of its autoresizing mask.
  func constraints(naming view: NSView) -> [NSLayoutConstraint] {
    var found: [NSLayoutConstraint] = []
    var pending: [NSView] = [card]
    while let next = pending.popLast() {
      found += next.constraints.filter {
        NSStringFromClass(type(of: $0)) != "NSAutoresizingMaskLayoutConstraint"
          && ($0.firstItem === view || $0.secondItem === view)
      }
      pending += next.subviews
    }
    return found
  }

  @Test func aPageFillsTheSurfaceAtEverySizeWithoutAConstraint() {
    card.show(page: page)
    #expect(page.translatesAutoresizingMaskIntoConstraints)
    for size in [CGSize(width: 800, height: 600), CGSize(width: 210, height: 120), CGSize(width: 2400, height: 1400)] {
      card.frame = CGRect(origin: .zero, size: size)
      card.layoutSubtreeIfNeeded()
      #expect(page.superview === card.surface)
      #expect(page.frame == card.surface.bounds, "at \(size)")
      #expect(card.surface.frame == card.bounds, "at \(size)")
    }
    #expect(constraints(naming: page).isEmpty)
  }

  /// A page header for the card, of a window's model of its own.
  static func header() -> PageHeaderView {
    PageHeaderView(model: BrowserWindowModel(profileKind: .regular, sidebar: SidebarState()), slot: .pane(0))
  }

  /// With the header shown, the surface starts below it, as tall as its
  /// controls make it, and the card keeps its frame (`page-toolbar`,
  /// "Toolbar placement").
  @Test func theHeaderTakesTheTopOfTheCard() {
    let header = Self.header()
    card.toolbar = header
    card.show(page: page)
    card.showsToolbar = true
    card.layoutSubtreeIfNeeded()
    let height = Metrics.IconButton.toolbarHeight + 2 * Metrics.PageHeader.verticalInset
    #expect(header.frame == CGRect(x: 0, y: 0, width: 800, height: height))
    #expect(card.surface.frame == CGRect(x: 0, y: height, width: 800, height: 600 - height))
    card.isBare = true
    card.layoutSubtreeIfNeeded()
    #expect(header.isHidden && card.surface.frame == card.bounds)
  }

  /// DevTools takes the surface below the infobars, and the page the part it
  /// leaves; neither is constrained.
  @Test func devToolsAndInfobarsShareTheSurface() {
    let devTools = NSView()
    card.show(page: page)
    card.showOverlays(
      of: FakeTab(id: 1, title: "Tab", infobars: [FakeInfobar(id: 1, message: "Bar")]), actions: nil)
    card.show(
      devTools: devTools,
      layout: DevToolsLayout(dockSide: .right, pageBounds: CGRect(x: 0, y: 0, width: 500, height: 560), hidesPage: false))
    card.layoutSubtreeIfNeeded()
    #expect(devTools.frame == CGRect(x: 0, y: 40, width: 800, height: 560))
    #expect(page.frame == CGRect(x: 0, y: 40, width: 500, height: 560))
    #expect(constraints(naming: devTools).isEmpty && constraints(naming: page).isEmpty)
  }

  /// Regression: the card lost its shadow when macOS changed between Light
  /// and Dark Mode, until the next page full screen. AppKit resets the
  /// shadow of a view's own layer to the view's `shadow` then, so the Peek's
  /// card and the hidden sidebar's panel lost theirs too.
  @Test func shadowsOutliveAnAppearanceChange() throws {
    for view in [card, PeekCardView(), RevealedSidebarPanel()] as [NSView] {
      for name in [NSAppearance.Name.aqua, .darkAqua, .aqua] {
        view.appearance = NSAppearance(named: name)
        let layer = try #require(view.layer)
        #expect(layer.shadowOpacity > 0, "\(type(of: view)) in \(name.rawValue)")
      }
    }
    // Page full screen's bare card casts none, whatever the appearance.
    card.isBare = true
    card.appearance = NSAppearance(named: .darkAqua)
    #expect(card.layer?.shadowOpacity == 0)
    card.isBare = false
    #expect(card.layer?.shadowOpacity != 0)
  }

  /// Sound from the narrowest pane a split keeps to a full window, with and
  /// without a header, infobars and DevTools.
  @Test(arguments: [false, true])
  func aPaneLaysOutSoundly(withEverything: Bool) {
    let card = PageCardView()
    card.show(page: NSView())
    if withEverything {
      card.toolbar = Self.header()
      card.showsToolbar = true
      card.showOverlays(
        of: FakeTab(
          id: 1, title: "Tab", isCrashed: true,
          infobars: [FakeInfobar(id: 1, message: "Bar"), FakeInfobar(id: 2, message: "Another bar", ok: "OK")]),
        actions: nil)
      card.newTabPageView = NewTabPageView()
      card.show(
        devTools: NSView(),
        layout: DevToolsLayout(dockSide: .bottom, pageBounds: CGRect(x: 0, y: 0, width: 400, height: 200), hidesPage: false))
    }
    expectSoundLayout(
      of: card, sizes: [NSSize(width: 20, height: 280), NSSize(width: 210, height: 280), NSSize(width: 2000, height: 1400)])
  }
}

/// The page area in a window: the panes' split view, its divider, the
/// half-page slide under a dragged tab, the drop zone, page full screen, and
/// what follows the model.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct PageAreaTests {
  let browser = FakeBrowser()
  let controller: BrowserWindowController
  let mail: FakeTab
  let docs: FakeTab

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.PageArea.\(UUID().uuidString)")!
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = true
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      peekPreference: PeekPreference(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    docs = browser.addTab(title: "Docs", url: "https://docs.example/")
    mail = browser.addTab(title: "Mail", url: "https://mail.example/")
    controller.resize(to: NSSize(width: 1400, height: 900))
    settle()
  }

  var area: PageAreaView { controller.pageArea }
  var panes: PanesViewController { controller.panes }
  var root: NSView { controller.rootViewController.view }

  /// A few turns of the run loop, for the model's effects, each followed by
  /// a layout.
  func settle() {
    for _ in 0..<3 {
      runLoopTurn()
      root.layoutSubtreeIfNeeded()
    }
  }

  /// Runs the run loop until `condition` holds or `timeout` passes, and says
  /// whether it held.
  func run(within timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let end = Date.now + timeout
    while !condition() {
      guard Date.now < end else { return false }
      RunLoop.main.run(until: .now + 0.005)
      root.layoutSubtreeIfNeeded()
    }
    return true
  }

  /// `view`'s frame in the page area.
  func frame(of view: NSView) -> CGRect {
    area.convert(view.bounds, from: view)
  }

  /// The leading page's width over the room beside the gap.
  var shownRatio: CGFloat {
    let width = panes.panesView.bounds.width
    return area.card.frame.width / (width - SplitLogic.gap)
  }

  func makeSplit(ratio: Double? = nil) {
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    if let ratio { browser.setSplitRatio(ratio, of: mail.tabID) }
    settle()
  }

  // MARK: The panes

  @Test func aSplitShowsBothPanesWithTheGapBetweenThem() {
    #expect(panes.items[1].isCollapsed)
    #expect(!panes.panesView.showsGap)
    // One page: the card fills the page area, and no splitter.
    #expect(frame(of: area.card) == area.paneArea)
    #expect(panes.panesView.accessibilityChildren()?.contains { ($0 as? NSAccessibilityElement)?.accessibilityRole() == .splitter } == false)
    makeSplit()
    #expect(!panes.items[1].isCollapsed && panes.panesView.showsGap)
    let leading = frame(of: area.card)
    let trailing = frame(of: area.secondCard)
    #expect(trailing.minX - leading.maxX == SplitLogic.gap)
    #expect(leading.minX == area.paneArea.minX && trailing.maxX == area.paneArea.maxX)
    #expect(abs(leading.width - trailing.width) <= 1)
    // Neither card's shadow is cut off at its pane's edge, into the gap.
    for card in [area.card, area.secondCard] {
      var view: NSView? = card.superview
      while let next = view, next !== area {
        #expect(!next.clipsToBounds && next.layer?.masksToBounds != true, "\(type(of: next)) clips")
        view = next.superview
      }
    }
    let splitter = panes.panesView.accessibilityChildren()?.compactMap { $0 as? NSAccessibilityElement }
      .first { $0.accessibilityRole() == .splitter }
    #expect(splitter?.accessibilityIdentifier() == "clair.splitDivider")
    #expect(splitter?.accessibilityLabel() == "Split view divider")
    // Separated: the trailing pane collapses again, its views kept.
    let second = area.secondCard
    browser.separateSplit(of: docs.tabID)
    settle()
    #expect(panes.items[1].isCollapsed && area.secondCard === second)
    #expect(frame(of: area.card) == area.paneArea)
  }

  /// Only the top of the other pane, down to 28 points below its header,
  /// shows its header's controls, as in Arc, not its whole page
  /// (`split-view`, "Controls of the other pane"); and the band takes no
  /// clicks from the header or the page.
  @Test func eachPanesHoverBandReachesJustBelowItsHeader() {
    makeSplit(ratio: 0.3)
    for (band, card) in zip(area.paneHoverBands, [area.card, area.secondCard]) {
      let band = frame(of: band)
      let card = frame(of: card)
      #expect(band.minY == 0)
      #expect(band.maxY == card.minY + Metrics.PageHeader.height + 28)
      #expect(band.minX == card.minX && band.maxX == card.maxX)
    }
    let point = area.convert(NSPoint(x: 40, y: 10), from: area.secondCard)
    #expect(area.hitTest(area.superview!.convert(point, from: area)).map { $0 is PaneHoverBand } == false)
  }

  /// A drag stops where either page would be narrower than 210 points
  /// (`split-view`, "Resizing the panes").
  @Test func aDragStopsAt210Points() {
    makeSplit()
    panes.dragDivider(to: 45)
    #expect(frame(of: area.card).width == SplitLogic.minimumPageWidth)
    panes.dragDivider(to: panes.panesView.bounds.width - 45)
    #expect(frame(of: area.secondCard).width == SplitLogic.minimumPageWidth)
    #expect(browser.host.tab(mail.tabID).map { $0.splitRatio > 0.5 } == true)
  }

  /// Within 12 points of the centre the panes are equal; past it, not.
  @Test func theDividerSnapsWithin12PointsOfTheCentre() {
    makeSplit(ratio: 0.3)
    let width = panes.panesView.bounds.width
    panes.dragDivider(to: width / 2 + 11)
    #expect(browser.host.tab(mail.tabID)?.splitRatio == 0.5)
    panes.dragDivider(to: width / 2 + 14)
    #expect(browser.host.tab(mail.tabID)?.splitRatio != 0.5)
  }

  /// As the window resizes, the panes keep their ratio as far as each page
  /// keeps 210 points, are equal in a window too small for two such pages, and
  /// take one size for each of the window's, which Chromium draws the page at.
  @Test func thePanesKeepTheirLeastWidthAsTheWindowResizes() throws {
    makeSplit(ratio: 0.3)
    let page = try #require(browser.pageView(for: mail.tabID))
    for (width, leading) in [(900.0, 210.0), (2000, nil), (500, nil), (1400, nil), (860, 210)] as [(CGFloat, CGFloat?)] {
      let sizes = widths(of: page) { controller.resize(to: NSSize(width: width, height: 900)) }
      let room = panes.panesView.bounds.width - SplitLogic.gap
      let expected = leading ?? (room < 2 * SplitLogic.minimumPageWidth ? room / 2 : room * 0.3)
      #expect(abs(frame(of: area.card).width - expected) <= 0.5, "at \(width) pt: \(frame(of: area.card).width)")
      #expect(sizes.count <= 1, "at \(width) pt the page took \(sizes)")
    }
    // Nothing chose a ratio meanwhile.
    #expect(abs((browser.host.tab(mail.tabID)?.splitRatio ?? 0) - 0.3) < 0.001)
  }

  /// A split shown with a stored ratio shows it, the first time as on a
  /// tab switch to it.
  @Test func aSplitOpensWithItsStoredRatio() {
    makeSplit(ratio: 0.7)
    #expect(abs(shownRatio - 0.7) < 0.005)
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    settle()
    #expect(panes.items[1].isCollapsed)
    browser.setActive(mail.tabID)
    settle()
    #expect(!panes.items[1].isCollapsed)
    #expect(abs(shownRatio - 0.7) < 0.005)
    _ = other
  }

  /// A split shown again in a window resized meanwhile shows its ratio,
  /// not the panes' sizes from before.
  @Test func aSplitShownAgainInAResizedWindowKeepsItsRatio() {
    makeSplit()
    let other = browser.addTab(title: "Other", url: "https://other.example/")
    settle()
    #expect(panes.items[1].isCollapsed)
    for width: CGFloat in [720, 1900, 600, 500] {
      controller.resize(to: NSSize(width: width, height: 800))
      browser.setActive(mail.tabID)
      settle()
      #expect(abs(shownRatio - 0.5) < 0.01, "at \(width) pt: \(shownRatio)")
      // The window keeps its size: the split shows in it.
      #expect(root.bounds.width == width, "at \(width) pt: the window is \(root.bounds.width)")
      browser.setActive(other.tabID)
      settle()
    }
  }

  /// No position is set during a layout pass, however the split changes.
  @Test func noPositionIsSetDuringALayoutPass() {
    makeSplit(ratio: 0.3)
    browser.setSplitRatio(0.6, of: mail.tabID)
    settle()
    controller.resize(to: NSSize(width: 900, height: 600))
    browser.swapSplit(of: docs.tabID)
    settle()
    controller.model.isPageFullscreen = true
    settle()
    controller.model.isPageFullscreen = false
    settle()
    #expect(panes.positionsSetDuringLayout == 0)
    #expect(abs(shownRatio - 0.6) < 0.01)
  }

  /// The second press of a double-click slides the divider to the centre and
  /// keeps it there; out of sight, at once.
  @Test func aDoubleClickCentresTheDividerAndStoresIt() throws {
    makeSplit(ratio: 0.3)
    let divider = panes.panesView
    let rect = divider.dividerRect
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: divider.convert(CGPoint(x: rect.midX, y: rect.midY), to: nil),
        modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 2, pressure: 1))
    divider.mouseDown(with: event)
    settle()
    #expect(browser.host.tab(mail.tabID)?.splitRatio == 0.5)
    #expect(abs(shownRatio - 0.5) < 0.005)
  }

  // MARK: Swapping the panes

  /// Each pane slides from where its page was, at the width it had there, the
  /// focused one on top; with Reduce Motion, neither does.
  @Test(arguments: [false, true])
  func swappedPanesSlideToTheirNewPlaces(reducesMotion: Bool) throws {
    makeSplit(ratio: 0.4)
    showWindow()
    panes.reducesMotion = { reducesMotion }
    defer { controller.browserWindow.orderOut(nil) }
    let old = [area.card, area.secondCard].map(frame(of:))
    browser.swapSplit(of: docs.tabID)
    func slides(_ layer: CALayer?) -> [String: CGFloat] {
      let slides = (layer?.animationKeys() ?? []).compactMap { layer?.animation(forKey: $0) as? CABasicAnimation }
      return slides.reduce(into: [:]) { found, slide in
        if let path = slide.keyPath, let from = slide.fromValue as? CGFloat { found[path] = from }
      }
    }
    for (index, card) in [area.card, area.secondCard].enumerated() {
      let moved = slides(card.layer)["transform.translation.x"]
      let width = slides(card.container.layer)["bounds.size.width"]
      let onTop = slides(card.superview?.superview?.layer)["zPosition"]
      if reducesMotion {
        #expect(moved == nil && width == nil && onTop == nil)
      } else {
        #expect(moved == old[1 - index].minX - old[index].minX && width == old[1 - index].width)
        #expect((onTop != nil) == card.showsFocusRing)
      }
    }
  }

  // MARK: The divider's slide, interrupted

  /// Orders the window in, small enough for any screen, with Reduce Motion
  /// off, so the centring animates.
  func showWindow() {
    controller.resize(to: NSSize(width: 900, height: 600))
    panes.reducesMotion = { false }
    controller.browserWindow.showOffScreen()
    settle()
  }

  /// A split that ends while the divider slides stops the slide where it
  /// is, and chooses no ratio.
  @Test func aSplitEndingMidSlideStopsIt() {
    makeSplit(ratio: 0.3)
    showWindow()
    defer { controller.browserWindow.orderOut(nil) }
    panes.centreDivider()
    #expect(panes.ratioAnimator.isRunning)
    browser.separateSplit(of: docs.tabID)
    #expect(run(within: 1) { !panes.ratioAnimator.isRunning })
    #expect(!browser.commands.contains { $0.hasPrefix("setSplitRatio 0.5") })
    #expect(panes.items[1].isCollapsed)
  }

  /// Page full screen during the slide stops it too, and the focused pane's
  /// page fills the window.
  @Test func pageFullScreenMidSlideStopsIt() {
    makeSplit(ratio: 0.3)
    showWindow()
    defer { controller.browserWindow.orderOut(nil) }
    panes.centreDivider()
    #expect(panes.ratioAnimator.isRunning)
    controller.model.isPageFullscreen = true
    #expect(run(within: 1) { !panes.ratioAnimator.isRunning && panes.items[0].isCollapsed })
    #expect(frame(of: area.secondCard) == area.bounds)
  }

  /// A slide left alone ends at the centre, which the engine keeps.
  /// Another split shown before the slide's next frame takes its own
  /// ratio, not the one the slide left.
  @Test func anotherSplitDuringTheSlideShowsItsRatio() throws {
    makeSplit(ratio: 0.4)
    let news = browser.addTab(title: "News", url: "https://news.example/", activate: false)
    let plan = browser.addTab(title: "Plan", url: "https://plan.example/", activate: false)
    browser.split(tab: news.tabID, with: plan.tabID, side: .trailing)
    browser.setSplitRatio(0.6, of: news.tabID)
    browser.setActive(mail.tabID)
    showWindow()
    defer { controller.browserWindow.orderOut(nil) }
    #expect(abs(shownRatio - 0.4) < 0.01)
    panes.centreDivider()
    #expect(panes.ratioAnimator.isRunning)
    browser.setActive(news.tabID)
    #expect(run(within: 1) { !panes.ratioAnimator.isRunning })
    settle()
    #expect(abs(shownRatio - 0.6) < 0.01, "\(shownRatio)")
    #expect(!browser.commands.contains { $0.hasPrefix("setSplitRatio 0.5") })
  }

  /// Page full screen starts, and the slide's last frame comes before the
  /// panes collapse: it stores nothing.
  @Test func theSlidesLastFrameAfterPageFullScreenStoresNothing() {
    makeSplit(ratio: 0.3)
    showWindow()
    defer { controller.browserWindow.orderOut(nil) }
    panes.centreDivider()
    #expect(panes.ratioAnimator.isRunning)
    controller.model.isPageFullscreen = true
    panes.ratioAnimator.finishNow()
    #expect(!browser.commands.contains { $0.hasPrefix("setSplitRatio 0.5") })
    #expect(controller.model.liveSplitRatio != 0.5)
  }

  /// A page that crashed and comes back gets its page-top strip back.
  @Test func theDragStripComesBackWithAPageThatRecovers() async throws {
    let tab = try #require(browser.host.tab(mail.tabID))
    let strip = area.dragStrips[0]
    #expect(!strip.isHidden)
    browser.change(tab.with(isCrashed: true))
    #expect(await wait { area.card.crashedView != nil && strip.isHidden })
    browser.change(tab.with(isCrashed: false))
    #expect(await wait { area.card.crashedView == nil && !strip.isHidden })
  }

  /// `browser-window`, "Dragging the window from the top of the page": the
  /// strips reach 60 points down from each card's top, over its page alone, so
  /// the header takes its height off them, and the second is there only in a
  /// split.
  @Test func theDragStripsReachFromEachCardsTop() {
    func stripFrame(_ index: Int) -> CGRect { frame(of: area.dragStrips[index]) }
    #expect(area.dragStrips[1].isHidden)
    let card = frame(of: area.card)
    #expect(stripFrame(0) == CGRect(x: card.minX, y: card.minY + 32, width: card.width, height: 28))
    controller.model.showsToolbar = false
    settle()
    #expect(stripFrame(0) == CGRect(x: card.minX, y: card.minY, width: card.width, height: 60))
    makeSplit()
    // A split's headers show with the toolbar off too.
    for (index, pane) in [area.card, area.secondCard].enumerated() {
      let card = frame(of: pane)
      #expect(!area.dragStrips[index].isHidden)
      #expect(stripFrame(index) == CGRect(x: card.minX, y: card.minY + 32, width: card.width, height: 28))
    }
  }

  // MARK: Dragging a tab onto the page

  /// The panes' frame in the page area.
  var panesFrame: CGRect { area.convert(panes.view.bounds, from: panes.view) }

  /// The halves of the page area, leading first.
  var halves: [CGRect] { SplitLogic.paneFrames(in: area.paneArea, ratio: 0.5) }

  @Test func aTabOverTheTrailingHalfPutsThePageInTheLeadingHalf() {
    controller.model.pageDrop = .half(.trailing)
    settle()
    #expect(panesFrame.minX == halves[0].minX && abs(panesFrame.width - halves[0].width) <= 0.5)
    #expect(frame(of: area.card) == panesFrame)
    // The zone in the freed half, behind the panes.
    #expect(!area.dropZone.isHidden)
    #expect(abs(frame(of: area.dropZone).maxX - halves[1].maxX) <= 0.5)
    #expect(abs(frame(of: area.dropZone).width - halves[1].width) <= 0.5)
    let order = area.subviews
    #expect(order.firstIndex(of: area.dropZone)! < order.firstIndex(of: panes.view)!)
    // The page stays in its pane.
    #expect(area.card.pageView === browser.pageView(for: mail.tabID))
  }

  @Test func aTabOverTheLeadingHalfPutsThePageInTheTrailingHalfAndMovingAcrossSwapsThem() {
    controller.model.pageDrop = .half(.leading)
    settle()
    #expect(abs(panesFrame.maxX - halves[1].maxX) <= 0.5 && abs(panesFrame.width - halves[1].width) <= 0.5)
    #expect(abs(frame(of: area.dropZone).minX - halves[0].minX) <= 0.5)
    controller.model.pageDrop = .half(.trailing)
    settle()
    #expect(panesFrame.minX == halves[0].minX && abs(panesFrame.width - halves[0].width) <= 0.5)
    #expect(abs(frame(of: area.dropZone).maxX - halves[1].maxX) <= 0.5)
    // Leaving: the whole page area again, and no zone, once the slide ends.
    controller.model.pageDrop = nil
    #expect(run(within: 2) { area.panesAtRest })
    settle()
    #expect(panesFrame == area.paneArea)
    #expect(area.dropZone.isHidden && area.panesAtRest)
  }

  /// A drop that makes a split: both pins on, no slide left, and the two
  /// panes in the page area.
  @Test func aDropThatMakesASplitEndsTheSlide() {
    controller.model.pageDrop = .half(.trailing)
    settle()
    controller.model.pageDrop = nil
    browser.split(tab: mail.tabID, with: docs.tabID, side: .trailing)
    settle()
    #expect(area.panesAtRest)
    #expect(!controller.rootViewController.split.pageArea.isSliding)
    #expect(panesFrame == area.paneArea)
    #expect(frame(of: area.secondCard).maxX == area.paneArea.maxX)
  }

  /// Over a split, the pane under the pointer takes the ring from the focused
  /// one, at an unequal ratio too, behind its Peek too, with no zone and no
  /// slide; a tab already in the split changes nothing.
  @Test(arguments: [0, 1])
  func overASplitThePaneUnderThePointerTakesTheRing(pane: Int) {
    makeSplit(ratio: 0.3)
    let other = browser.addTab(title: "Other", url: "https://other.example/", activate: false)
    settle()
    let card = pane == 0 ? area.card : area.secondCard
    let drop = area.pageDrop
    let point = drop.convert(CGPoint(x: card.bounds.midX, y: card.bounds.midY), from: card)
    let zone = drop.zone?(.tab(other.tabID), point)
    #expect(zone == .pane(pane))
    #expect(drop.zone?(.tab(docs.tabID), point) == nil)
    controller.model.pageDrop = .pane(pane)
    settle()
    #expect(card.showsFocusRing && !(pane == 0 ? area.secondCard : area.card).showsFocusRing)
    #expect(area.dropZone.isHidden)
    #expect(area.panesAtRest && panesFrame == area.paneArea)
    // Over the gap, the nearer pane.
    let gap = drop.convert(
      CGPoint(x: panes.panesView.dividerRect.midX + (pane == 0 ? -2 : 2), y: 100), from: panes.panesView)
    #expect(drop.zone?(.tab(other.tabID), gap) == .pane(pane))
    browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    #expect(card.showsFocusRing && card.container.layer?.borderColor?.alpha == 1)
    controller.model.pageDrop = nil
    settle()
    #expect(area.secondCard.showsFocusRing && area.secondCard.container.layer?.borderColor?.alpha == 0)
  }

  /// In a window that shows, the slide animates; a drag leaving mid-slide
  /// goes back to the whole page area, and page full screen mid-slide ends
  /// it at once.
  @Test func aSlideInterruptedEndsWhereTheStateSays() {
    controller.resize(to: NSSize(width: 900, height: 600))
    controller.rootViewController.split.pageArea.reducesMotion = { false }
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let pageArea = controller.rootViewController.split.pageArea
    // Each slide that something interrupts is so long that it's under way,
    // however slow the machine.
    let (duration, deadline) = (SplitLogic.slideDuration, WindowMotion.deadline)
    defer { (SplitLogic.slideDuration, WindowMotion.deadline) = (duration, deadline) }
    (SplitLogic.slideDuration, WindowMotion.deadline) = (20, 60)
    controller.model.pageDrop = .half(.trailing)
    #expect(run(within: 1) { pageArea.isSliding })
    (SplitLogic.slideDuration, WindowMotion.deadline) = (duration, deadline)
    controller.model.pageDrop = nil
    #expect(run(within: 2) { !pageArea.isSliding && area.panesAtRest && panesFrame == area.paneArea })
    (SplitLogic.slideDuration, WindowMotion.deadline) = (20, 60)
    controller.model.pageDrop = .half(.leading)
    #expect(run(within: 1) { pageArea.isSliding })
    controller.model.isPageFullscreen = true
    #expect(run(within: 2) { !pageArea.isSliding && area.panesAtRest })
    #expect(area.dropZone.isHidden)
    settle()
    #expect(frame(of: area.card) == area.bounds, "\(frame(of: area.card)) in \(area.bounds), panes \(panesFrame)")
  }

  // MARK: Page full screen

  /// The page's holder, the surface, is the window's content in page full
  /// screen, from either pane, with no header, margin or corner.
  @Test(arguments: [0, 1])
  func inPageFullScreenTheHolderIsTheWindow(focused: Int) {
    makeSplit()
    browser.setActive(focused == 0 ? mail.tabID : docs.tabID)
    controller.model.isPageFullscreen = true
    settle()
    let card = focused == 0 ? area.card : area.secondCard
    #expect(root.convert(card.surface.bounds, from: card.surface) == root.bounds)
    #expect(card.isBare && card.container.layer?.cornerRadius == 0)
    #expect(card.pageView === browser.pageView(for: focused == 0 ? mail.tabID : docs.tabID))
    #expect((focused == 0 ? area.secondCard : area.card).isHiddenOrHasHiddenAncestor)
    #expect(area.loadingIndicator.isHidden && area.topInset.isHidden)
    // Out of page full screen in a narrower window, both panes come back in
    // it, at their ratio.
    controller.resize(to: NSSize(width: 800, height: 700))
    controller.model.isPageFullscreen = false
    settle()
    #expect(root.bounds.width == 800)
    #expect(abs(shownRatio - 0.5) < 0.01)
    #expect(!area.card.isHiddenOrHasHiddenAncestor && !area.secondCard.isHiddenOrHasHiddenAncestor)
    #expect(frame(of: area.card).minY == Metrics.Window.shownInset)
  }

  // MARK: Soundness

  @Test func thePageAreaLaysOutSoundlyInEachState() {
    let sizes = [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)]
    // The widest sidebar, which leaves the page least in the smallest window.
    controller.model.sidebar.width = SidebarState.widthRange.upperBound
    browser.change(docs.with(indicators: .shared))
    expectSoundLayout(of: root, sizes: sizes)
    makeSplit(ratio: 0.2)
    expectSoundLayout(of: root, sizes: sizes)
    browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    expectSoundLayout(of: root, sizes: sizes)
    controller.closePeek()
    browser.separateSplit(of: docs.tabID)
    controller.model.pageDrop = .half(.leading)
    settle()
    // Widest first: the page slid to a half then keeps to it as the window
    // narrows, with nothing left from the wider window.
    expectSoundLayout(of: root, sizes: sizes.reversed())
    controller.model.pageDrop = nil
    controller.model.isPageFullscreen = true
    settle()
    expectSoundLayout(of: root, sizes: sizes)
  }

  // MARK: Observation

  /// Each follows the model a turn after it changes, with nothing telling
  /// the views.
  @Test func theShownSplitAndTheFocusedPanesRingFollowTheModel() {
    makeSplit()
    #expect(area.secondCard.showsFocusRing && !area.card.showsFocusRing)
    #expect(area.secondCard.container.accessibilityIdentifier() == "clair.pane.1")
    browser.setActive(mail.tabID)
    settle()
    #expect(area.card.showsFocusRing && !area.secondCard.showsFocusRing)
    #expect(area.card.container.layer?.borderWidth == 2 && area.secondCard.container.layer?.borderWidth == 0)
    // The glow goes with the ring, in Dark Mode alone, under both panes.
    for name in [NSAppearance.Name.aqua, .darkAqua] {
      controller.browserWindow.appearance = NSAppearance(named: name)
      settle()
      #expect(area.card.glow.isHidden == (name == .aqua) && area.secondCard.glow.isHidden)
    }
    #expect(area.card.superview?.superview?.layer?.zPosition == -1)
    browser.separateSplit(of: mail.tabID)
    settle()
    #expect(!area.card.showsFocusRing)
    #expect(area.card.container.accessibilityIdentifier() == "clair.card")
  }

  /// Bug: the focused pane's ring stayed at full strength around the pane
  /// washed out behind its Peek, as the wash can't cover a border.
  @Test func theFocusedPanesRingFadesOutBehindItsPeek() throws {
    makeSplit()
    let ring = try #require(area.secondCard.container.layer)
    #expect(ring.borderWidth == 2 && ring.borderColor?.alpha == 1)
    browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    #expect(area.secondCard.isPeeking && ring.borderColor?.alpha == 0)
    controller.closePeek()
    settle()
    #expect(ring.borderWidth == 2 && ring.borderColor?.alpha == 1)
  }

  /// browser-window, "Border around a shared tab": the card showing the
  /// shared tab has the border, a split's pane or a Peek's card included,
  /// with nothing telling it, and page full screen has none.
  @Test func theSharedTabsCardHasTheBorder() throws {
    func current(_ tab: FakeTab) throws -> FakeTab {
      try #require(browser.tabs.first { $0.tabID == tab.tabID } as? FakeTab)
    }
    func shows(_ border: SharedTabBorderView?) -> Bool { border.map { !$0.isHidden } ?? false }
    browser.setActive(mail.tabID)
    browser.change(try current(docs).with(indicators: .shared))
    settle()
    #expect(!shows(area.card.sharedBorder), "The shared tab isn't the one shown")
    browser.setActive(docs.tabID)
    settle()
    let border = try #require(area.card.sharedBorder)
    #expect(shows(border) && frame(of: border) == frame(of: area.card))
    #expect(border.hitTest(NSPoint(x: border.bounds.midX, y: 1)) == nil)
    controller.model.isPageFullscreen = true
    settle()
    #expect(!shows(border))
    controller.model.isPageFullscreen = false
    makeSplit()
    #expect(!shows(area.card.sharedBorder) && shows(area.secondCard.sharedBorder))
    browser.separateSplit(of: docs.tabID)
    browser.change(try current(docs).with(indicators: []))
    settle()
    #expect(!shows(area.card.sharedBorder) && !shows(area.secondCard.sharedBorder))
  }

  @Test func aSharedPeeksCardHasTheBorder() throws {
    browser.setActive(mail.tabID)
    browser.openPeek(of: mail.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    let peek = try #require(browser.tabs.first { $0.title == "Peek" } as? FakeTab)
    browser.change(peek.with(indicators: .shared))
    settle()
    let border = try #require(area.card.peek.sharedBorder)
    #expect(!border.isHidden && frame(of: border) == frame(of: area.card.peek.card))
    #expect(area.card.sharedBorder == nil)
    controller.model.isPageFullscreen = true
    settle()
    #expect(border.isHidden)
  }

  @Test func thePeeksButtonsFollowTheSplit() {
    browser.openPeek(of: mail.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    #expect(area.card.peekControls?.split.isHidden == false)
    controller.closePeek()
    makeSplit()
    browser.openPeek(of: docs.tabID, title: "Peek", url: "https://peek.example/")
    settle()
    let peeking = area.card.isPeeking ? area.card : area.secondCard
    #expect(peeking.isPeeking)
    #expect(peeking.peekControls?.split.isHidden == true)
    #expect(peeking.peek.card.isHidden == false)
    #expect(frame(of: peeking.peek) == area.paneArea)
    // The Peek covers the divider: no splitter, and no press on it.
    #expect(panes.panesView.isCovered)
    #expect(panes.panesView.accessibilityChildren()?.contains { ($0 as? NSAccessibilityElement)?.accessibilityRole() == .splitter } == false)
    let rect = panes.panesView.dividerRect
    #expect(panes.panesView.hitTest(panes.panesView.convert(CGPoint(x: rect.midX, y: 1), to: panes.panesView.superview)) !== panes.panesView)
    controller.closePeek()
    settle()
    #expect(!panes.panesView.isCovered)
  }

  /// Waits for `condition`, for up to about 2 s: the window applies some of
  /// the model's changes in a task.
  func wait(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
      root.layoutSubtreeIfNeeded()
    }
    return condition()
  }

  @Test func theInfobarsFollowTheTab() async throws {
    #expect(area.card.infobarView == nil)
    let tab = try #require(browser.host.tab(mail.tabID))
    browser.change(tab.with(infobars: [FakeInfobar(id: 1, message: "Bar")]))
    #expect(await wait { area.card.infobarView != nil })
    #expect(area.card.infobarView?.superview === area.card.surface)
    #expect(area.card.surface.pageGuide.frame.minY == 40)
    browser.change(tab.with(infobars: []))
    #expect(await wait { area.card.infobarView == nil })
  }

  @Test func theLoadingIndicatorFollowsTheActiveTab() {
    #expect(area.loadingIndicator.model.loadStart == nil)
    browser.change(mail.with(isLoading: true))
    #expect(run(within: 1) { area.loadingIndicator.model.loadStart != nil })
    // Another tab, not loading: its state at once.
    browser.setActive(docs.tabID)
    #expect(run(within: 1) { area.loadingIndicator.model.loadStart == nil })
    // The indicator stays over the focused pane.
    makeSplit()
    #expect(abs(frame(of: area.loadingIndicator).midX - frame(of: area.secondCard).midX) <= 0.5)
  }
}

extension PageAreaView {
  /// Where the cards go, as the last layout placed it.
  var paneArea: CGRect { cardGuide.frame }
}
