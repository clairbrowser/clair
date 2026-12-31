// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The window and the sidebar's pane: the window controller around the
/// engine's window, the content view controller, the split view's sidebar
/// item, its width, its collapse, the revealed sidebar and the window
/// controls.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct SidebarPaneTests {
  private let defaults: UserDefaults
  private var preferences: SidebarPreferences { SidebarPreferences(defaults: defaults) }

  /// A defaults domain of the test's own, so no other test's preferences
  /// reach it.
  init() {
    let suite = "ClairUITests.SidebarPane.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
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

  /// Turns of the run loop, for the model's effects, each followed by a
  /// layout, at least three and until a turn leaves nothing to lay out.
  private func settle(_ controller: BrowserWindowController) {
    let root = controller.rootViewController.view
    for turn in 0..<50 {
      runLoopTurn()
      let settled = turn >= 2 && !isMarked(root)
      root.layoutSubtreeIfNeeded()
      if settled { return }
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

  // MARK: The window controller

  @Test func theWindowKeepsItsDelegateItsFrameAndItsMinimum() {
    final class Delegate: NSObject, NSWindowDelegate {
      var sizes: [NSSize] = []
      func windowDidResize(_ notification: Notification) {
        if let window = notification.object as? NSWindow { sizes.append(window.frame.size) }
      }
    }
    let delegate = Delegate()
    let browser = FakeBrowser()
    browser.window.delegate = delegate
    // As the engine makes it.
    browser.window.styleMask.insert(.fullSizeContentView)
    let frame = NSRect(x: 120, y: 140, width: 1000, height: 700)
    browser.window.setFrame(frame, display: false)
    delegate.sizes = []
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: preferences,
      toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = controller
    // The engine records each size the window takes, but not one that fills
    // the screen: a window that shrank to its content and back opened later
    // windows, as New Incognito Window's, at 500 x 300.
    #expect(delegate.sizes.allSatisfy { $0 == frame.size }, "The window resized as it was set up: \(delegate.sizes)")
    #expect(browser.window.delegate === delegate)
    #expect(browser.window.windowController === controller)
    #expect(controller.window === browser.window)
    #expect(browser.window.contentViewController === controller.rootViewController)
    #expect(browser.window.frame == frame)
    #expect(browser.window.minSize == NSSize(width: 500, height: 300))
  }

  // MARK: The layout's soundness

  @Test(arguments: [500] as [CGFloat])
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

  // MARK: The sidebar's width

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
    // The smallest window leaves the card its margins.
    controller.resize(to: NSSize(width: 500, height: 300))
    split.dragDivider(to: 300)
    split.dragDivider(to: 500)
    settle(controller)
    let widest = 500 - PageAreaView.minimumWidth
    #expect(sidebarItemWidth(controller) == widest)
    #expect(controller.model.sidebar.width == widest)
    #expect(pageAreaFrame(controller).width == PageAreaView.minimumWidth)
  }

  /// A double-click on the divider chooses the default width again, for
  /// this window and the next, and the next drag starts from there.
  @Test func aDoubleClickOnTheDividerResetsTheWidth() throws {
    let (_, controller) = makeWindow(width: 400)
    let split = controller.rootViewController.split
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: NSPoint(x: 400, y: 400), modifierFlags: [], timestamp: 0,
        windowNumber: controller.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 2,
        pressure: 1))
    split.browserSplitView.mouseDown(with: event)
    settle(controller)
    #expect(controller.model.sidebar.width == SidebarState.defaultWidth)
    #expect(sidebarItemWidth(controller) == SidebarState.defaultWidth)
    #expect(preferences.initialState.width == SidebarState.defaultWidth)
    split.dragDivider(to: 300)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 300)
  }

  /// A drag outwards in a window too narrow for the chosen width leaves the
  /// divider where the page area's minimum holds it: that's no choice, and
  /// the chosen width stays, as `browser-window` says ("The sidebar keeps its
  /// width in a narrow window"). A drag inwards there is one.
  @Test func anOutwardDragAgainstThePagesMinimumKeepsTheChosenWidth() {
    let (_, controller) = makeWindow(width: 500)
    let split = controller.rootViewController.split
    controller.resize(to: NSSize(width: 500, height: 300))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 480)
    split.dragDivider(to: 495)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 480)
    #expect(controller.model.sidebar.width == 500)
    #expect(preferences.initialState.width == 500)
    // A fraction of a point either side of the held width leaves the
    // divider there too.
    for position: CGFloat in [480.4, 479.6, 480] {
      split.dragDivider(to: position)
      settle(controller)
      #expect(controller.model.sidebar.width == 500, "at \(position)")
      #expect(preferences.initialState.width == 500, "at \(position)")
    }
    controller.resize(to: NSSize(width: 1200, height: 800))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500)
    // Inwards, in the narrow window, is chosen.
    controller.resize(to: NSSize(width: 500, height: 300))
    split.dragDivider(to: 250)
    settle(controller)
    #expect(controller.model.sidebar.width == 250)
    #expect(preferences.initialState.width == 250)
  }

  /// Where a divider goes and what it chooses, a fraction of a point either
  /// side of each boundary: the held width (480, the page area's minimum in a
  /// 500-point window, with 500 chosen) and the sidebar's limits (164 and
  /// 500, in a 1200-point window).
  @Test(arguments: [
    // Outwards, held by the page's minimum: nothing chosen.
    (500.0, 500.0, 495.0, 480.0, 500.0), (500, 500, 480.4, 480, 500),
    // Rounding to the held width ends there too.
    (500, 500, 479.6, 480, 500),
    // Inwards: chosen, on whole points.
    (500, 500, 479.4, 479, 479), (500, 500, 250.4, 250, 250),
    // A chosen width narrower than the held one widens up to it.
    (500, 250, 495, 480, 480),
    // The sidebar's own limits are chosen, as far as it goes.
    (1200, 228, 163.6, 164, 164), (1200, 228, 164.4, 164, 164),
    (1200, 228, 499.6, 500, 500), (1200, 228, 500.4, 500, 500),
  ] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)])
  func aDividerChoosesOnlyWhereItCanMove(
    split: CGFloat, chosen: CGFloat, proposed: CGFloat, shown: CGFloat, chooses: CGFloat
  ) {
    let placement = BrowserSplitViewController.placement(
      forDividerAt: proposed, chosen: chosen, limits: 164...500, splitWidth: split,
      pageMinimum: PageAreaView.minimumWidth)
    #expect(placement == .init(shown: shown, chosen: chooses))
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

  /// `browser-window`, "The sidebar keeps its width in a narrow window": only
  /// the page shrinks, down to its card's margins beside the widest sidebar.
  @Test func onlyThePageShrinksInANarrowWindow() {
    let (_, narrower) = makeWindow(width: 400)
    narrower.resize(to: NSSize(width: 500, height: 300))
    settle(narrower)
    #expect(sidebarItemWidth(narrower) == 400)
    #expect(frame(of: narrower.pageArea.card, in: narrower) == CGRect(x: 400, y: 10, width: 90, height: 280))
    let (_, controller) = makeWindow(width: 500)
    #expect(sidebarItemWidth(controller) == 500)
    controller.resize(to: NSSize(width: 500, height: 300))
    settle(controller)
    #expect(sidebarItemWidth(controller) == 500 - PageAreaView.minimumWidth)
    #expect(pageAreaFrame(controller).width == PageAreaView.minimumWidth)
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

  /// A chosen width and a sidebar hidden or shown are stored apart, each the
  /// latest choice of any window's: a window that hides its sidebar doesn't
  /// store its width over one another window chose since, and a resize, as
  /// of a hidden sidebar while it's revealed, doesn't store that this
  /// window's is hidden over another's shown since.
  @Test func aWidthAndAHiddenSidebarAreStoredApart() {
    let (_, controller) = makeWindow()
    preferences.rememberWidth(300)
    controller.toggleSidebar()
    #expect(preferences.initialState == SidebarState(width: 300, isHidden: true))
    controller.toggleSidebar()
    settle(controller)
    preferences.rememberHidden(true)
    controller.rootViewController.split.dragDivider(to: 260)
    #expect(preferences.initialState == SidebarState(width: 260, isHidden: true))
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

  // MARK: Hiding and showing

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

  /// In macOS full screen the card keeps its margins beside the docked
  /// sidebar, and fills the screen, square and without a shadow, once the
  /// sidebar is hidden, also while it's revealed over the page
  /// (`browser-window`, "Full screen").
  @Test func theCardFillsTheScreenWithTheSidebarHidden() {
    let (_, controller) = makeWindow()
    let card = controller.pageArea.card
    let inset = Metrics.Window.shownInset
    controller.model.isWindowFullscreen = true
    settle(controller)
    #expect(frame(of: card, in: controller) == CGRect(x: 228, y: inset, width: 1200 - 228 - inset, height: 800 - 2 * inset))
    #expect(card.container.layer?.cornerRadius == PageCardView.cornerRadius && card.shadow != nil)
    controller.toggleSidebar()
    settle(controller)
    for isRevealed in [false, true] {
      controller.model.sidebar.isRevealed = isRevealed
      settle(controller)
      #expect(frame(of: card, in: controller) == CGRect(x: 0, y: 0, width: 1200, height: 800))
      #expect(card.container.layer?.cornerRadius == 0 && card.shadow == nil)
    }
    controller.model.isWindowFullscreen = false
    settle(controller)
    #expect(frame(of: card, in: controller) == CGRect(x: inset, y: inset, width: 1200 - 2 * inset, height: 800 - 2 * inset))
    #expect(card.container.layer?.cornerRadius == PageCardView.cornerRadius && card.shadow != nil)
  }

  // MARK: A hidden sidebar held out

  /// `sidebar`, "The hidden sidebar in a window with no tab": it comes out by
  /// itself, and stays wherever the pointer is until a tab shows. Hiding it
  /// there keeps it in, until the window has had a tab again.
  @Test func aHiddenSidebarIsHeldOutWithNoTab() async throws {
    let (browser, controller) = makeWindow(hidden: true)
    let away = point(900, in: controller)
    controller.browserWindow.movePointer(to: away)
    #expect(!controller.model.sidebar.isRevealed)
    browser.close(tab: browser.activeTabID)
    settle(controller)
    #expect(controller.model.showsNoTab)
    #expect(await staysRevealed(controller), "The sidebar didn't come out, or went in with no tab")
    #expect(controller.model.sidebar.isHidden && preferences.initialState.isHidden, "It was docked")
    // Shown in place, and hidden again.
    controller.toggleSidebar()
    settle(controller)
    #expect(!controller.model.sidebar.isHidden)
    controller.toggleSidebar()
    settle(controller)
    #expect(await !staysRevealed(controller), "Hiding it with no tab brought it back out")
    let tab = browser.addTab(title: "Tab", url: "https://example.com/", activate: true)
    settle(controller)
    browser.close(tab: tab.tabID)
    settle(controller)
    #expect(await staysRevealed(controller), "The next time without a tab, it stayed in")
    browser.addTab(title: "Tab", url: "https://example.com/", activate: true)
    settle(controller)
    #expect(await !staysRevealed(controller), "It stayed out with a tab")
  }

  /// What edits a Space from the menu bar with the sidebar hidden, or a
  /// tab's icon from its menu.
  enum SpaceEdit: CaseIterable { case newSpace, name, icon, tabIcon }

  /// `spaces`, "Editing a Space with the sidebar hidden": each brings a
  /// hidden sidebar out over the page, where it stays while it's up, and
  /// doesn't dock it. Its field has the keyboard there.
  @Test(arguments: SpaceEdit.allCases)
  func editingASpaceHoldsAHiddenSidebarOut(_ edit: SpaceEdit) async throws {
    let (browser, controller) = makeWindow(hidden: true) { $0.host.addSpaces("Work") }
    let away = point(900, in: controller)
    controller.browserWindow.movePointer(to: away)
    switch edit {
    case .newSpace: controller.beginNewSpace()
    case .name: controller.beginRenamingSpace()
    case .icon: controller.beginChangingSpaceIcon()
    case .tabIcon: controller.beginChangingIcon(of: .tab(controller.model.activeTabID))
    }
    settle(controller)
    #expect(await staysRevealed(controller))
    #expect(controller.model.sidebar.isHidden && preferences.initialState.isHidden, "It was docked")
    #expect(controller.sidebar.view.superview === controller.rootViewController.revealedPanel)
    let start = ContinuousClock.now
    while !(browser.window.firstResponder is NSTextView), ContinuousClock.now - start < .seconds(5) {
      try await Task.sleep(for: .milliseconds(10))
    }
    let field = try #require((browser.window.firstResponder as? NSTextView)?.delegate as? NSView)
    #expect(field.isDescendant(of: controller.sidebar.view))
    switch edit {
    case .newSpace: controller.cancelNewSpace()
    case .name, .icon: controller.endEditingSpaceHeader()
    case .tabIcon: controller.endChangingIcon(of: .tab(controller.model.activeTabID))
    }
    settle(controller)
    #expect(await !staysRevealed(controller), "It stayed out with nothing holding it")
  }

  // MARK: The revealed sidebar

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
    runLoopTurn()
    #expect(root.split.splitView.arrangedSubviews == arranged)
    settle(controller)
    #expect(root.split.splitView.arrangedSubviews == arranged)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
    #expect(root.revealedPanel.isHidden)
    #expect(frame(of: controller.sidebar.view, in: controller) == CGRect(x: 0, y: 0, width: 228, height: 800))
  }

  /// A sidebar hidden, revealed over the page and shown again still takes the
  /// chosen width. Its width once locked for good there: hiding it held it at
  /// its width, revealing it took it out of the item with that hold still on
  /// it, and nothing took the hold off again, so no drag moved the divider.
  /// Only that window locked, so a window of another profile swapped in for
  /// it, or it for one, showed the sidebar at another width.
  @Test(arguments: [true, false])
  func aSidebarHiddenRevealedAndShownAgainStillResizes(docksWhileRevealed: Bool) {
    let (_, controller) = makeWindow()
    controller.toggleSidebar()
    settle(controller)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    if !docksWhileRevealed {
      controller.model.sidebar.isRevealed = false
      settle(controller)
    }
    controller.toggleSidebar()
    settle(controller)
    #expect(sidebarItemWidth(controller) == SidebarState.defaultWidth)
    controller.rootViewController.split.dragDivider(to: 300)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 300)
    // As the window swapped in for another profile's takes that one's width.
    controller.model.sidebar.width = 250
    settle(controller)
    #expect(sidebarItemWidth(controller) == 250)
    #expect(frame(of: controller.sidebar.view, in: controller).width == 250)
  }

  /// The revealed panel is never wider than the smallest window has room for.
  @Test func theWidestRevealedSidebarFitsTheSmallestWindow() {
    let (_, controller) = makeWindow(width: 500, hidden: true)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    controller.resize(to: NSSize(width: 500, height: 300))
    let panel = frame(of: controller.rootViewController.revealedPanel, in: controller)
    #expect(panel.maxX <= 500 - PageAreaView.minimumWidth)
    #expect(panel.width >= SidebarState.widthRange.lowerBound)
  }

  // MARK: The revealed sidebar's edge

  /// A point `x` from the window's leading edge, halfway down, in the
  /// window's coordinates.
  private func point(_ x: CGFloat, in controller: BrowserWindowController) -> NSPoint {
    let root = controller.rootViewController.view
    return root.convert(NSPoint(x: x, y: root.bounds.midY), to: nil)
  }

  /// Reveals the hidden sidebar with the pointer over it, wherever the
  /// machine's is.
  private func revealUnderThePointer(_ controller: BrowserWindowController) throws -> SidebarRevealController {
    let reveal = try #require(controller.rootViewController.reveal)
    let over = point(100, in: controller)
    controller.browserWindow.movePointer(to: over)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    return reveal
  }

  private func panelFrame(_ controller: BrowserWindowController) -> CGRect {
    frame(of: controller.rootViewController.revealedPanel, in: controller)
  }

  /// Whether the sidebar is still revealed once the conceal on its way, if
  /// any, has run.
  private func staysRevealed(_ controller: BrowserWindowController) async -> Bool {
    await controller.rootViewController.reveal?.revealTask?.value
    return controller.model.sidebar.isRevealed
  }

  /// `sidebar`, "A revealed sidebar stays while its edge is dragged": held,
  /// it stays with the pointer far past it, where the area made again around
  /// the resized panel would conceal it; let go, it stays with the pointer in
  /// the area and slides out with the pointer away.
  @Test func aHeldRevealStaysUntilItsLetGo() async throws {
    let (_, controller) = makeWindow(hidden: true)
    let reveal = try revealUnderThePointer(controller)
    let over = point(100, in: controller)
    let away = point(900, in: controller)
    reveal.isHeld = true
    controller.browserWindow.movePointer(to: away)
    controller.model.sidebar.width = 300
    settle(controller)
    #expect(await staysRevealed(controller), "A held sidebar was concealed")
    controller.browserWindow.movePointer(to: over)
    reveal.isHeld = false
    #expect(await staysRevealed(controller), "Letting go with the pointer over the sidebar concealed it")
    // A hold that starts while a conceal is on its way stops that one too,
    // as a press on the edge just after the pointer left the area.
    reveal.isHeld = true
    controller.browserWindow.movePointer(to: away)
    reveal.isHeld = false
    #expect(reveal.revealTask != nil, "Letting go with the pointer away started no conceal")
    reveal.isHeld = true
    #expect(await staysRevealed(controller), "A conceal on its way before the hold concealed the sidebar")
    reveal.isHeld = false
    #expect(await !staysRevealed(controller), "Letting go with the pointer away left the sidebar revealed")
  }

  /// The edge lies across the panel's trailing edge while the panel rests,
  /// follows it with nothing telling it, and is VoiceOver's splitter, whose
  /// steps are chosen and stored; it's hidden while the sidebar is hidden or
  /// docked. The probe and these tests find it by its identifier.
  @Test func theRevealedEdgeLiesAcrossTheRestingPanel() throws {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    let edge = root.revealedEdge
    #expect(edge.isHidden, "The edge shows with the sidebar hidden")
    _ = try revealUnderThePointer(controller)
    #expect(!edge.isHidden)
    var panel = panelFrame(controller)
    #expect(frame(of: edge, in: controller) == CGRect(x: panel.maxX - 4, y: panel.minY, width: 8, height: panel.height))
    #expect(edge.accessibilityIdentifier() == "clair.revealedSidebarEdge")
    #expect(edge.accessibilityRole() == .splitter)
    #expect(edge.accessibilityValue() as? CGFloat == 228)
    controller.model.sidebar.width = 300
    settle(controller)
    panel = panelFrame(controller)
    #expect(panel.width == 300)
    #expect(frame(of: edge, in: controller).midX == panel.maxX)
    #expect(edge.accessibilityPerformIncrement())
    root.view.layoutSubtreeIfNeeded()
    #expect(panelFrame(controller).width == 310)
    #expect(preferences.initialState.width == 310)
    #expect(edge.accessibilityPerformDecrement())
    #expect(controller.model.sidebar.width == 300)
    controller.toggleSidebar()
    runLoopTurn()
    #expect(edge.isHidden, "The edge shows while the sidebar docks")
    settle(controller)
    #expect(edge.isHidden, "The edge shows with the sidebar docked")
  }

  /// The revealed sidebar's controls hear the pointer once the panel rests.
  /// Revealed with the pointer beside the window, they kept the empty tracking
  /// areas they had been given outside it, and none hovered until a click.
  @Test func theRevealedSidebarsControlsHearThePointer() throws {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    controller.browserWindow.takeKeyboard()
    controller.browserWindow.movePointer(to: point(-40, in: controller))
    controller.model.sidebar.isRevealed = true
    #expect(run(within: 3) { !root.revealedEdge.isHidden }, "The revealed sidebar didn't come to rest")
    func buttons(in view: NSView) -> [IconButton] {
      view.subviews.flatMap { ($0 as? IconButton).map { [$0] } ?? buttons(in: $0) }
    }
    let shown = buttons(in: controller.sidebar.view).filter { !$0.isHiddenOrHasHiddenAncestor }
    #expect(!shown.isEmpty)
    for button in shown {
      let area = try #require(button.trackingAreas.first { $0.owner === button.hover })
      #expect(area.rect == button.bounds, "\(button.accessibilityIdentifier())")
    }
  }

  /// The edge goes as the panel starts to slide away, where its cursor
  /// rectangle would stay behind.
  @Test func theRevealedEdgeHidesWhileThePanelSlidesAway() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    reveal(controller)
    #expect(run(within: 3) { !root.revealedEdge.isHidden }, "The edge didn't show over the resting panel")
    startSlowMotion { controller.model.sidebar.isRevealed = false }
    #expect(root.revealedEdge.isHidden && !root.revealedPanel.isHidden)
  }

  /// `sidebar`, "Dragging the revealed edge" and "The width is kept": the
  /// panel follows the drag as it moves, the page keeping its size under it,
  /// and the width is stored when it ends. Docked, the sidebar has that
  /// width, and its own edge still drags: a width left held on the sidebar
  /// as it moved between the panel and the item once locked it there (#511).
  @Test func aDragOfTheRevealedEdgeChoosesTheSidebarsWidth() throws {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    let reveal = try revealUnderThePointer(controller)
    let card = frame(of: controller.pageArea.card, in: controller)
    let edge = panelFrame(controller).maxX
    root.pressRevealedEdge(at: point(edge + 2, in: controller))
    #expect(reveal.isHeld)
    root.dragRevealedEdge(to: point(edge + 2 + 72, in: controller))
    root.view.layoutSubtreeIfNeeded()
    #expect(panelFrame(controller).width == 300)
    #expect(frame(of: controller.sidebar.view, in: controller).width == 300)
    #expect(controller.model.sidebar.width == 300)
    #expect(frame(of: controller.pageArea.card, in: controller) == card)
    #expect(preferences.initialState.width == 228, "The width was stored before the drag ended")
    root.releaseRevealedEdge()
    #expect(!reveal.isHeld)
    #expect(preferences.initialState.width == 300)
    settle(controller)
    #expect(panelFrame(controller).width == 300)
    // Docked where it is, at the width chosen while it was revealed.
    controller.toggleSidebar()
    settle(controller)
    #expect(controller.sidebar.parent === root.split.sidebarHost)
    #expect(sidebarItemWidth(controller) == 300)
    #expect(frame(of: controller.sidebar.view, in: controller).width == 300)
    root.split.dragDivider(to: 350)
    settle(controller)
    #expect(sidebarItemWidth(controller) == 350)
    #expect(frame(of: controller.sidebar.view, in: controller).width == 350)
    #expect(preferences.initialState.width == 350)
  }

  /// `sidebar`, "The same limits": the docked sidebar's, and no drag hides
  /// the sidebar. At a limit the pointer shows the one way left.
  @Test func theRevealedEdgeStopsAtTheDockedSidebarsLimits() throws {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    _ = try revealUnderThePointer(controller)
    root.pressRevealedEdge(at: point(panelFrame(controller).maxX, in: controller))
    root.dragRevealedEdge(to: point(-400, in: controller))
    root.view.layoutSubtreeIfNeeded()
    #expect(panelFrame(controller).width == 164)
    #expect(controller.model.sidebar.width == 164)
    #expect(controller.model.sidebar.isRevealed && !root.revealedPanel.isHidden)
    #expect(!root.revealedEdge.canNarrow && root.revealedEdge.canWiden)
    root.dragRevealedEdge(to: point(1100, in: controller))
    root.view.layoutSubtreeIfNeeded()
    #expect(panelFrame(controller).width == 500)
    #expect(controller.model.sidebar.width == 500)
    #expect(root.revealedEdge.canNarrow && !root.revealedEdge.canWiden)
    root.releaseRevealedEdge()
    #expect(preferences.initialState.width == 500)
  }

  /// `sidebar`, "A narrow window": the edge stops where the window has no more
  /// room, and held there it chooses nothing, as the docked one
  /// (`browser-window`, "The sidebar keeps its width in a narrow window").
  @Test func anOutwardDragOfTheRevealedEdgeAgainstThePagesMinimumKeepsTheChosenWidth() throws {
    let (_, controller) = makeWindow(width: 500, hidden: true)
    let root = controller.rootViewController
    _ = try revealUnderThePointer(controller)
    controller.resize(to: NSSize(width: 500, height: 300))
    settle(controller)
    let widest = 500 - Metrics.Window.revealedInset - PageAreaView.minimumWidth
    #expect(panelFrame(controller).width == widest)
    root.pressRevealedEdge(at: point(panelFrame(controller).maxX, in: controller))
    root.dragRevealedEdge(to: point(panelFrame(controller).maxX + 75, in: controller))
    root.view.layoutSubtreeIfNeeded()
    root.releaseRevealedEdge()
    settle(controller)
    #expect(panelFrame(controller).width == widest)
    #expect(controller.model.sidebar.width == 500)
    #expect(preferences.initialState.width == 500)
    #expect(!root.revealedEdge.canWiden)
  }

  /// `sidebar`, "Double-click resets the width", for this window and the
  /// next.
  @Test func aDoubleClickOnTheRevealedEdgeResetsTheWidth() throws {
    let (_, controller) = makeWindow(width: 400, hidden: true)
    let root = controller.rootViewController
    _ = try revealUnderThePointer(controller)
    #expect(panelFrame(controller).width == 400)
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: point(panelFrame(controller).maxX, in: controller), modifierFlags: [],
        timestamp: 0, windowNumber: controller.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 2,
        pressure: 1))
    root.revealedEdge.mouseDown(with: event)
    root.view.layoutSubtreeIfNeeded()
    #expect(panelFrame(controller).width == SidebarState.defaultWidth)
    #expect(controller.model.sidebar.width == SidebarState.defaultWidth)
    #expect(preferences.initialState.width == SidebarState.defaultWidth)
  }

  /// The hidden sidebar reveals once the pointer rests in the edge strip,
  /// as in Arc: a move there starts the wait over, even one that goes
  /// nowhere, as a hand pushing against the screen's edge sends, so a pointer
  /// passing along the edge doesn't reveal it by accident.
  @Test func theEdgeStripRevealsOnceThePointerRests() async throws {
    let (browser, controller) = makeWindow(hidden: true)
    let reveal = try #require(controller.rootViewController.reveal)
    let root = controller.rootViewController.view
    let move = try #require(
      NSEvent.mouseEvent(
        with: .mouseMoved, location: root.convert(NSPoint(x: 2, y: root.bounds.midY), to: nil), modifierFlags: [],
        timestamp: 0, windowNumber: browser.window.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
        pressure: 0))
    controller.browserWindow.movePointer(to: move.locationInWindow)
    reveal.mouseMoved(with: move)
    let due = try #require(reveal.revealsAt)
    reveal.mouseMoved(with: move)
    #expect(try #require(reveal.revealsAt) > due, "A move in the edge strip didn't start the wait over")
    let rested = ContinuousClock.now
    while !controller.model.sidebar.isRevealed, ContinuousClock.now - rested < .seconds(10) {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(controller.model.sidebar.isRevealed, "Resting in the edge strip didn't reveal the sidebar")
  }

  /// Only the window's first 6 points, the sixth included, reveal the sidebar,
  /// not the whole 10-point inset beside the card.
  @Test(arguments: [(6, true), (7, false)] as [(CGFloat, Bool)])
  func theEdgeStripIsNarrowerThanTheInset(x: CGFloat, reveals: Bool) async throws {
    let (browser, controller) = makeWindow(hidden: true)
    let reveal = try #require(controller.rootViewController.reveal)
    let root = controller.rootViewController.view
    let pointer = root.convert(NSPoint(x: x, y: root.bounds.midY), to: nil)
    controller.browserWindow.movePointer(to: pointer)
    reveal.mouseMoved(
      with: try #require(
        NSEvent.mouseEvent(
          with: .mouseMoved, location: pointer, modifierFlags: [],
          timestamp: 0, windowNumber: browser.window.windowNumber, context: nil, eventNumber: 0, clickCount: 0,
          pressure: 0)))
    var revealed = false
    let start = ContinuousClock.now
    while !revealed, ContinuousClock.now - start < (reveals ? .seconds(10) : .milliseconds(300)) {
      try await Task.sleep(for: .milliseconds(5))
      revealed = controller.model.sidebar.isRevealed
    }
    #expect(revealed == reveals)
  }

  /// The values that give Arc's timing, as the `sidebar` spec lists them
  /// ("The hidden sidebar's settings"), which says how to measure it again
  /// before changing one.
  @Test func theHiddenSidebarsSettingsAreTheSpecs() throws {
    let (_, controller) = makeWindow(hidden: true)
    #expect(try #require(controller.rootViewController.reveal).revealDelay == .milliseconds(60))
    #expect(SidebarRevealController.revealRest == .milliseconds(55))
    #expect(SidebarRevealController.revealWhileMoving == .milliseconds(130))
    #expect(SidebarRevealController.concealDelay == .zero)
    #expect(BrowserRootViewController.panelRevealDuration == 0.12)
    #expect(BrowserRootViewController.panelSlideDuration == 0.15)
    let points = (1...2).map { index in
      var point: [Float] = [0, 0]
      BrowserRootViewController.panelRevealTiming.getControlPoint(at: index, values: &point)
      return point
    }
    #expect(points == [[0.25, 0.46], [0.45, 0.94]])
  }

  /// The area beside the window that reveals the sidebar: 50 points wide for
  /// a pointer from elsewhere, 250 for one from the window, and as tall as
  /// the window.
  @Test func theAreaBesideTheWindowWidensForAPointerFromTheWindow() throws {
    let (_, controller) = makeWindow(hidden: true)
    let reveal = try #require(controller.rootViewController.reveal)
    let frame = try #require(controller.rootViewController.view.window).frame
    controller.browserWindow.takeKeyboard()
    func counts(_ distance: CGFloat, y: CGFloat) -> Bool {
      reveal.isInOvershootZone(NSPoint(x: frame.minX - distance, y: y))
    }
    #expect(counts(50, y: frame.midY) && !counts(51, y: frame.midY))
    reveal.pointerMoved(to: NSPoint(x: frame.midX, y: frame.midY))
    #expect(counts(250, y: frame.midY) && !counts(251, y: frame.midY))
    #expect(!counts(20, y: frame.maxY + 1) && !counts(20, y: frame.minY - 1))
  }

  /// A revealed sidebar stays while the pointer is within 75 points of its
  /// trailing edge, as in Arc, so straying a little onto the page doesn't
  /// hide it.
  @Test func aRevealedSidebarStaysForAPointerJustPastIt() throws {
    let (_, controller) = makeWindow(hidden: true)
    let root = controller.rootViewController
    let reveal = try #require(root.reveal)
    controller.model.sidebar.isRevealed = true
    settle(controller)
    reveal.updateTracking()
    let area = try #require(root.view.trackingAreas.first { $0.owner as? SidebarRevealController === reveal })
    #expect(area.rect.maxX == frame(of: root.revealedPanel, in: controller).maxX + 75)
  }

  /// Moves the pointer along `offsets`, in points from the window's leading
  /// edge, a move every 8 ms, until the sidebar is revealed, and says whether
  /// it was.
  private func movePointer(_ offsets: [CGFloat], in controller: BrowserWindowController) async throws -> Bool {
    let reveal = try #require(controller.rootViewController.reveal)
    let frame = try #require(controller.rootViewController.view.window).frame
    controller.browserWindow.takeKeyboard()
    for offset in offsets {
      controller.browserWindow.movePointer(to: NSPoint(x: offset, y: frame.height / 2))
      reveal.pointerMoved(to: NSPoint(x: frame.minX + offset, y: frame.midY))
      try await Task.sleep(for: .milliseconds(8))
      if controller.model.sidebar.isRevealed { return true }
    }
    return false
  }

  /// Moves the pointer along `offsets` with no time between them.
  private func movePointerAtOnce(_ offsets: [CGFloat], in controller: BrowserWindowController) {
    guard let reveal = controller.rootViewController.reveal, let window = controller.rootViewController.view.window
    else { return }
    controller.browserWindow.takeKeyboard()
    let height = window.frame.height
    for offset in offsets {
      window.movePointer(to: NSPoint(x: offset, y: height / 2))
      reveal.pointerMoved(to: NSPoint(x: window.frame.minX + offset, y: window.frame.midY))
    }
  }

  /// A pointer that crosses the leading edge and keeps moving beside the
  /// window reveals the sidebar, as in Arc: waiting for it to rest never did.
  @Test func movesBesideTheWindowDontPutTheRevealOffForGood() async throws {
    let (_, controller) = makeWindow(hidden: true)
    // In steps of a third of a point, so even a slow machine, whose sleeps
    // take longer, reveals it well within the 250 points.
    let beside = (0..<600).map { -1 - CGFloat($0) / 3 }
    #expect(try await movePointer([40, 20] + beside, in: controller))
  }

  /// Beside the window, a move starts the rest over only when it changes the
  /// pointer's place.
  @Test func aMoveThatGoesNowhereDoesntRestartTheRest() throws {
    let (_, controller) = makeWindow(hidden: true)
    let reveal = try #require(controller.rootViewController.reveal)
    movePointerAtOnce([40, -20], in: controller)
    let due = try #require(reveal.revealsAt)
    movePointerAtOnce([-20], in: controller)
    #expect(reveal.revealsAt == due)
    movePointerAtOnce([-21], in: controller)
    #expect(try #require(reveal.revealsAt) > due)
  }

  /// A pointer passing inwards over the edge doesn't reveal the sidebar, even
  /// when no event says it left the edge strip, as when one move takes it
  /// across: the reveal under way ends as it reaches the page.
  @Test func movingInwardsOverTheEdgeDoesntReveal() throws {
    let (_, controller) = makeWindow(hidden: true)
    let reveal = try #require(controller.rootViewController.reveal)
    movePointerAtOnce([-49, -30, -10], in: controller)
    #expect(reveal.revealsAt != nil)
    movePointerAtOnce([60], in: controller)
    #expect(reveal.revealsAt == nil)
  }

  // MARK: A state that changes again while the last one animates

  /// Runs the run loop, with the window's animations, until `condition`
  /// holds or `timeout` passes, and says whether it held.
  @discardableResult
  private func run(within timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let end = Date.now + timeout
    while !condition() {
      guard Date.now < end else { return false }
      RunLoop.main.run(until: .now + 0.005)
    }
    return true
  }

  /// The lowest the panel's leading edge goes over `seconds`, from the
  /// window's: whether it moved out, however briefly.
  private func lowestPanelEdge(over seconds: TimeInterval, _ controller: BrowserWindowController) -> CGFloat {
    let panel = controller.rootViewController.revealedPanel
    var lowest = frame(of: panel, in: controller).minX
    let end = Date.now + seconds
    while Date.now < end {
      RunLoop.main.run(until: .now + 0.005)
      lowest = min(lowest, frame(of: panel, in: controller).minX)
    }
    return lowest
  }

  /// A window on screen, where the sidebar's motions animate. AppKit fits it
  /// to the screen as it shows, so its size is the content view's, not the
  /// one it was given: a runner's screen may be smaller.
  private func makeShownWindow(
    hidden: Bool = false, reducesMotion: Bool = false
  ) -> (FakeBrowser, BrowserWindowController) {
    let (browser, controller) = makeWindow(hidden: hidden)
    // Whatever this Mac's Reduce Motion says.
    controller.rootViewController.reducesMotion = { reducesMotion }
    browser.window.showOffScreen()
    settle(controller)
    return (browser, controller)
  }

  /// The window's content, from its top-leading corner.
  private func content(_ controller: BrowserWindowController) -> CGRect {
    controller.rootViewController.view.bounds
  }

  /// Starts a motion with `change`, so slow that it's still under way when
  /// the test changes the state again, however slow the machine: the panel
  /// slides for 10 s, and nothing ends at the motions' deadline for 30 s.
  /// The timing the motion takes is the one it starts with, so they're
  /// restored at once.
  private func startSlowMotion(_ change: () -> Void) {
    let slide = BrowserRootViewController.panelSlideDuration
    let slideIn = BrowserRootViewController.panelRevealDuration
    let deadline = WindowMotion.deadline
    BrowserRootViewController.panelSlideDuration = 10
    BrowserRootViewController.panelRevealDuration = 10
    WindowMotion.deadline = 30
    defer {
      BrowserRootViewController.panelSlideDuration = slide
      BrowserRootViewController.panelRevealDuration = slideIn
      WindowMotion.deadline = deadline
    }
    change()
    // The model's effect starts the motion a turn later.
    runLoopTurn()
  }

  /// Reveals the sidebar over the page, and waits for the panel to rest.
  private func reveal(_ controller: BrowserWindowController) {
    // With the pointer over it, wherever the machine's is.
    let over = point(100, in: controller)
    controller.browserWindow.movePointer(to: over)
    controller.model.sidebar.isRevealed = true
    let panel = controller.rootViewController.revealedPanel
    let rests = run(within: 3) { frame(of: panel, in: controller).minX == Metrics.Window.revealedInset }
    #expect(rests, "The revealed sidebar didn't come to rest")
  }

  /// A page entering full screen while the revealed sidebar slides away
  /// hides it at once, rather than leaving it over the page until the slide
  /// ends.
  @Test func pageFullScreenDuringAConcealHidesThePanelAtOnce() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    reveal(controller)
    startSlowMotion { controller.model.sidebar.isRevealed = false }
    let sliding = run(within: 2) { frame(of: root.revealedPanel, in: controller).minX < 0 }
    #expect(sliding && !root.revealedPanel.isHidden, "The panel isn't sliding away")
    controller.model.isPageFullscreen = true
    // Well before the 10 s slide, or the 30 s deadline, would end it.
    let hidden = run(within: 2) {
      root.revealedPanel.isHidden && controller.sidebar.parent === root.split.sidebarHost
    }
    #expect(hidden)
  }

  /// A page entering full screen while the sidebar collapses, or expands,
  /// gives the page the window at once.
  @Test(arguments: [false, true])
  func pageFullScreenDuringACollapseEndsIt(hidden: Bool) {
    let (browser, controller) = makeShownWindow(hidden: hidden)
    defer { browser.window.orderOut(nil) }
    let split = controller.rootViewController.split
    let docked = pageAreaFrame(controller)
    #expect(docked.minX == (hidden ? 0 : 228))
    startSlowMotion { controller.toggleSidebar() }
    // In flight: the item has its new state, and AppKit is still moving it
    // there; a test's window sees it at the end, a screen on each frame.
    #expect(split.isSidebarMoving && split.isSidebarCollapsed == !hidden)
    controller.model.isPageFullscreen = true
    // Before AppKit's own 0.25 s would end it: collapsed, settled, and the
    // page filling the window.
    let fills = run(within: 0.15) {
      controller.rootViewController.view.layoutSubtreeIfNeeded()
      return split.isSidebarCollapsed && !split.isSidebarMoving && pageAreaFrame(controller) == content(controller)
    }
    #expect(
      fills,
      "The page doesn't fill the window: \(pageAreaFrame(controller)) in \(content(controller)), moving \(split.isSidebarMoving)"
    )
    // Leaving full screen puts the sidebar where the model says, at once.
    controller.model.isPageFullscreen = false
    let placed = run(within: 1) {
      controller.rootViewController.view.layoutSubtreeIfNeeded()
      return pageAreaFrame(controller).minX == (hidden ? 228 : 0)
    }
    #expect(placed, "The page starts at \(pageAreaFrame(controller).minX)")
  }

  /// Revealing the sidebar again while it slides away turns it around where
  /// it is, rather than starting over from outside the window.
  @Test func aRevealDuringAConcealTurnsAround() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    reveal(controller)
    startSlowMotion { controller.model.sidebar.isRevealed = false }
    let sliding = run(within: 2) { frame(of: root.revealedPanel, in: controller).minX < 0 }
    let away = frame(of: root.revealedPanel, in: controller).minX
    #expect(sliding && away > -200, "The panel isn't sliding away: \(away)")
    controller.model.sidebar.isRevealed = true
    // From where it is, inwards: never further out.
    #expect(lowestPanelEdge(over: 0.2, controller) >= away - 1)
    let rests = run(within: 3) { frame(of: root.revealedPanel, in: controller).minX == Metrics.Window.revealedInset }
    #expect(rests)
    #expect(controller.sidebar.parent === root)
  }

  /// Showing the sidebar while it slides away docks it where it's revealed
  /// (`sidebar`, "Showing a revealed sidebar"), rather than letting it slide
  /// out and then appear in the item.
  @Test func dockingDuringAConcealDocksWhereItsRevealed() {
    let (browser, controller) = makeShownWindow(hidden: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    reveal(controller)
    startSlowMotion { controller.model.sidebar.isRevealed = false }
    let sliding = run(within: 2) { frame(of: root.revealedPanel, in: controller).minX < 0 }
    let away = frame(of: root.revealedPanel, in: controller).minX
    #expect(sliding, "The panel isn't sliding away: \(away)")
    controller.toggleSidebar()
    #expect(lowestPanelEdge(over: 0.2, controller) >= away - 1, "The panel kept sliding away")
    // The item's motion ends, here at its 0.6 s deadline: the split view's
    // end comes with what's drawn, and AppKit doesn't move a split view's
    // items in a test's window, so their frames aren't checked here.
    let docked = run(within: 3) {
      controller.sidebar.parent === root.split.sidebarHost && root.revealedPanel.isHidden
    }
    #expect(docked)
    #expect(!root.split.isSidebarMoving)
  }

  /// With Reduce Motion on, the sidebar hides, shows, reveals and goes
  /// away without a motion, in the turn after the model changes.
  @Test func underReduceMotionTheSidebarMovesAtOnce() {
    let (browser, controller) = makeShownWindow(reducesMotion: true)
    defer { browser.window.orderOut(nil) }
    let root = controller.rootViewController
    let split = root.split
    // A turn for the model's effect, and a layout.
    func turn() {
      runLoopTurn()
      root.view.layoutSubtreeIfNeeded()
    }
    controller.toggleSidebar()
    turn()
    #expect(split.isSidebarCollapsed && !split.isSidebarMoving)
    #expect(pageAreaFrame(controller) == content(controller))
    controller.model.sidebar.isRevealed = true
    turn()
    #expect(!root.revealedPanel.isHidden)
    #expect(frame(of: root.revealedPanel, in: controller).minX == Metrics.Window.revealedInset)
    controller.model.sidebar.isRevealed = false
    turn()
    #expect(root.revealedPanel.isHidden)
    #expect(controller.sidebar.parent === split.sidebarHost)
    controller.toggleSidebar()
    turn()
    #expect(!split.isSidebarCollapsed && !split.isSidebarMoving)
    #expect(pageAreaFrame(controller).minX == 228)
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
