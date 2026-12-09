// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The window and the sidebar's pane (adopt-idiomatic-appkit-window D2, D3):
/// the window controller around the engine's window, the content view
/// controller, the split view's sidebar item, its width, its collapse, the
/// revealed sidebar and the window controls.
@MainActor
@Suite(.serialized)
struct SidebarPaneTests {
  private let defaults: UserDefaults
  private var preferences: SidebarPreferences { SidebarPreferences(defaults: defaults) }

  init() {
    defaults = UserDefaults(suiteName: "SidebarPaneTests")!
    defaults.removePersistentDomain(forName: "SidebarPaneTests")
  }

  /// A window whose sidebar opens `width` points wide, and hidden with
  /// `hidden`, at 1200 × 800.
  private func makeWindow(
    width: CGFloat = SidebarState.defaultWidth, hidden: Bool = false, prepare: (FakeBrowser) -> Void = { _ in }
  ) -> (FakeBrowser, BrowserWindowController) {
    preferences.remember(SidebarState(width: width, isHidden: hidden))
    let browser = FakeBrowser()
    browser.addTab(title: "Tab", url: "https://example.com/", activate: true)
    prepare(browser)
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = false
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: preferences, peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    controller.resize(to: NSSize(width: 1200, height: 800))
    settle(controller)
    return (browser, controller)
  }

  /// A turn of the run loop, for the model's effects, then a layout.
  private func settle(_ controller: BrowserWindowController) {
    for _ in 0..<3 {
      RunLoop.main.run(until: .now + 0.02)
      controller.rootViewController.view.layoutSubtreeIfNeeded()
    }
  }

  /// A view's frame from the window's top-leading corner.
  private func frame(of view: NSView, in controller: BrowserWindowController) -> CGRect {
    controller.rootViewController.view.convert(view.bounds, from: view)
  }

  private func sidebarItemWidth(_ controller: BrowserWindowController) -> CGFloat {
    controller.rootViewController.split.sidebarHost.view.frame.width
  }

  private func pageAreaFrame(_ controller: BrowserWindowController) -> CGRect {
    frame(of: controller.pageArea, in: controller)
  }

  // MARK: The window controller (D2)

  @Test func theWindowKeepsItsDelegateItsFrameAndItsMinimum() {
    final class Delegate: NSObject, NSWindowDelegate {}
    let delegate = Delegate()
    let browser = FakeBrowser()
    browser.window.delegate = delegate
    // As the engine makes it.
    browser.window.styleMask.insert(.fullSizeContentView)
    let frame = NSRect(x: 120, y: 140, width: 1000, height: 700)
    browser.window.setFrame(frame, display: false)
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: preferences,
      toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = controller
    #expect(browser.window.delegate === delegate)
    #expect(browser.window.windowController === controller)
    #expect(controller.window === browser.window)
    #expect(browser.window.contentViewController === controller.rootViewController)
    #expect(browser.window.frame == frame)
    #expect(browser.window.minSize == NSSize(width: 500, height: 300))
  }

  /// The engine finds the page's container through the controller, to centre
  /// tab-modal dialogs on it.
  @Test func thePageContainerIsTheCardsActiveContainer() {
    let (_, controller) = makeWindow()
    #expect(controller.pageContainerView === controller.pageArea.card.activeContainer)
  }

  // MARK: The layout's soundness (D12)

  @Test(arguments: [228, 500] as [CGFloat])
  func theWindowLaysOutSoundlyFromItsSmallestSize(width: CGFloat) {
    let (_, controller) = makeWindow(width: width)
    expectSoundLayout(
      of: controller.rootViewController.view, sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
  }

  @Test func theWindowLaysOutSoundlyWithTheSidebarHiddenAndRevealed() {
    let (_, controller) = makeWindow(hidden: true)
    expectSoundLayout(of: controller.rootViewController.view, sizes: [NSSize(width: 500, height: 300)])
    let (_, revealed) = makeWindow(hidden: true)
    revealed.model.sidebar.isRevealed = true
    settle(revealed)
    #expect(revealed.sidebar.view.superview === revealed.rootViewController.revealedPanel)
    expectSoundLayout(
      of: revealed.rootViewController.view, sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
  }

  // MARK: The sidebar's width (D3)

  @Test func theSidebarKeepsItsWidthAsTheWindowResizes() {
    let (_, controller) = makeWindow()
    for width: CGFloat in [1200, 800, 1600, 600] {
      controller.resize(to: NSSize(width: width, height: 800))
      #expect(sidebarItemWidth(controller) == SidebarState.defaultWidth, "at \(width) pt")
      #expect(pageAreaFrame(controller).minX == SidebarState.defaultWidth, "at \(width) pt")
      #expect(pageAreaFrame(controller).maxX == width, "at \(width) pt")
    }
  }

  @Test func aDragStopsAtTheSidebarsLimitsAndThePagesMinimum() {
    let (_, controller) = makeWindow()
    let split = controller.rootViewController.split
    split.dragDivider(to: 100)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 164)
    #expect(controller.model.sidebar.width == 164)
    split.dragDivider(to: 700)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500)
    #expect(controller.model.sidebar.width == 500)
    #expect(preferences.initialState.width == 500)
    // A small window leaves the page its minimum.
    controller.resize(to: NSSize(width: 600, height: 400))
    split.dragDivider(to: 300)
    split.dragDivider(to: 500)
    settle(controller)
    let widest = 600 - PageAreaView.minimumWidth
    #expect(sidebarItemWidth(controller) == widest)
    #expect(controller.model.sidebar.width == widest)
    #expect(pageAreaFrame(controller).width == PageAreaView.minimumWidth)
  }

  /// A drag outwards in a window too narrow for the chosen width leaves the
  /// divider where the page's minimum holds it: that's no choice, and the
  /// chosen width stays, as `browser-window` says ("The sidebar gives way in
  /// a narrow window"). A drag inwards there is one.
  @Test func anOutwardDragAgainstThePagesMinimumKeepsTheChosenWidth() {
    let (_, controller) = makeWindow(width: 400)
    let split = controller.rootViewController.split
    controller.resize(to: NSSize(width: 500, height: 300))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 280)
    split.dragDivider(to: 350)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 280)
    #expect(controller.model.sidebar.width == 400)
    #expect(preferences.initialState.width == 400)
    controller.resize(to: NSSize(width: 1200, height: 800))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 400)
    // Inwards, in the narrow window, is chosen.
    controller.resize(to: NSSize(width: 500, height: 300))
    split.dragDivider(to: 250)
    settle(controller)
    #expect(controller.model.sidebar.width == 250)
    #expect(preferences.initialState.width == 250)
  }

  /// VoiceOver's splitter moves the divider through `setPosition`, outside a
  /// drag: each step is chosen, and stored, within the same limits.
  @Test func theSplittersStepsAreChosenWidths() {
    let (_, controller) = makeWindow()
    let split = controller.rootViewController.split
    split.splitView.setPosition(260, ofDividerAt: 0)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 260)
    #expect(controller.model.sidebar.width == 260)
    #expect(preferences.initialState.width == 260)
    split.splitView.setPosition(900, ofDividerAt: 0)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500)
    #expect(preferences.initialState.width == 500)
  }

  /// `browser-window`, "The sidebar gives way in a narrow window".
  @Test func theWidestSidebarGivesWayInTheSmallestWindowAndComesBack() {
    let (_, controller) = makeWindow(width: 500)
    #expect(sidebarItemWidth(controller) == 500)
    controller.resize(to: NSSize(width: 500, height: 300))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500 - PageAreaView.minimumWidth)
    #expect(pageAreaFrame(controller).width == PageAreaView.minimumWidth)
    #expect(sidebarItemWidth(controller) >= SidebarState.widthRange.lowerBound)
    // The page's card keeps its margins: one page's minimum inside them.
    let card = frame(of: controller.pageArea.card, in: controller)
    #expect(card.width == SplitLogic.minimumPageWidth)
    #expect(card.minY == Metrics.Window.shownInset && card.maxY == 300 - Metrics.Window.shownInset)
    // The width the window forced isn't the chosen one, nor stored.
    #expect(controller.model.sidebar.width == 500)
    #expect(preferences.initialState.width == 500)
    controller.resize(to: NSSize(width: 1400, height: 800))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500)
    #expect(pageAreaFrame(controller).width == 900)
  }

  @Test func aNewWindowOpensWithTheLastChosenWidth() {
    let (_, first) = makeWindow()
    first.rootViewController.split.dragDivider(to: 312)
    #expect(preferences.initialState.width == 312)
    // A window made narrow later doesn't change it.
    first.resize(to: NSSize(width: 500, height: 300))
    settle(first)
    #expect(preferences.initialState.width == 312)
    let browser = FakeBrowser()
    browser.addTab(title: "Tab", url: "https://example.com/", activate: true)
    let second = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: preferences,
      toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = second
    second.resize(to: NSSize(width: 1200, height: 800))
    settle(second)
    #expect(second.model.sidebar.width == 312)
    #expect(sidebarItemWidth(second) == 312)
  }

  /// A narrow sidebar keeps its width with more Spaces than its footer has
  /// room for: the footer's row gives way, not the sidebar.
  @Test func nineSpacesDontWidenANarrowSidebar() {
    let (_, controller) = makeWindow(width: 180) { browser in
      _ = browser.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    }
    #expect(sidebarItemWidth(controller) == 180)
    controller.rootViewController.split.dragDivider(to: 100)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 164)
  }

  /// The item follows the chosen width in the model, with nothing telling
  /// it.
  @Test func theItemFollowsTheChosenWidth() {
    let (_, controller) = makeWindow()
    controller.model.sidebar.width = 300
    settle(controller)
    #expect(sidebarItemWidth(controller) == 300)
  }

  @Test func theDividerTakesNoRoomAndCollapsesNothing() {
    let (_, controller) = makeWindow()
    let split = controller.rootViewController.split
    #expect(split.splitView.dividerThickness == 0)
    let grip = split.splitView(
      split.splitView, effectiveRect: .zero, forDrawnRect: CGRect(x: 228, y: 0, width: 0, height: 800),
      ofDividerAt: 0)
    #expect(grip == CGRect(x: 225, y: 0, width: 6, height: 800))
    #expect(!split.splitView(split.splitView, canCollapseSubview: split.sidebarHost.view))
    #expect(
      !split.splitView(split.splitView, shouldCollapseSubview: split.sidebarHost.view, forDoubleClickOnDividerAt: 0))
  }

  // MARK: Hiding and showing (D3, D9)

  @Test func theItemCollapsesATurnAfterTheModelAndNeverInALayoutPass() {
    let (_, controller) = makeWindow()
    let split = controller.rootViewController.split
    var changesInLayout: [Bool] = []
    split.onCollapseChange = { [weak split] _ in changesInLayout.append(split?.browserSplitView.isInLayout ?? true) }
    controller.toggleSidebar()
    #expect(controller.model.sidebar.isHidden)
    #expect(!split.isSidebarCollapsed, "The item collapsed in the same turn as the model")
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    #expect(!split.isSidebarCollapsed, "A layout pass collapsed the item")
    settle(controller)
    #expect(split.isSidebarCollapsed)
    controller.toggleSidebar()
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    #expect(split.isSidebarCollapsed)
    settle(controller)
    #expect(!split.isSidebarCollapsed)
    #expect(changesInLayout == [false, false])
    #expect(split.collapsesDuringLayout == 0)
    #expect(preferences.initialState.isHidden == false)
  }

  /// `sidebar`, "Hiding the sidebar": the card keeps a margin of 10 points
  /// on every edge, and touches the sidebar while it shows.
  @Test func theCardKeepsItsMarginsAsTheSidebarHidesAndShows() {
    let (_, controller) = makeWindow()
    let inset = Metrics.Window.shownInset
    let shown = frame(of: controller.pageArea.card, in: controller)
    #expect(shown == CGRect(x: 228, y: inset, width: 1200 - 228 - inset, height: 800 - 2 * inset))
    controller.toggleSidebar()
    settle(controller)
    let hidden = frame(of: controller.pageArea.card, in: controller)
    #expect(hidden == CGRect(x: inset, y: inset, width: 1200 - 2 * inset, height: 800 - 2 * inset))
    #expect(controller.sidebar.view.isHiddenOrHasHiddenAncestor)
    #expect(preferences.initialState.isHidden)
    controller.toggleSidebar()
    settle(controller)
    #expect(frame(of: controller.pageArea.card, in: controller) == shown)
    #expect(frame(of: controller.sidebar.view, in: controller) == CGRect(x: 0, y: 0, width: 228, height: 800))
  }

  /// Page full screen collapses the item at once, and the page fills the
  /// window; leaving it shows the sidebar again.
  @Test func pageFullScreenCollapsesTheSidebarAndHidesTheWindowControls() throws {
    let (browser, controller) = makeWindow()
    let window = try #require(browser.window as? FakeWindow)
    controller.model.isPageFullscreen = true
    settle(controller)
    #expect(controller.rootViewController.split.isSidebarCollapsed)
    #expect(frame(of: controller.pageArea.card, in: controller) == CGRect(x: 0, y: 0, width: 1200, height: 800))
    #expect(window.windowControlsHidden)
    controller.model.isPageFullscreen = false
    settle(controller)
    #expect(!controller.rootViewController.split.isSidebarCollapsed)
    #expect(!window.windowControlsHidden)
    #expect(frame(of: controller.pageArea.card, in: controller).minX == 228)
  }

  // MARK: The revealed sidebar (D3)

  @Test func revealingAndDockingKeepTheSplitViewsArrangedSubviews() {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    let arranged = root.split.splitView.arrangedSubviews
    #expect(arranged.count == 2)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    #expect(root.split.splitView.arrangedSubviews == arranged)
    #expect(controller.sidebar.parent === root)
    #expect(!root.revealedPanel.isHidden)
    // 5 pt in from the window's edges, as wide as the docked sidebar.
    let inset = Metrics.Window.revealedInset
    #expect(frame(of: root.revealedPanel, in: controller) == CGRect(x: inset, y: inset, width: 228, height: 800 - 2 * inset))
    #expect(frame(of: controller.sidebar.view, in: controller) == frame(of: root.revealedPanel, in: controller))
    // The page keeps its size under it.
    #expect(frame(of: controller.pageArea.card, in: controller).minX == Metrics.Window.hiddenInset)
    // Docking: the item expands under the panel, then takes the sidebar.
    controller.toggleSidebar()
    RunLoop.main.run(until: .now + 0.02)
    #expect(root.split.splitView.arrangedSubviews == arranged)
    settle(controller)
    #expect(root.split.splitView.arrangedSubviews == arranged)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
    #expect(root.revealedPanel.isHidden)
    #expect(frame(of: controller.sidebar.view, in: controller) == CGRect(x: 0, y: 0, width: 228, height: 800))
  }

  @Test func theRevealedSidebarSlidesAwayAndGoesBackToItsItem() {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    controller.model.sidebar.isRevealed = true
    settle(controller)
    controller.model.sidebar.isRevealed = false
    settle(controller)
    #expect(root.revealedPanel.isHidden)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
    #expect(controller.sidebar.view.isHiddenOrHasHiddenAncestor)
  }

  /// The revealed panel is never wider than leaves the page its minimum.
  @Test func theWidestRevealedSidebarFitsTheSmallestWindow() {
    let (_, controller) = makeWindow(width: 500, hidden: true)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    controller.resize(to: NSSize(width: 500, height: 300))
    let panel = frame(of: controller.rootViewController.revealedPanel, in: controller)
    #expect(panel.maxX <= 500 - PageAreaView.minimumWidth)
    #expect(panel.width >= SidebarState.widthRange.lowerBound)
  }

  // MARK: A state that changes again while the last one animates

  /// Runs the run loop for `seconds`, with the window's animations.
  private func run(_ seconds: TimeInterval) {
    RunLoop.main.run(until: .now + seconds)
  }

  /// A window on screen, where the sidebar's motions animate.
  private func makeShownWindow(hidden: Bool = false) -> (FakeBrowser, BrowserWindowController) {
    let (browser, controller) = makeWindow(hidden: hidden)
    browser.window.orderFront(nil)
    settle(controller)
    return (browser, controller)
  }

  /// A page entering full screen while the revealed sidebar slides away
  /// hides it at once, rather than leaving it over the page.
  @Test func pageFullScreenDuringAConcealHidesThePanelAtOnce() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    controller.model.sidebar.isRevealed = true
    run(0.4)
    #expect(!root.revealedPanel.isHidden)
    controller.model.sidebar.isRevealed = false
    run(0.04)
    #expect(!root.revealedPanel.isHidden, "The panel slid away at once")
    controller.model.isPageFullscreen = true
    run(0.03)
    #expect(root.revealedPanel.isHidden)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
  }

  /// A page entering full screen while the sidebar collapses, or expands,
  /// gives the page the window at once.
  @Test(arguments: [false, true])
  func pageFullScreenDuringACollapseEndsIt(hidden: Bool) {
    let (browser, controller) = makeShownWindow(hidden: hidden)
    defer { browser.window.orderOut(nil) }
    controller.toggleSidebar()
    run(0.06)
    // In flight: the item has its new state, and the page hasn't followed
    // (here AppKit moves it at the end, 0.25 s in; on screen, each frame).
    #expect(controller.rootViewController.split.isSidebarCollapsed == !hidden)
    #expect(pageAreaFrame(controller).minX == (hidden ? 0 : 228), "The motion ended already")
    controller.model.isPageFullscreen = true
    run(0.03)
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    #expect(pageAreaFrame(controller) == CGRect(x: 0, y: 0, width: 1200, height: 800))
    #expect(controller.rootViewController.split.isSidebarCollapsed)
    // Leaving full screen puts the sidebar where the model says, at once.
    controller.model.isPageFullscreen = false
    run(0.03)
    controller.rootViewController.view.layoutSubtreeIfNeeded()
    #expect(pageAreaFrame(controller).minX == (hidden ? 228 : 0))
  }

  /// Revealing the sidebar again while it slides away turns it around where
  /// it is, rather than starting over from outside the window.
  @Test func aRevealDuringAConcealTurnsAround() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    controller.model.sidebar.isRevealed = true
    run(0.4)
    controller.model.sidebar.isRevealed = false
    run(0.015)
    let away = frame(of: root.revealedPanel, in: controller).minX
    #expect(away < Metrics.Window.revealedInset && away > -200, "The panel isn't sliding: \(away)")
    controller.model.sidebar.isRevealed = true
    run(0.002)
    #expect(frame(of: root.revealedPanel, in: controller).minX >= away - 1)
    run(0.4)
    #expect(frame(of: root.revealedPanel, in: controller).minX == Metrics.Window.revealedInset)
    #expect(controller.sidebar.parent === root)
  }

  /// Showing the sidebar while it slides away docks it where it's revealed
  /// (`sidebar`, "Showing a revealed sidebar"), rather than letting it slide
  /// out and then appear in the item.
  @Test func dockingDuringAConcealDocksWhereItsRevealed() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    controller.model.sidebar.isRevealed = true
    run(0.4)
    controller.model.sidebar.isRevealed = false
    run(0.015)
    let away = frame(of: root.revealedPanel, in: controller).minX
    #expect(away < Metrics.Window.revealedInset, "The panel isn't sliding: \(away)")
    controller.toggleSidebar()
    run(0.1)
    #expect(frame(of: root.revealedPanel, in: controller).minX >= away - 1, "The panel kept sliding away")
    // The item's motion ends, here at its deadline: the split view's end
    // comes with what's drawn, and AppKit doesn't move a split view's items
    // in a test's window, so their frames aren't checked here.
    run(0.8)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
    #expect(root.revealedPanel.isHidden)
    #expect(!root.split.isSidebarMoving)
  }

  // MARK: The window controls (`browser-window`)

  @Test func theWindowControlsFollowTheSidebar() throws {
    let (browser, controller) = makeWindow()
    let window = try #require(browser.window as? FakeWindow)
    #expect(window.windowControlsOrigin == WindowControlsPlacement.offset)
    #expect(!window.windowControlsHidden)
    controller.toggleSidebar()
    settle(controller)
    #expect(window.windowControlsHidden)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    #expect(!window.windowControlsHidden)
    let inset = Metrics.Window.revealedInset
    #expect(
      window.windowControlsOrigin
        == CGPoint(x: inset + WindowControlsPlacement.offset.x, y: inset + WindowControlsPlacement.offset.y))
    controller.toggleSidebar()
    settle(controller)
    #expect(window.windowControlsOrigin == WindowControlsPlacement.offset)
    #expect(!window.windowControlsHidden)
  }
}
