// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The sidebar's root in a window: where it puts the sections, and the
/// controls' frames it hands the window.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct SidebarRootTests {
  private let host = FakeHost()
  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  private let banner = UpdateBannerState()
  private let defaults: UserDefaults

  init() {
    defaults = UserDefaults(suiteName: "SidebarRootTests")!
    defaults.removePersistentDomain(forName: "SidebarRootTests")
    browser = FakeBrowser(host: host)
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = false
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, updateBanner: banner,
      preferences: SidebarPreferences(defaults: defaults), peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    settle()
  }

  /// Turns for the model's effects, each followed by a layout pass, until
  /// nothing asks for another: a grid builds its rows in one pass and lays
  /// them out in the next.
  private func settle() {
    for _ in 0..<3 {
      runLoopTurn()
      controller.rootViewController.view.layoutSubtreeIfNeeded()
    }
  }

  private var sidebar: NSView { controller.sidebar.view }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: sidebar)
  }

  private var footer: NSView? { first(SidebarFooterView.self) }

  private func first<View: NSView>(_ type: View.Type, in view: NSView? = nil) -> View? {
    for child in (view ?? sidebar).subviews {
      if let found = child as? View ?? first(type, in: child) { return found }
    }
    return nil
  }

  private func frame(of view: NSView?) -> CGRect? {
    view.map { $0.convert($0.bounds, to: sidebar) }
  }

  // MARK: Swiping between Spaces

  /// A trackpad's event for fingers that move left by `points`. Core Graphics
  /// numbers its phases otherwise than AppKit.
  private func swipeLeft(_ phase: CGScrollPhase, _ points: Int32) throws -> NSEvent {
    func event(_ dx: Int32) throws -> NSEvent {
      let wheel = try #require(
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: dx, wheel3: 0))
      wheel.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
      wheel.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
      return try #require(NSEvent(cgEvent: wheel))
    }
    // The deltas go against the fingers without natural scrolling.
    let natural = try event(-points)
    return natural.isDirectionInvertedFromDevice ? natural : try event(points)
  }

  /// The tab list takes every scroll over it, and passes a sideways swipe on
  /// to the sidebar, but for its end. One down its rows isn't sent here:
  /// AppKit's scroll view then takes the rest of the gesture from the app's
  /// queue itself.
  @Test func aSwipeOverTheTabListSwitchesTheSpace() throws {
    let work = host.addSpaces("Work")[0]
    settle()
    let list = try #require(first(TabListScrollView.self))
    list.scrollWheel(with: try swipeLeft(.began, 200))
    for _ in 0..<4 { NSApp.sendEvent(try swipeLeft(.changed, 200)) }
    #expect(controller.model.shownSpaceID != work)
    NSApp.sendEvent(try swipeLeft(.ended, 0))
    #expect(controller.model.shownSpaceID == work)
  }

  // MARK: The downloads list

  /// The list stands just above the footer, with as many rows as fit below the
  /// Space's header, at the window's smallest size too, and clears the tab list
  /// behind it. The downloads button's tooltip stays below it, also at the bottom of
  /// the screen.
  @Test func theDownloadsListStandsAboveTheFooter() throws {
    browser.setDownloads((0..<5).map { FakeDownload(id: "\($0)", fileName: "\($0).txt") })
    let root = try #require(sidebar as? SidebarRootView), list = try #require(root.downloadsList)
    root.reducesMotion = { true }
    let pager = try #require(first(SpacePagerView.self))
    for (size, rows) in [(NSSize(width: 1200, height: 900), 4), (NSSize(width: 500, height: 300), nil)] {
      controller.resize(to: size)
      controller.model.showDownloadsList(true)
      settle()
      #expect(list.rows.count == rows ?? list.rows.count)
      let top = try #require(frame(of: list.rows.first)).minY, footerTop = try #require(frame(of: footer)).minY
      let last = try #require(frame(of: list.rows.last)), tabs = try #require(frame(of: pager))
      #expect(last.maxY == footerTop - 2)
      #expect(list.rows.count == 1 || top >= tabs.minY)
      #expect(pager.layer?.mask != nil && root.players?.isHidden == true)
      let screen = NSRect(x: 0, y: 0, width: 1920, height: 1080)
      let button = try #require(frame(of: view("clair.downloads")))
      let tooltip = TooltipWindow.kept(
        TooltipWindow.frame(
          size: TooltipContentView().show(Tooltip(text: DownloadsButtonView.showLatest)), placement: .pointer,
          pointer: NSPoint(x: button.midX, y: button.height)), in: screen
      ).insetBy(dx: TooltipContentView.margin, dy: TooltipContentView.margin)
      #expect(tooltip.maxY <= Metrics.Footer.height + Metrics.DownloadsList.bottomInset)
      controller.model.showDownloadsList(false)
      settle()
      #expect(list.isHidden && pager.layer?.mask == nil && root.players?.isHidden == false)
    }
  }

  // MARK: The controls' frames

  /// The window gets the downloads button and the URL field's site-controls
  /// anchor, in the sidebar's coordinates, from top-left.
  @Test func theWindowGetsTheControlsFrames() throws {
    let height = sidebar.bounds.height
    #expect(height > 0)
    let frames = controller.controlFrames
    // The footer's 32 pt button, 8 pt in and 9 pt from the bottom.
    #expect(frames[.downloads] == CGRect(x: 8, y: height - 41, width: 32, height: 32))
    #expect(frames[.downloads] == frame(of: view("clair.downloads")))
    // Where the site-controls button shows on hover, 5 pt from the field's
    // trailing edge.
    let field = try #require(frame(of: view("clair.urlField")?.superview))
    let size = URLFieldView.buttonSize
    #expect(
      frames[.siteControls]
        == CGRect(
          x: field.maxX - URLFieldView.trailingWithButtons - size, y: field.minY + (field.height - size) / 2,
          width: size, height: size))
    #expect(frames.count == 2)
  }

  /// A pinned extension's tile is a control too.
  @Test func aPinnedExtensionIsAControl() throws {
    controller.extensionActionsDidChange([FakeExtensionAction(id: "ext", name: "Extension")])
    settle()
    let tile = try #require(view("clair.extensionAction"))
    #expect(controller.controlFrames[.extensionAction("ext")] == frame(of: tile))
  }

  /// While the toolbar shows the field, the sidebar reports only the
  /// downloads button.
  @Test func theToolbarTakesTheFieldsControls() {
    controller.setToolbarShown(true)
    settle()
    #expect(Set(controller.controlFrames.keys) == [.downloads])
  }

  /// A frame changes with the window: the downloads button follows the
  /// sidebar's bottom.
  @Test func theFramesFollowTheWindow() {
    let height = sidebar.bounds.height
    browser.window.setContentSize(NSSize(width: 1200, height: 600))
    settle()
    #expect(sidebar.bounds.height < height)
    #expect(controller.controlFrames[.downloads]?.minY == sidebar.bounds.height - 41)
  }

  // MARK: The sections

  /// The update banner's view, while it shows.
  private var bannerView: UpdateBannerView? { first(UpdateBannerView.self) }

  /// The window controls are read only as the sidebar is laid out at rest:
  /// a read while the revealed sidebar slid in measured the buttons, which
  /// hadn't moved, from the moving sidebar's corner, and asked the split
  /// view for a sidebar wider than its maximum, which AppKit then reported as
  /// constraints it couldn't satisfy.
  @Test func theWindowControlsAreReadOnlyAtRest() async throws {
    let root = controller.rootViewController
    root.reducesMotion = { false }
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let start = LayoutLogMark()
    let docked = controller.model.windowControls
    // A turn for the model's effect, which starts the motion, then until the
    // split view's item and the revealed panel are both at rest.
    func waitForMotions() {
      settle()
      let panel = root.revealedPanel
      runLoop(within: WindowMotion.deadline + 0.2) {
        !root.split.isSidebarMoving && (panel.isHidden || panel.frame.minX == Metrics.Window.revealedInset)
      }
      settle()
    }
    controller.toggleSidebar()
    waitForMotions()
    controller.model.sidebar.isRevealed = true
    waitForMotions()
    controller.model.sidebar.isRevealed = false
    waitForMotions()
    controller.toggleSidebar()
    waitForMotions()
    #expect(controller.model.windowControls == docked)
    #expect(controller.model.windowControls.narrowestSidebar <= SidebarState.widthRange.upperBound)
    let faults = try await appKitLayoutErrors(since: start)
    #expect(faults.isEmpty, "\(faults.map(\.message))")
  }

  /// The sidebar lays out soundly at its narrowest and its widest, at the
  /// window's least height and a tall one, with and without favorites, a
  /// banner and pinned extensions.
  @Test(arguments: [(false, UpdateBanner.none), (true, .waiting(version: "9.9")), (true, .complete(version: "9.9"))])
  func theSidebarLaysOutSoundly(full: Bool, shown: UpdateBanner) {
    if full {
      for index in 0..<9 { host.addPin(url: "https://\(index).example/", title: "\(index)", inSpace: nil) }
      controller.extensionActionsDidChange((0..<11).map { FakeExtensionAction(id: "ext\($0)", name: "\($0)") })
      banner.banner = shown
      for index in 0..<20 { _ = browser.addTab(title: "Tab \(index)") }
    }
    settle()
    // The waiting card open, at its tallest.
    if let card = bannerView?.shownCard as? WaitingCardView {
      card.region.takePointer()
      card.region.hover.update()
      settle()
      #expect(card.isOpen)
    }
    for width in [SidebarState.widthRange.lowerBound, SidebarState.widthRange.upperBound] {
      controller.model.sidebar.width = width
      settle()
      expectSoundLayout(
        of: controller.rootViewController.view,
        sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 300), NSSize(width: 2000, height: 1400)])
    }
  }

  // MARK: What VoiceOver reads

  /// The identifiers of the elements under the sidebar, in the order
  /// VoiceOver reads them.
  private func readingOrder() -> [String] {
    func walk(_ element: Any) -> [String] {
      // A control's cell stands for it among its parent's children: the
      // control is read, and holds nothing more.
      if let cell = element as? NSCell {
        guard let control = cell.controlView, !control.isHiddenOrHasHiddenAncestor else { return [] }
        return [control.accessibilityIdentifier()]
      }
      var found: [String] = []
      if let view = element as? NSView, view.isAccessibilityElement() || view is NSControl,
        !view.isHiddenOrHasHiddenAncestor
      {
        found.append(view.accessibilityIdentifier())
      }
      let children = (element as? NSView)?.accessibilityChildren() ?? []
      return found + children.flatMap(walk)
    }
    return walk(sidebar).filter { !$0.isEmpty }
  }

  /// The Space header reads its icon and, while renaming, its field, which
  /// lie beside the strip that reads the name.
  @Test func theHeaderReadsItsIconAndItsField() throws {
    let spaceID = controller.model.shownSpaceID
    controller.setIcon("💼", forSpace: spaceID)
    settle()
    var order = readingOrder()
    let header = try #require(order.firstIndex(of: "clair.spaceHeader"), "\(order)")
    #expect(order.firstIndex(of: "clair.spaceIconField") == header + 1, "\(order)")
    // The name is read once, by the strip, not by its label as well.
    let name = controller.model.shownSpace?.name ?? ""
    func texts(_ element: Any) -> [String] {
      if let cell = element as? NSCell {
        let reads = cell.isAccessibilityElement() && cell.accessibilityRole() == .staticText
        return reads ? [cell.accessibilityValue() as? String ?? ""] : []
      }
      guard let view = element as? NSView else { return [] }
      var found: [String] = []
      if view.isAccessibilityElement(), view.accessibilityRole() == .staticText,
        let value = view.accessibilityValue() as? String
      {
        found.append(value)
      }
      return found + (view.accessibilityChildren() ?? []).flatMap(texts)
    }
    let headerView = try #require(view("clair.spaceHeader"))
    #expect(texts(headerView).filter { $0 == name }.count == 1, "\(texts(headerView))")
    controller.beginRenamingSpace()
    settle()
    order = readingOrder()
    let field = try #require(order.firstIndex(of: "clair.spaceNameField"), "\(order)")
    #expect(field < (order.firstIndex(of: "clair.spaceRenameDone") ?? -1))
    controller.endEditingSpaceHeader()
    settle()
  }

  /// The New Space form's dot reads after the Spaces in the switcher.
  @Test func theNewSpaceDotReadsLast() throws {
    _ = host.addSpaces("Work")
    settle()
    controller.beginNewSpace()
    settle()
    let order = readingOrder().filter { $0.hasPrefix("clair.space.") }
    #expect(order.last == "clair.space.new", "\(order)")
    #expect(order.count >= 3)
    controller.cancelNewSpace()
    settle()
  }

  /// What's under each control's centre, as VoiceOver and XCUITest ask the
  /// window, is that control or a part of it: a tab's row rather than the
  /// table, which takes the rows' presses, and a button rather than nothing,
  /// as a control without a cell would answer.
  @Test(arguments: ["clair.tabRow", "clair.newTabRow", "clair.urlField", "clair.spaceHeader", "clair.downloads"])
  func theAccessibilityHitTestFindsEachControl(_ identifier: String) throws {
    _ = browser.addTab(title: "A")
    _ = browser.addTab(title: "B")
    browser.window.setFrame(NSRect(x: 100, y: 100, width: 1200, height: 800), display: false)
    settle()
    let control = try #require(view(identifier))
    let centre = control.convert(NSPoint(x: control.bounds.midX, y: control.bounds.midY), to: nil)
    let hit = browser.window.accessibilityHitTest(browser.window.convertPoint(toScreen: centre))
    let found = try #require(hit as? NSView, "\(identifier): \(String(describing: hit))")
    #expect(found === control || found.isDescendant(of: control), "\(identifier): \(found)")
  }

  /// The empty room moves the window: a press no section takes reaches the
  /// root.
  @Test func theEmptyRoomIsTheRoots() throws {
    let footer = try #require(self.footer)
    // Between the downloads button and the plus button, with one Space.
    let point = footer.convert(NSPoint(x: footer.bounds.midX, y: 4), to: sidebar.superview)
    #expect(sidebar.hitTest(point) === sidebar)
  }
}

/// The continuous rounded rectangle `CGPath` draws for the New Space form's
/// dashed squares, against SwiftUI's `RoundedRectangle(style: .continuous)`
/// element for element, so the dashes start at the same place.
struct ContinuousRoundedRectTests {
  private func elements(_ path: CGPath) -> [[CGFloat]] {
    var result: [[CGFloat]] = []
    path.applyWithBlock { pointer in
      let element = pointer.pointee
      let count: Int =
        switch element.type {
        case .moveToPoint, .addLineToPoint: 1
        case .addQuadCurveToPoint: 2
        case .addCurveToPoint: 3
        default: 0
        }
      var values = [CGFloat(element.type.rawValue)]
      for index in 0..<count { values += [element.points[index].x, element.points[index].y] }
      result.append(values)
    }
    return result
  }

  @Test(arguments: [
    (CGRect(x: 0.5, y: 0.5, width: 31, height: 31), 3.5),
    // Corners too big for the box: the radius is half the shorter side, and
    // a corner reaches only to the middle of a short edge.
    (CGRect(x: 0, y: 0, width: 30, height: 30), 10.0), (CGRect(x: 0, y: 0, width: 14, height: 55), 10.0),
    (CGRect(x: 0, y: 0, width: 60, height: 20), 15.0), (CGRect(x: 0, y: 0, width: 3, height: 3), 4.0),
  ])
  func matchesSwiftUI(rect: CGRect, radius: Double) {
    let ours = elements(CGPath.continuousRoundedRect(rect, cornerRadius: radius))
    let swiftUI = elements(RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath)
    #expect(ours.count == swiftUI.count)
    for (a, b) in zip(ours, swiftUI) {
      #expect(a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 0.0001 }, "\(a) isn't \(b)")
    }
  }
}
