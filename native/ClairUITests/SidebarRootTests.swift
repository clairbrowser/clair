// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The sidebar's root in a window (migrate-sidebar-to-appkit D22): where it
/// puts the sections, and the controls' frames it hands the window.
@MainActor
@Suite(.serialized)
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
      RunLoop.main.run(until: .now + 0.05)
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

  /// The Space's header and list: the section between the top and the
  /// footer.
  private var pager: NSView? { first(SpacePagerView.self) }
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

  /// The list reaches down to the footer, and the banner's slot takes 32 pt
  /// of it while a banner shows; once it's gone, the list has it back.
  @Test func theBannersSlotTakesItsRoomFromTheList() throws {
    let footer = try #require(frame(of: self.footer))
    let list = try #require(frame(of: pager))
    #expect(list.maxY == footer.minY)
    banner.banner = .waiting(version: "9.9")
    settle()
    let shrunk = try #require(frame(of: pager))
    #expect(shrunk.maxY == footer.minY - UpdateBannerView.slotHeight)
    let pill = try #require(frame(of: view("clair.updateBanner")))
    #expect(pill.maxY == footer.minY - UpdateBannerView.inset)
    banner.banner = .none
    settle()
    #expect(view("clair.updateBanner") == nil)
    let back = try #require(frame(of: pager))
    #expect(back.maxY == footer.minY)
  }

  /// The update banner's view, while it shows.
  private var bannerView: UpdateBannerView? { first(UpdateBannerView.self) }

  /// The tab list's scroll view.
  private var scroll: TabListScrollView? { first(TabListScrollView.self) }

  /// Where the list's last row ends, in the sidebar's coordinates.
  private func lastRowsEnd() throws -> CGFloat {
    let table = try #require(scroll?.documentView as? NSTableView)
    return table.convert(table.rect(ofRow: table.numberOfRows - 1), to: sidebar).maxY
  }

  /// The "Update Complete!" card takes its whole height from the list, with
  /// See What's New and without, so no tab lies behind it; the pill that
  /// replaces it gives back what it doesn't need.
  @Test(arguments: ["1.2.3", "dev"])
  func theCompleteCardTakesItsRoomFromTheList(version: String) throws {
    for index in 0..<40 { _ = browser.addTab(title: "Tab \(index)") }
    banner.banner = .complete(version: version)
    settle()
    let card = try #require(frame(of: view("clair.updateComplete")))
    #expect(card.height > 0)
    #expect(try #require(frame(of: pager)).maxY == card.minY)
    #expect(try #require(frame(of: scroll)).maxY == card.minY)
    banner.banner = .waiting(version: "9.9")
    settle()
    let footer = try #require(frame(of: self.footer))
    #expect(try #require(frame(of: pager)).maxY == footer.minY - UpdateBannerView.slotHeight)
  }

  /// The waiting card takes its room from the list as the pointer opens it,
  /// with and without Reduce Motion, and gives it back as it closes.
  @Test(arguments: [false, true])
  func theOpenWaitingCardTakesItsRoomFromTheList(reducesMotion: Bool) throws {
    for index in 0..<40 { _ = browser.addTab(title: "Tab \(index)") }
    banner.banner = .waiting(version: "9.9")
    settle()
    let footer = try #require(frame(of: self.footer))
    let closed = try #require(frame(of: pager)).maxY
    #expect(closed == footer.minY - UpdateBannerView.slotHeight)
    let view = try #require(bannerView)
    view.reducesMotion = { reducesMotion }
    let card = try #require(view.shownCard as? WaitingCardView)
    card.region.hover.pointerIsOverForTests = { true }
    card.region.hover.update()
    settle()
    #expect(card.isOpen)
    #expect(try #require(frame(of: pager)).maxY == footer.minY - UpdateBannerView.inset - WaitingCardView.openHeight)
    card.region.hover.pointerIsOverForTests = { false }
    card.region.hover.update()
    settle()
    #expect(!card.isOpen)
    #expect(try #require(frame(of: pager)).maxY == closed)
  }

  /// A list that shows its last tab goes on showing it above the card, moved
  /// up as far as it takes, and is back where it was once the card closes.
  @Test func theListsLastTabStaysInViewAboveTheCard() throws {
    for index in 0..<40 { _ = browser.addTab(title: "Tab \(index)") }
    banner.banner = .waiting(version: "9.9")
    settle()
    let scroll = try #require(self.scroll)
    let clip = scroll.contentView
    let end = clip.constrainBoundsRect(NSRect(origin: NSPoint(x: 0, y: 100_000), size: clip.bounds.size))
    clip.scroll(to: end.origin)
    scroll.reflectScrolledClipView(clip)
    settle()
    let before = clip.bounds.minY
    #expect(before > 0)
    #expect(try lastRowsEnd() <= #require(frame(of: pager)).maxY)
    let card = try #require(bannerView?.shownCard as? WaitingCardView)
    card.region.hover.pointerIsOverForTests = { true }
    card.region.hover.update()
    settle()
    #expect(clip.bounds.minY > before)
    #expect(try lastRowsEnd() <= #require(frame(of: pager)).maxY)
    card.region.hover.pointerIsOverForTests = { false }
    card.region.hover.update()
    settle()
    // Within a point: on a 1x display AppKit rounds the table's height up past
    // its last row, and the list's end with it.
    #expect(abs(clip.bounds.minY - before) <= 1)
  }

  /// Tabs that come as the banner does, as at launch, leave the list at its
  /// top.
  @Test func tabsThatComeWithTheCardDontScrollTheList() throws {
    banner.banner = .complete(version: "1.2.3")
    for index in 0..<40 { _ = browser.addTab(title: "Tab \(index)") }
    settle()
    #expect(try #require(scroll).contentView.bounds.minY == 0)
    #expect(try #require(frame(of: pager)).maxY == #require(frame(of: view("clair.updateComplete"))).minY)
  }

  /// A list whose last tab is out of view stays where it is: only the room
  /// below it changes.
  @Test func aListScrolledElsewhereStaysWhereItIs() throws {
    for index in 0..<40 { _ = browser.addTab(title: "Tab \(index)") }
    settle()
    let clip = try #require(scroll).contentView
    #expect(clip.bounds.minY == 0)
    banner.banner = .complete(version: "1.2.3")
    settle()
    #expect(clip.bounds.minY == 0)
  }

  /// A banner that comes back while its slot slides out is a new banner in
  /// its slot, and the one that left goes; one dismissed while it slides in
  /// goes once its slot has slid out. Each slide is made long enough to
  /// still be under way, however slow the machine.
  @Test func theBannersSlotFollowsChangesWhileItSlides() throws {
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    let duration = SidebarRootView.slotDuration
    let deadline = WindowMotion.deadline
    SidebarRootView.slotDuration = 3
    WindowMotion.deadline = 10
    defer {
      SidebarRootView.slotDuration = duration
      WindowMotion.deadline = deadline
    }
    func banners() -> [UpdateBannerView] {
      func find(in view: NSView) -> [UpdateBannerView] {
        (view as? UpdateBannerView).map { [$0] } ?? view.subviews.flatMap(find)
      }
      return find(in: sidebar)
    }
    banner.banner = .waiting(version: "9.9")
    settle()
    #expect(banners().count == 1)
    banner.banner = .none
    settle()
    #expect(banners().first?.isLeaving == true)
    banner.banner = .waiting(version: "9.9")
    settle()
    // The leaving one went at once; the new one isn't leaving.
    #expect(banners().count == 1)
    #expect(banners().first?.isLeaving == false)
    // Gone from its window, the slide ends where it was going.
    banner.banner = .none
    settle()
    let superview = try #require(sidebar.superview)
    sidebar.removeFromSuperview()
    #expect(banners().isEmpty)
    superview.addSubview(sidebar)
    settle()
    let footer = try #require(frame(of: self.footer))
    #expect(try #require(frame(of: pager)).maxY == footer.minY)
  }

  /// The window controls are read only as the sidebar is laid out at rest:
  /// a read while the revealed sidebar slid in measured the buttons, which
  /// hadn't moved, from the moving sidebar's corner, and asked the split
  /// view for a sidebar wider than its maximum, which AppKit then reported as
  /// constraints it couldn't satisfy.
  @Test func theWindowControlsAreReadOnlyAtRest() throws {
    let root = controller.rootViewController
    root.reducesMotion = { false }
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let start = Date().addingTimeInterval(-0.05)
    let docked = controller.model.windowControls
    func waitForMotions() {
      RunLoop.main.run(until: .now + WindowMotion.deadline + 0.2)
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
    let faults = try appKitLayoutErrors(since: start)
    #expect(faults.isEmpty, "\(faults.map(\.message))")
  }

  /// The sidebar lays out soundly at its narrowest and its widest, at the
  /// window's least height and a tall one, with and without favorites, a
  /// banner and pinned extensions (adopt-idiomatic-appkit-window D12).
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
      card.region.hover.pointerIsOverForTests = { true }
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

  // MARK: What VoiceOver reads (adopt-idiomatic-appkit-window D11)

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

  /// The banner reads after the list and before the footer, as it did while
  /// it was the root's own subview below the footer.
  @Test func theBannerReadsBetweenTheListAndTheFooter() throws {
    banner.banner = .waiting(version: "9.9")
    settle()
    let order = readingOrder()
    let banner = try #require(order.firstIndex(of: "clair.updateBanner"), "\(order)")
    #expect(banner > (order.firstIndex(of: "clair.spaceHeader") ?? .max))
    #expect(banner < (order.firstIndex(of: "clair.downloads") ?? -1))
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

  /// Out of its window, the sidebar draws no frames, so a slot sliding out
  /// ends at once and takes its banner with it, rather than keeping both.
  @Test func theBannersSlotEndsWhenTheSidebarLeavesItsWindow() throws {
    // On screen, so the slot slides a frame at a time.
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    banner.banner = .waiting(version: "9.9")
    RunLoop.main.run(until: .now + 0.3)
    #expect(view("clair.updateBanner") != nil)
    banner.banner = .none
    RunLoop.main.run(until: .now + 0.01)
    let superview = try #require(sidebar.superview)
    sidebar.removeFromSuperview()
    defer { superview.addSubview(sidebar) }
    #expect(view("clair.updateBanner") == nil)
  }

  /// What's under each control's centre, as VoiceOver and XCUITest ask the
  /// window, is that control or a part of it: a tab's row rather than the
  /// table, which takes the rows' presses, and a button rather than nothing,
  /// as a control without a cell would answer.
  @Test(arguments: ["clair.tabRow", "clair.newTabRow", "clair.urlField", "clair.spaceHeader", "clair.downloads", "clair.footerNew"])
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
/// dashed squares (migrate-sidebar-to-appkit D18), against SwiftUI's
/// `RoundedRectangle(style: .continuous)` element for element, so the dashes
/// start at the same place.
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
    (CGRect(x: 0.5, y: 0.5, width: 31, height: 31), 3.5), (CGRect(x: 0, y: 0, width: 100, height: 50), 10.0),
    (CGRect(x: 3, y: 4, width: 20, height: 40), 2.0),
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
